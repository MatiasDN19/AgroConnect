<?php

namespace App\Services;

use App\Models\Auditoria;
use App\Models\Publicacion;
use App\Models\User;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;
use Illuminate\Support\Facades\Storage;

class CuentaService
{
    /**
     * Indica si el usuario es el único administrador habilitado en la plataforma.
     */
    public function esUltimoAdminActivo(User $user): bool
    {
        if (! $user->esAdmin()) {
            return false;
        }

        return User::query()
            ->where('rol', User::ROL_ADMIN)
            ->where('id', '!=', $user->id)
            ->where('inhabilitado', false)
            ->doesntExist();
    }

    /**
     * Elimina definitivamente la cuenta del usuario y todos sus datos asociados:
     * - Revoca todos sus tokens de Sanctum (dispositivo actual y otros).
     * - Limpia sesiones web y tokens de restablecimiento de contraseña.
     * - Elimina el registro en `users`, propagando por ON DELETE CASCADE sus
     *   publicaciones, fotos en BD, favoritos, reseñas, solicitudes de compra,
     *   denuncias, alertas, cuentas sociales y códigos de verificación.
     * - Elimina del disco público los archivos y carpetas de fotos de sus publicaciones,
     *   incluidas las que ya había eliminado un administrador.
     * - Si era administrador, conserva lo que hizo en la auditoría, sin su nombre ni su IP.
     */
    public function eliminarCuenta(User $user): void
    {
        $publicaciones = $user->publicaciones()
            ->withTrashed()
            ->with('fotos:id,publicacion_id,ruta')
            ->get(['id']);

        $publicacionIds = $publicaciones->pluck('id')->all();
        $rutasFotos = $publicaciones
            ->flatMap(fn ($publicacion) => $publicacion->fotos->pluck('ruta'))
            ->filter()
            ->values()
            ->all();

        DB::transaction(function () use ($user, $publicacionIds): void {
            $user->tokens()->delete();

            if (Schema::hasTable('sessions')) {
                DB::table('sessions')->where('user_id', $user->id)->delete();
            }

            if (Schema::hasTable('password_reset_tokens')) {
                DB::table('password_reset_tokens')->where('email', $user->email)->delete();
            }

            // De las ediciones de sus publicaciones queda qué administrador las hizo, sin el
            // contenido (descripción, precio...), que es del usuario que se va.
            Auditoria::query()
                ->where('accion', 'editar_publicacion')
                ->where('auditable_type', (new Publicacion)->getMorphClass())
                ->whereIn('auditable_id', $publicacionIds)
                ->get()
                ->each(fn (Auditoria $auditoria) => $auditoria->update([
                    'detalle' => ['titulo' => $auditoria->detalle['titulo'] ?? null],
                ]));

            // El motivo de un rechazo de socio habla de la persona que se va.
            Auditoria::query()
                ->whereIn('accion', ['rechazar_socio', 'quitar_socio'])
                ->where('auditable_type', $user->getMorphClass())
                ->where('auditable_id', $user->id)
                ->update(['detalle' => null]);

            Auditoria::where('admin_id', $user->id)->update(['admin_id' => null, 'ip' => null]);

            $user->delete();
        });

        $disk = Storage::disk('public');

        if (! empty($rutasFotos)) {
            $disk->delete($rutasFotos);
        }

        foreach ($publicacionIds as $publicacionId) {
            $disk->deleteDirectory("publicaciones/{$publicacionId}");
        }
    }
}

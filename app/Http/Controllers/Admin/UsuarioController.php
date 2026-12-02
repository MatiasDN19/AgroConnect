<?php

namespace App\Http\Controllers\Admin;

use App\Http\Controllers\Controller;
use App\Http\Requests\CambiarRolUsuarioRequest;
use App\Models\Auditoria;
use App\Models\User;
use Illuminate\Http\RedirectResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;
use Inertia\Inertia;
use Inertia\Response;

class UsuarioController extends Controller
{
    /**
     * Listado paginado de usuarios para el panel admin.
     */
    public function index(Request $request): Response
    {
        $usuarios = User::query()
            ->select([
                'id',
                'name',
                'email',
                'rol',
                'telefono',
                'socio_validado',
                'inhabilitado',
                'created_at',
            ])
            ->withCount('publicaciones')
            ->when($request->filled('q'), function ($query) use ($request) {
                $term = '%'.$request->input('q').'%';
                $query->where(function ($q) use ($term) {
                    $q->where('name', 'like', $term)
                        ->orWhere('email', 'like', $term);
                });
            })
            ->when($request->filled('rol'), function ($query) use ($request) {
                $query->where('rol', $request->input('rol'));
            })
            ->when($request->filled('inhabilitado'), function ($query) use ($request) {
                $query->where('inhabilitado', (bool) $request->input('inhabilitado'));
            })
            ->latest('created_at')
            ->paginate(20)
            ->withQueryString();

        return Inertia::render('Admin/Usuarios/Index', [
            'usuarios' => $usuarios,
            'filtros' => $request->only(['q', 'rol', 'inhabilitado']),
        ]);
    }

    /**
     * Alternar el estado de inhabilitación de un usuario.
     */
    public function toggleInhabilitado(Request $request, User $usuario): RedirectResponse
    {
        if ($request->user()->id === $usuario->id) {
            abort(403, 'No podés inhabilitar tu propia cuenta de administrador.');
        }

        $nuevoEstado = $request->has('inhabilitado')
            ? $request->boolean('inhabilitado')
            : ! $usuario->estaInhabilitado();

        $usuario->update([
            'inhabilitado' => $nuevoEstado,
        ]);

        if ($usuario->estaInhabilitado()) {
            $usuario->tokens()->delete();

            if (Schema::hasTable('sessions')) {
                DB::table('sessions')->where('user_id', $usuario->id)->delete();
            }
        }

        $accion = $usuario->estaInhabilitado() ? 'inhabilitar_usuario' : 'reactivar_usuario';
        Auditoria::registrar(
            admin: $request->user(),
            accion: $accion,
            auditable: $usuario,
            ipORequest: $request
        );

        $mensaje = $usuario->estaInhabilitado()
            ? 'Usuario inhabilitado correctamente.'
            : 'Usuario reactivado correctamente.';

        return back()->with('success', $mensaje);
    }

    /**
     * Cambiar el rol de un usuario del sistema.
     */
    public function cambiarRol(CambiarRolUsuarioRequest $request, User $usuario): RedirectResponse
    {
        $nuevoRol = $request->validated('rol');

        // Si se intenta quitar el rol de administrador y no hay otros administradores en la plataforma
        if ($usuario->esAdmin() && $nuevoRol !== User::ROL_ADMIN) {
            $otrosAdmins = User::where('rol', User::ROL_ADMIN)
                ->where('id', '!=', $usuario->id)
                ->count();

            if ($otrosAdmins === 0) {
                return back()->with('error', 'No se puede quitar el rol al único administrador de la plataforma.');
            }
        }

        if ($request->user()->id === $usuario->id) {
            abort(403, 'No podés modificar tu propio rol de administrador.');
        }

        $rolAnterior = $usuario->rol;

        $usuario->update([
            'rol' => $nuevoRol,
        ]);

        Auditoria::registrar(
            admin: $request->user(),
            accion: 'cambiar_rol',
            auditable: $usuario,
            detalle: [
                'rol_anterior' => $rolAnterior,
                'rol_nuevo' => $nuevoRol,
            ],
            ipORequest: $request
        );

        return back()->with('success', 'Rol de usuario actualizado correctamente.');
    }
}

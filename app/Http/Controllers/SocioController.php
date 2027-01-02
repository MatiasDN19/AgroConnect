<?php

namespace App\Http\Controllers;

use App\Http\Requests\RechazarSocioRequest;
use App\Models\Auditoria;
use App\Models\User;
use Illuminate\Database\Eloquent\Builder;
use Illuminate\Http\RedirectResponse;
use Illuminate\Http\Request;
use Inertia\Inertia;
use Inertia\Response;

class SocioController extends Controller
{
    /**
     * Pestañas del panel y la fecha por la que se ordena cada una.
     */
    private const ESTADOS = [
        'pendientes' => 'socio_solicitado_at',
        'validados' => 'socio_validado_at',
        'rechazados' => 'socio_rechazado_at',
    ];

    /**
     * Listar los socios del estado elegido (por defecto, los pendientes) para el panel admin.
     */
    public function index(Request $request): Response
    {
        $estado = $request->string('estado')->toString();
        if (! array_key_exists($estado, self::ESTADOS)) {
            $estado = 'pendientes';
        }

        $busqueda = $request->string('q')->trim()->toString();

        $socios = $this->deEstado($estado)
            ->when($busqueda !== '', function (Builder $query) use ($busqueda) {
                $termino = "%{$busqueda}%";
                $query->where(fn (Builder $q) => $q
                    ->where('name', 'like', $termino)
                    ->orWhere('email', 'like', $termino)
                    ->orWhere('numero_socio', 'like', $termino)
                    ->orWhere('socio_numero_rechazado', 'like', $termino));
            })
            ->latest(self::ESTADOS[$estado])
            ->orderBy('name')
            ->paginate(20)
            ->withQueryString()
            ->through(fn (User $usuario) => [
                'id' => $usuario->id,
                'name' => $usuario->name,
                'email' => $usuario->email,
                'telefono' => $usuario->telefono,
                'numero' => $usuario->numero_socio ?? $usuario->socio_numero_rechazado,
                'fecha' => $usuario->{self::ESTADOS[$estado]},
                'motivo' => $usuario->socio_motivo_rechazo,
            ]);

        return Inertia::render('Admin/Socios/Index', [
            'socios' => $socios,
            'estado_actual' => $estado,
            'busqueda' => $busqueda,
            'totales' => collect(self::ESTADOS)
                ->map(fn (string $fecha, string $clave) => $this->deEstado($clave)->count()),
        ]);
    }

    /**
     * Validar a un socio: desde una solicitud pendiente o deshaciendo un rechazo.
     */
    public function aceptar(Request $request, User $usuario): RedirectResponse
    {
        if (! $usuario->validarSocio()) {
            return back()->with('error', 'Esa solicitud ya no está disponible.');
        }

        Auditoria::registrar(
            admin: $request->user(),
            accion: 'validar_socio',
            auditable: $usuario,
            ipORequest: $request
        );

        return back()->with('success', "Validaste a {$usuario->name} como socio.");
    }

    /**
     * Rechazar una solicitud o quitarle la validación a un socio. El motivo lo ve el productor.
     */
    public function rechazar(RechazarSocioRequest $request, User $usuario): RedirectResponse
    {
        $eraSocio = $usuario->esSocioValidado();
        $motivo = $request->validated('motivo');

        if (! $usuario->rechazarSocio($motivo)) {
            return back()->with('error', 'Esa solicitud ya no está disponible.');
        }

        Auditoria::registrar(
            admin: $request->user(),
            accion: $eraSocio ? 'quitar_socio' : 'rechazar_socio',
            auditable: $usuario,
            detalle: ['motivo' => $motivo],
            ipORequest: $request
        );

        return back()->with('success', $eraSocio
            ? "{$usuario->name} ya no figura como socio."
            : "Rechazaste la solicitud de {$usuario->name}.");
    }

    /**
     * @return Builder<User>
     */
    private function deEstado(string $estado): Builder
    {
        return match ($estado) {
            'validados' => User::query()->where('socio_validado', true),
            'rechazados' => User::query()->whereNotNull('socio_rechazado_at'),
            default => User::query()->whereNotNull('numero_socio')->where('socio_validado', false),
        };
    }
}

<?php

namespace App\Http\Controllers;

use App\Http\Requests\ResolveSolicitudCompraRequest;
use App\Http\Requests\StoreSolicitudCompraRequest;
use App\Models\Publicacion;
use App\Models\SolicitudCompra;
use App\Services\SolicitudCompraService;
use Illuminate\Http\RedirectResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Gate;
use Inertia\Inertia;
use Inertia\Response as InertiaResponse;

class SolicitudCompraController extends Controller
{
    public function __construct(
        protected SolicitudCompraService $solicitudService
    ) {}

    /**
     * Listar las solicitudes de compra recibidas sobre publicaciones del productor autenticado.
     */
    public function index(Request $request): InertiaResponse
    {
        $solicitudes = SolicitudCompra::query()
            ->whereHas('publicacion', function ($q) use ($request) {
                $q->where('usuario_id', $request->user()->id);
            })
            ->with([
                'publicacion:id,titulo,precio,unidad,deleted_at',
                'usuario:id,name,email,telefono',
            ])
            ->latest()
            ->get()
            // El contacto del comprador (email y teléfono) solo viaja si la solicitud fue
            // aceptada (KAN-151): antes de aceptar, el productor ve nombre y mensaje.
            // Se arma campo por campo porque el eager loading comparte la misma instancia
            // de User entre solicitudes del mismo comprador (makeHidden afectaría a todas).
            ->map(fn (SolicitudCompra $solicitud) => [
                ...$solicitud->only(['id', 'estado', 'cantidad', 'mensaje', 'created_at', 'updated_at']),
                'publicacion' => $solicitud->publicacion ? [
                    ...$solicitud->publicacion->only(['id', 'titulo', 'precio', 'unidad']),
                    'eliminada' => $solicitud->publicacion->trashed(),
                ] : null,
                'usuario' => $solicitud->usuario?->only(
                    $solicitud->estado === SolicitudCompra::ESTADO_ACEPTADA
                        ? ['id', 'name', 'email', 'telefono']
                        : ['id', 'name']
                ),
            ]);

        return Inertia::render('SolicitudesCompra/Index', [
            'solicitudes' => $solicitudes,
        ]);
    }

    /**
     * Listar las solicitudes de compra enviadas por el comprador autenticado (KAN-263).
     */
    public function enviadas(Request $request): InertiaResponse
    {
        $solicitudes = SolicitudCompra::query()
            ->where('usuario_id', $request->user()->id)
            ->with([
                'publicacion' => function ($q) {
                    $q->select('id', 'usuario_id', 'titulo', 'unidad', 'deleted_at')
                        ->with([
                            'usuario:id,name,telefono,socio_validado',
                            'fotos' => fn ($f) => $f->orderBy('orden'),
                        ]);
                },
            ])
            ->latest('created_at')
            ->latest('id')
            ->paginate(15)
            ->through(function (SolicitudCompra $solicitud) {
                $productor = $solicitud->publicacion?->usuario;
                $esAceptada = $solicitud->estado === SolicitudCompra::ESTADO_ACEPTADA;

                return [
                    ...$solicitud->only(['id', 'estado', 'cantidad', 'mensaje', 'created_at', 'updated_at']),
                    'publicacion' => [
                        'id' => $solicitud->publicacion?->id,
                        'titulo' => $solicitud->publicacion?->titulo,
                        'unidad' => $solicitud->publicacion?->unidad,
                        'portada' => $solicitud->publicacion?->fotos?->first()?->url,
                        'fotos' => $solicitud->publicacion?->fotos,
                        'eliminada' => (bool) $solicitud->publicacion?->trashed(),
                    ],
                    'productor' => $productor ? [
                        'id' => $productor->id,
                        'name' => $productor->name,
                        'socio_validado' => (bool) $productor->socio_validado,
                        ...($esAceptada ? ['telefono' => $productor->telefono] : []),
                    ] : null,
                ];
            });

        return Inertia::render('SolicitudesCompra/Enviadas', [
            'solicitudes' => $solicitudes,
        ]);
    }

    /**
     * Store a newly created purchase request for the given publication.
     */
    public function store(StoreSolicitudCompraRequest $request, Publicacion $publicacion): RedirectResponse
    {
        $this->solicitudService->crear(
            $request->user(),
            $publicacion,
            (int) $request->validated('cantidad'),
            $request->validated('mensaje')
        );

        return back()->with('success', 'Solicitud de compra enviada exitosamente.');
    }

    /**
     * Resolver (aceptar o rechazar) una solicitud de compra recibida.
     * Solo se puede resolver si se encuentra en estado 'pendiente'.
     */
    public function resolve(ResolveSolicitudCompraRequest $request, SolicitudCompra $solicitud): RedirectResponse
    {
        if ($solicitud->estado !== SolicitudCompra::ESTADO_PENDIENTE) {
            return back()->withErrors([
                'estado' => 'Solo se pueden responder solicitudes en estado pendiente.',
            ]);
        }

        $resultado = $this->solicitudService->resolver($solicitud, $request->validated('estado'));

        if (! $resultado['success']) {
            return back()->withErrors([
                'estado' => $resultado['mensaje'],
            ]);
        }

        return back()->with('success', $resultado['mensaje']);
    }

    /**
     * Cancelar una solicitud de compra pendiente realizada por el comprador (KAN-303).
     */
    public function cancelar(Request $request, SolicitudCompra $solicitud): RedirectResponse
    {
        Gate::authorize('cancelar', $solicitud);

        if ($solicitud->estado !== SolicitudCompra::ESTADO_PENDIENTE) {
            return back()->withErrors([
                'estado' => 'Solo se pueden cancelar solicitudes en estado pendiente.',
            ]);
        }

        $this->solicitudService->cancelar($solicitud);

        return back()->with('success', 'Solicitud de compra cancelada exitosamente.');
    }
}

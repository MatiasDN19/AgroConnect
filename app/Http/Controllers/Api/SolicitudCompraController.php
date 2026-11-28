<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Http\Requests\ResolveSolicitudCompraRequest;
use App\Http\Requests\StoreSolicitudCompraRequest;
use App\Http\Resources\SolicitudCompraResource;
use App\Models\Publicacion;
use App\Models\SolicitudCompra;
use App\Services\SolicitudCompraService;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Http\Resources\Json\AnonymousResourceCollection;
use Illuminate\Support\Facades\Gate;

class SolicitudCompraController extends Controller
{
    public function __construct(
        protected SolicitudCompraService $solicitudService
    ) {}

    /**
     * Listar las solicitudes de compra recibidas por el productor autenticado.
     */
    public function recibidas(Request $request): AnonymousResourceCollection
    {
        $usuario = $request->user();

        $solicitudes = SolicitudCompra::query()
            ->whereHas('publicacion', function ($q) use ($usuario) {
                $q->where('usuario_id', $usuario->id);
            })
            ->when($request->filled('estado'), function ($q) use ($request) {
                $q->where('estado', $request->input('estado'));
            })
            ->with([
                'publicacion:id,titulo,precio,unidad',
                'usuario:id,name,email,telefono',
            ])
            ->latest('id')
            ->paginate(15);

        return SolicitudCompraResource::collection($solicitudes);
    }

    /**
     * Listar las solicitudes de compra enviadas por el comprador autenticado.
     */
    public function enviadas(Request $request): AnonymousResourceCollection
    {
        $usuario = $request->user();

        $solicitudes = SolicitudCompra::query()
            ->where('usuario_id', $usuario->id)
            ->when($request->filled('estado'), function ($q) use ($request) {
                $q->where('estado', $request->input('estado'));
            })
            ->with([
                'publicacion' => function ($q) {
                    $q->select('id', 'usuario_id', 'titulo', 'precio', 'unidad')
                        ->with([
                            'usuario:id,name,telefono,socio_validado',
                            'fotos' => fn ($f) => $f->orderBy('orden'),
                        ]);
                },
            ])
            ->latest('id')
            ->paginate(15);

        return SolicitudCompraResource::collection($solicitudes);
    }

    /**
     * Crear una nueva solicitud de compra para la publicación dada.
     */
    public function store(StoreSolicitudCompraRequest $request, Publicacion $publicacion): JsonResponse
    {
        $solicitud = $this->solicitudService->crear(
            $request->user(),
            $publicacion,
            (int) $request->validated('cantidad'),
            $request->validated('mensaje')
        );

        $solicitud->load(['publicacion:id,titulo,precio,unidad', 'usuario:id,name']);

        return (new SolicitudCompraResource($solicitud))
            ->response()
            ->setStatusCode(201);
    }

    /**
     * Responder (aceptar o rechazar) una solicitud de compra recibida.
     */
    public function resolve(ResolveSolicitudCompraRequest $request, SolicitudCompra $solicitud): JsonResponse
    {
        Gate::authorize('resolve', $solicitud);

        if ($solicitud->estado !== SolicitudCompra::ESTADO_PENDIENTE) {
            return response()->json([
                'message' => 'Solo se pueden responder solicitudes en estado pendiente.',
                'errors' => [
                    'estado' => ['Solo se pueden responder solicitudes en estado pendiente.'],
                ],
            ], 422);
        }

        $resultado = $this->solicitudService->resolver($solicitud, $request->validated('estado'));

        if (! $resultado['success']) {
            return response()->json([
                'message' => $resultado['mensaje'],
                'errors' => [
                    'estado' => [$resultado['mensaje']],
                ],
            ], 422);
        }

        $solicitud->load([
            'publicacion:id,titulo,precio,unidad',
            'usuario:id,name,email,telefono',
        ]);

        return (new SolicitudCompraResource($solicitud))
            ->additional(['message' => $resultado['mensaje']])
            ->response()
            ->setStatusCode(200);
    }

    /**
     * Cancelar una solicitud de compra pendiente realizada por el comprador autenticado.
     */
    public function cancelar(Request $request, SolicitudCompra $solicitud): JsonResponse
    {
        Gate::authorize('cancelar', $solicitud);

        if ($solicitud->estado !== SolicitudCompra::ESTADO_PENDIENTE) {
            return response()->json([
                'message' => 'Solo se pueden cancelar solicitudes en estado pendiente.',
                'errors' => [
                    'estado' => ['Solo se pueden cancelar solicitudes en estado pendiente.'],
                ],
            ], 422);
        }

        $solicitud = $this->solicitudService->cancelar($solicitud);

        $solicitud->load(['publicacion:id,titulo,precio,unidad', 'usuario:id,name']);

        return (new SolicitudCompraResource($solicitud))
            ->additional(['message' => 'Solicitud de compra cancelada exitosamente.'])
            ->response()
            ->setStatusCode(200);
    }

    /**
     * Obtener la cantidad de solicitudes de compra pendientes que tiene el productor autenticado.
     */
    public function cantidadPendientes(Request $request): JsonResponse
    {
        $cantidad = SolicitudCompra::query()
            ->whereHas('publicacion', function ($q) use ($request) {
                $q->where('usuario_id', $request->user()->id);
            })
            ->where('estado', SolicitudCompra::ESTADO_PENDIENTE)
            ->count();

        return response()->json([
            'pendientes' => $cantidad,
        ]);
    }
}

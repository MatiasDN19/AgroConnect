<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Http\Requests\CambiarEstadoPublicacionRequest;
use App\Http\Requests\StorePublicacionRequest;
use App\Http\Requests\UpdatePublicacionRequest;
use App\Http\Resources\CategoriaResource;
use App\Http\Resources\PublicacionResource;
use App\Models\Categoria;
use App\Models\Publicacion;
use App\Services\PublicacionService;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Http\Resources\Json\AnonymousResourceCollection;

class PublicacionController extends Controller
{
    public function __construct(private PublicacionService $publicacionService) {}

    /**
     * Listar publicaciones activas con búsqueda (?q=), categoría, cercanía (?lat=&lng=),
     * paginación (12 por página) y categorías con su conteo de activas.
     */
    public function index(Request $request): AnonymousResourceCollection
    {
        $hasUbicacion = $request->filled('lat') && $request->filled('lng');
        $q = $request->input('q');

        $publicaciones = $this->publicacionService->consultaMarketplace(
            q: $q ? (string) $q : null,
            categoriaId: $request->input('categoria_id'),
            lat: $hasUbicacion ? (float) $request->input('lat') : null,
            lng: $hasUbicacion ? (float) $request->input('lng') : null,
        )
            ->with([
                'categoria:id,nombre',
                'usuario:id,name,telefono,localidad,socio_validado',
                'fotos' => fn ($q) => $q->orderBy('orden')->limit(1),
            ])
            ->withAvg('resenas as puntuacion_promedio', 'puntuacion')
            ->paginate(12)
            ->withQueryString();

        $categorias = $this->publicacionService->categoriasConConteo();

        return PublicacionResource::collection($publicaciones)->additional([
            'categorias' => CategoriaResource::collection($categorias),
        ]);
    }

    /**
     * Detalle de una publicación específica.
     */
    public function show(Request $request, Publicacion $publicacion): PublicacionResource
    {
        $user = $request->user();
        $esDuenioOAdmin = $user && ($user->id === $publicacion->usuario_id || $user->esAdmin());

        if ($publicacion->estado === Publicacion::ESTADO_BLOQUEADA && ! $esDuenioOAdmin) {
            abort(404);
        }

        $publicacion->load([
            'usuario:id,name,telefono,localidad,lat,lng,socio_validado',
            'categoria:id,nombre,descripcion',
            'resenas.usuario:id,name',
            'fotos' => fn ($q) => $q->orderBy('orden'),
        ]);

        if ($user) {
            $publicacion->es_favorito = $publicacion->favoritos()
                ->where('usuario_id', $user->id)
                ->exists();

            $miSolicitud = $publicacion->solicitudesCompra()
                ->where('usuario_id', $user->id)
                ->latest()
                ->latest('id')
                ->first(['estado', 'created_at']);

            $miDenuncia = $publicacion->denuncias()
                ->where('usuario_id', $user->id)
                ->first(['estado', 'created_at']);

            $publicacion->setAttribute('mi_solicitud', $miSolicitud ? [
                'estado' => $miSolicitud->estado,
                'created_at' => $miSolicitud->created_at,
            ] : null);

            $publicacion->setAttribute('mi_denuncia', $miDenuncia ? [
                'estado' => $miDenuncia->estado,
                'created_at' => $miDenuncia->created_at,
            ] : null);
        }

        $publicacion->distancia_km = $user?->distanciaKmHasta($publicacion->usuario);

        if ($publicacion->usuario) {
            $publicacion->usuario->makeHidden(['email', 'lat', 'lng']);
        }

        return new PublicacionResource($publicacion);
    }

    /**
     * Crear una nueva publicación (autorización delegada a StorePublicacionRequest).
     */
    public function store(StorePublicacionRequest $request): JsonResponse
    {
        $validated = $request->validated();
        $fotos = $request->file('fotos', []);
        unset($validated['fotos']);

        $publicacion = Publicacion::create([
            ...$validated,
            'usuario_id' => $request->user()->id,
        ]);

        if (! empty($fotos)) {
            $this->publicacionService->guardarFotos($publicacion, is_array($fotos) ? $fotos : []);
        }

        $publicacion->load([
            'categoria:id,nombre',
            'usuario:id,name,telefono,localidad,socio_validado',
            'fotos' => fn ($q) => $q->orderBy('orden'),
        ]);

        return (new PublicacionResource($publicacion))
            ->response()
            ->setStatusCode(201);
    }

    /**
     * Actualizar una publicación existente (autorización delegada a UpdatePublicacionRequest).
     */
    public function update(UpdatePublicacionRequest $request, Publicacion $publicacion): PublicacionResource
    {
        $validated = $request->validated();
        $fotos = $request->file('fotos', []);
        $fotosEliminar = $request->input('fotos_eliminar', []);
        $fotosOrden = $request->input('fotos_orden');
        unset($validated['fotos'], $validated['fotos_eliminar'], $validated['fotos_orden']);

        $publicacion->update($validated);

        $this->publicacionService->actualizarFotos(
            $publicacion,
            is_array($fotos) ? $fotos : [],
            is_array($fotosEliminar) ? $fotosEliminar : [],
            is_array($fotosOrden) ? $fotosOrden : null,
        );

        $this->publicacionService->registrarEdicionDeAdmin(
            $publicacion,
            $request->user(),
            fotosAgregadas: is_array($fotos) ? count($fotos) : 0,
            fotosEliminadas: is_array($fotosEliminar) ? count($fotosEliminar) : 0,
        );

        $publicacion->load([
            'categoria:id,nombre',
            'usuario:id,name,telefono,localidad,socio_validado',
            'fotos' => fn ($q) => $q->orderBy('orden'),
        ]);

        return new PublicacionResource($publicacion);
    }

    /**
     * Cambiar el estado de una publicación (autorización delegada a CambiarEstadoPublicacionRequest).
     */
    public function cambiarEstado(CambiarEstadoPublicacionRequest $request, Publicacion $publicacion): PublicacionResource
    {
        $publicacion->update($request->validated());
        $this->publicacionService->registrarEdicionDeAdmin($publicacion, $request->user());

        return new PublicacionResource($publicacion);
    }

    /**
     * Precio sugerido del marketplace y referencias oficiales del Consorcio para una categoría.
     */
    public function precioSugerido(Request $request, Categoria $categoria): JsonResponse
    {
        $unidad = $request->filled('unidad') ? (string) $request->query('unidad') : null;
        $titulo = $request->filled('titulo') ? (string) $request->query('titulo') : null;

        return response()->json($this->publicacionService->precioSugerido($categoria, $unidad, $titulo));
    }

    /**
     * Publicaciones activas georreferenciadas para el mapa.
     */
    public function mapa(): JsonResponse
    {
        return response()->json($this->publicacionService->publicacionesMapa());
    }

    /**
     * Publicaciones sugeridas para el usuario autenticado según favoritos y reseñas.
     */
    public function sugeridas(Request $request): AnonymousResourceCollection
    {
        return PublicacionResource::collection(
            $this->publicacionService->publicacionesSugeridas($request->user())
        );
    }

    /**
     * Listado de publicaciones del productor autenticado con resumen por estado.
     */
    public function misPublicaciones(Request $request): AnonymousResourceCollection
    {
        $datos = $this->publicacionService->misPublicaciones(
            $request->user(),
            $request->filled('estado') ? (string) $request->query('estado') : null
        );

        return PublicacionResource::collection($datos['publicaciones'])->additional([
            'resumen' => $datos['resumen'],
            'filtros' => $datos['filtros'],
        ]);
    }
}

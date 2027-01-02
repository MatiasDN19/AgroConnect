<?php

namespace App\Http\Controllers;

use App\Http\Requests\CambiarEstadoPublicacionRequest;
use App\Http\Requests\StorePublicacionRequest;
use App\Http\Requests\UpdatePublicacionRequest;
use App\Models\Categoria;
use App\Models\Configuracion;
use App\Models\Publicacion;
use App\Models\ReferenciaMensual;
use App\Models\SolicitudCompra;
use App\Services\PublicacionService;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\RedirectResponse;
use Illuminate\Http\Request;
use Inertia\Inertia;
use Inertia\Response as InertiaResponse;

class PublicacionController extends Controller
{
    public function __construct(private PublicacionService $publicacionService) {}

    /**
     * Display a listing of active publications.
     */
    public function index(Request $request): InertiaResponse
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
                'usuario:id,name,socio_validado',
                'fotos' => fn ($q) => $q->orderBy('orden')->limit(1),
            ])
            ->withAvg('resenas as puntuacion_promedio', 'puntuacion')
            ->paginate(12)
            ->withQueryString();

        $categorias = $this->publicacionService->categoriasConConteo()
            ->map(fn (Categoria $c) => $c->only(['id', 'nombre', 'publicaciones_count']));

        $user = $request->user();
        $demandaPlanNutrir = null;

        if ($user && $user->esProductor()) {
            $demandaPlanNutrir = ReferenciaMensual::query()
                ->vigentes()
                ->whereNotNull('cantidad_plan_nutrir')
                ->where('cantidad_plan_nutrir', '>', 0)
                ->with('categoria:id,nombre')
                ->orderBy('producto')
                ->get()
                ->map(fn (ReferenciaMensual $ref) => [
                    'id' => $ref->id,
                    'producto' => $ref->producto,
                    'unidad' => $ref->unidad,
                    'cantidad' => (float) $ref->cantidad_plan_nutrir,
                    'categoria_id' => $ref->categoria_id,
                    'categoria' => $ref->categoria ? ['id' => $ref->categoria->id, 'nombre' => $ref->categoria->nombre] : null,
                ]);
        }

        return Inertia::render('Publicaciones/Index', [
            'publicaciones' => $publicaciones,
            'categorias' => $categorias,
            'filtros' => $request->only(['q', 'categoria_id']),
            'categoria_id' => $request->input('categoria_id'),
            'lat' => $request->input('lat'),
            'lng' => $request->input('lng'),
            'demanda_plan_nutrir' => $demandaPlanNutrir,
        ]);
    }

    /**
     * Display a listing of the authenticated producer's publications.
     */
    public function misPublicaciones(Request $request): InertiaResponse
    {
        $datos = $this->publicacionService->misPublicaciones(
            $request->user(),
            $request->filled('estado') ? (string) $request->input('estado') : null
        );

        return Inertia::render('Publicaciones/Mias', $datos);
    }

    /**
     * Show the form for creating a new publication.
     * La autorización (solo productores) se aplica en la ruta con ->can('create', Publicacion::class).
     */
    public function create(): InertiaResponse
    {
        return Inertia::render('Publicaciones/Create', [
            'categorias' => Categoria::orderBy('nombre')->get(['id', 'nombre']),
            // Límites de fotos configurables (KAN-225), para que el formulario use los mismos.
            'limites_fotos' => Configuracion::limitesFotos(),
        ]);
    }

    /**
     * Store a newly created publication in storage.
     */
    public function store(StorePublicacionRequest $request): RedirectResponse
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

        return redirect()->route('publicaciones.show', $publicacion)
            ->with('success', 'Publicación creada exitosamente.');
    }

    /**
     * Detalle de la publicación. Sin cuenta se ven solo las activas, sin el teléfono
     * del productor ni los nombres de quienes reseñaron (KAN-321).
     */
    public function show(Request $request, Publicacion $publicacion): InertiaResponse|RedirectResponse
    {
        $user = $request->user();
        $esDuenioOAdmin = $user && ($user->id === $publicacion->usuario_id || $user->esAdmin());

        // Una publicación eliminada solo la puede revisar un admin.
        if ($publicacion->trashed() && ! $user?->esAdmin()) {
            abort(404);
        }

        // Si la publicación está bloqueada y quien consulta no es dueño ni admin, responder 404 (KAN-249).
        if ($publicacion->estado === Publicacion::ESTADO_BLOQUEADA && ! $esDuenioOAdmin) {
            abort(404);
        }

        if (! $user) {
            // Las que no están activas siguen pidiendo la sesión, como antes.
            if (! $publicacion->esVisibleSinCuenta()) {
                return redirect()->guest(route('login'));
            }

            // Si entra o se registra desde acá, vuelve a esta publicación.
            redirect()->setIntendedUrl($request->url());
        }

        $publicacion->load([
            'usuario:id,name,telefono,localidad,lat,lng,socio_validado',
            'categoria:id,nombre',
            'resenas.usuario:id,name',
            'fotos' => fn ($q) => $q->orderBy('orden'),
        ]);

        // Marcar compra verificada en cada reseña sin consultas N+1 (KAN-304)
        $compradoresAceptados = $publicacion->solicitudesCompra()
            ->where('estado', SolicitudCompra::ESTADO_ACEPTADA)
            ->pluck('usuario_id')
            ->flip()
            ->all();

        $publicacion->resenas->each(function ($resena) use ($compradoresAceptados) {
            $resena->compra_verificada = isset($compradoresAceptados[$resena->usuario_id]);
        });

        // Denuncia del usuario logueado sobre esta publicación (KAN-65), para que el detalle
        // muestre "ya la denunciaste" en vez del formulario. Solo estado y fecha: nada más hace falta.
        $miDenuncia = ! $user ? null : $publicacion->denuncias()
            ->where('usuario_id', $user->id)
            ->first(['estado', 'created_at']);

        // Última solicitud de compra del usuario logueado sobre esta publicación (KAN-116),
        // para mostrar en qué quedó en vez del botón. La última porque, si le rechazaron
        // una, puede volver a solicitar. Solo estado y fecha.
        $miSolicitud = ! $user ? null : $publicacion->solicitudesCompra()
            ->where('usuario_id', $user->id)
            ->latest()
            ->latest('id')
            ->first(['estado', 'created_at']);

        // Si la publicación está marcada como favorita por el usuario logueado (KAN-247).
        $esFavorito = $user && $publicacion->favoritos()
            ->where('usuario_id', $user->id)
            ->exists();

        // Distancia en km entre el usuario que mira y el productor (KAN-272)
        $productor = $publicacion->usuario;
        $distanciaKm = $user?->distanciaKmHasta($productor);

        // Ocultar las coordenadas exactas de la chacra del productor (KAN-272)
        if ($productor) {
            $productor->makeHidden(['email', 'lat', 'lng', ...($user ? [] : ['telefono'])]);
        }

        if (! $user) {
            $publicacion->resenas->each->makeHidden(['usuario', 'usuario_id']);
        }

        return Inertia::render('Publicaciones/Show', [
            'publicacion' => $publicacion->makeHidden($esDuenioOAdmin ? [] : ['motivo_bloqueo', 'bloqueada_por', 'bloqueada_at']),
            'distancia_km' => $distanciaKm,
            'puntuacion_promedio' => $publicacion->puntuacionPromedio(),
            'mi_denuncia' => $miDenuncia,
            'mi_solicitud' => $miSolicitud,
            'es_favorito' => $esFavorito,
            'mas_del_productor' => $this->publicacionService->masDelProductor($publicacion),
        ])->withViewData([
            'vistaPrevia' => $publicacion->esVisibleSinCuenta() ? $publicacion->vistaPrevia() : null,
        ]);
    }

    /**
     * Show the form for editing the specified publication.
     * La autorización (dueño o admin) se aplica en la ruta con ->can('update', 'publicacion').
     */
    public function edit(Publicacion $publicacion): InertiaResponse
    {
        $publicacion->load(['fotos' => fn ($q) => $q->orderBy('orden')]);

        return Inertia::render('Publicaciones/Edit', [
            'publicacion' => [
                ...$publicacion->only([
                    'id', 'categoria_id', 'titulo', 'descripcion', 'precio', 'unidad', 'stock',
                ]),
                'fotos' => $publicacion->fotos,
                // Para la vista previa: si edita un admin, el productor es otro (KAN-320).
                'usuario' => $publicacion->usuario->only(['id', 'name', 'socio_validado']),
            ],
            'categorias' => Categoria::orderBy('nombre')->get(['id', 'nombre']),
            'limites_fotos' => Configuracion::limitesFotos(),
        ]);
    }

    /**
     * Update the specified publication in storage.
     */
    public function update(UpdatePublicacionRequest $request, Publicacion $publicacion): RedirectResponse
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

        return redirect()->route('publicaciones.show', $publicacion)
            ->with('success', 'Publicación actualizada exitosamente.');
    }

    /**
     * Change the publication's state (activa, pausada, vendida).
     */
    public function cambiarEstado(CambiarEstadoPublicacionRequest $request, Publicacion $publicacion): RedirectResponse
    {
        $publicacion->update($request->validated());
        $this->publicacionService->registrarEdicionDeAdmin($publicacion, $request->user());

        return back(fallback: route('publicaciones.show', $publicacion))
            ->with('success', 'Estado de la publicación actualizado exitosamente.');
    }

    /**
     * Devuelve el precio promedio sugerido para una categoría basado en publicaciones activas
     * e incluye las referencias oficiales vigentes del Consorcio (KAN-338).
     */
    public function precioSugerido(Request $request, Categoria $categoria): JsonResponse
    {
        $unidad = $request->filled('unidad') ? (string) $request->query('unidad') : null;
        $titulo = $request->filled('titulo') ? (string) $request->query('titulo') : null;

        return response()->json($this->publicacionService->precioSugerido($categoria, $unidad, $titulo));
    }

    /**
     * Devuelve las publicaciones activas georreferenciadas (cuyo dueño tiene lat y lng no nulos) para el mapa.
     */
    public function mapa(): JsonResponse
    {
        return response()->json($this->publicacionService->publicacionesMapa());
    }

    /**
     * Devuelve las publicaciones sugeridas para el usuario autenticado,
     * basadas en su historial (categorías de favoritos o reseñas),
     * priorizando socios validados del Consorcio y con fallback a las más recientes.
     */
    public function sugeridas(Request $request): JsonResponse
    {
        return response()->json($this->publicacionService->publicacionesSugeridas($request->user()));
    }
}

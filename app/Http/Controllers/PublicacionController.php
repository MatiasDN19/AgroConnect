<?php

namespace App\Http\Controllers;

use App\Http\Requests\CambiarEstadoPublicacionRequest;
use App\Http\Requests\StorePublicacionRequest;
use App\Http\Requests\UpdatePublicacionRequest;
use App\Models\Categoria;
use App\Models\Configuracion;
use App\Models\Publicacion;
use App\Models\PublicacionFoto;
use App\Models\ReferenciaMensual;
use App\Models\SolicitudCompra;
use App\Models\User;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\RedirectResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Storage;
use Inertia\Inertia;
use Inertia\Response as InertiaResponse;

class PublicacionController extends Controller
{
    /**
     * Display a listing of active publications.
     */
    public function index(Request $request): InertiaResponse
    {
        $hasUbicacion = $request->filled('lat') && $request->filled('lng');
        $q = $request->input('q');

        $query = Publicacion::query()
            ->where('publicaciones.estado', Publicacion::ESTADO_ACTIVA)
            ->when($q, function ($query, $q) {
                $query->where(function ($w) use ($q) {
                    $w->where('publicaciones.titulo', 'like', "%{$q}%")
                        ->orWhere('publicaciones.descripcion', 'like', "%{$q}%");
                });
            })
            ->when($request->filled('categoria_id'), function ($query) use ($request) {
                $query->where('publicaciones.categoria_id', $request->input('categoria_id'));
            })
            ->orderByDesc(
                User::selectRaw('COALESCE(socio_validado, 0)')->whereColumn('users.id', 'publicaciones.usuario_id')
            );

        if ($hasUbicacion) {
            $userLat = (float) $request->input('lat');
            $userLng = (float) $request->input('lng');

            // Join con users para ordenar por distancia usando la fórmula de Haversine
            $cosFormula = "cos(radians({$userLat})) * cos(radians(users.lat)) * cos(radians(users.lng) - radians({$userLng})) + sin(radians({$userLat})) * sin(radians(users.lat))";

            // MySQL/MariaDB usan LEAST/GREATEST para clamping escalar; SQLite usa min/max con 2 argumentos
            $clamped = match (DB::connection()->getDriverName()) {
                'mysql', 'mariadb' => "LEAST(1.0, GREATEST(-1.0, {$cosFormula}))",
                default => "min(1.0, max(-1.0, {$cosFormula}))",
            };

            $haversine = "(6371 * acos({$clamped}))";

            $query->join('users', 'publicaciones.usuario_id', '=', 'users.id')
                ->select('publicaciones.*')
                ->selectRaw("{$haversine} as distancia")
                ->orderByRaw('CASE WHEN users.lat IS NOT NULL AND users.lng IS NOT NULL THEN 0 ELSE 1 END')
                ->orderByRaw("{$haversine} ASC")
                ->orderBy('publicaciones.created_at', 'desc');
        } else {
            $query->latest('publicaciones.created_at');
        }

        $publicaciones = $query
            ->with([
                'categoria:id,nombre',
                'usuario:id,name,socio_validado',
                'fotos' => fn ($q) => $q->orderBy('orden')->limit(1),
            ])
            ->withAvg('resenas as puntuacion_promedio', 'puntuacion')
            ->paginate(12)
            ->withQueryString();

        $categorias = Categoria::withCount([
            'publicaciones' => fn ($q) => $q->where('estado', Publicacion::ESTADO_ACTIVA),
        ])
            ->orderBy('nombre')
            ->get(['id', 'nombre']);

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
        $user = $request->user();

        $estado = $request->input('estado');
        $estadosValidos = [
            Publicacion::ESTADO_ACTIVA,
            Publicacion::ESTADO_PAUSADA,
            Publicacion::ESTADO_VENDIDA,
            Publicacion::ESTADO_BLOQUEADA,
        ];

        $filtroEstado = in_array($estado, $estadosValidos, true) ? $estado : null;

        $publicaciones = Publicacion::query()
            ->where('usuario_id', $user->id)
            ->when($filtroEstado, fn ($q) => $q->where('estado', $filtroEstado))
            ->with([
                'categoria:id,nombre',
                'fotos' => fn ($q) => $q->orderBy('orden')->limit(1),
            ])
            ->withAvg('resenas as puntuacion_promedio', 'puntuacion')
            ->latest()
            ->paginate(12)
            ->withQueryString();

        return Inertia::render('Publicaciones/Mias', [
            'publicaciones' => $publicaciones,
            'resumen' => $this->calcularResumenProductor($user->id),
            'filtros' => [
                'estado' => $filtroEstado,
            ],
        ]);
    }

    /**
     * Calculate publications summary for a producer.
     *
     * @return array{activas: int, pausadas: int, vendidas: int, bloqueadas: int, solicitudes_pendientes: int}
     */
    private function calcularResumenProductor(int $usuarioId): array
    {
        return [
            'activas' => Publicacion::where('usuario_id', $usuarioId)->where('estado', Publicacion::ESTADO_ACTIVA)->count(),
            'pausadas' => Publicacion::where('usuario_id', $usuarioId)->where('estado', Publicacion::ESTADO_PAUSADA)->count(),
            'vendidas' => Publicacion::where('usuario_id', $usuarioId)->where('estado', Publicacion::ESTADO_VENDIDA)->count(),
            'bloqueadas' => Publicacion::where('usuario_id', $usuarioId)->where('estado', Publicacion::ESTADO_BLOQUEADA)->count(),
            'solicitudes_pendientes' => SolicitudCompra::whereHas('publicacion', fn ($q) => $q->where('usuario_id', $usuarioId))
                ->where('estado', SolicitudCompra::ESTADO_PENDIENTE)
                ->count(),
        ];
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
            $orden = 0;
            foreach ($fotos as $archivo) {
                $ruta = $archivo->store("publicaciones/{$publicacion->id}", 'public');
                $publicacion->fotos()->create([
                    'ruta' => $ruta,
                    'orden' => $orden++,
                ]);
            }
        }

        return redirect()->route('publicaciones.show', $publicacion)
            ->with('success', 'Publicación creada exitosamente.');
    }

    /**
     * Display the specified publication.
     */
    public function show(Request $request, Publicacion $publicacion): InertiaResponse
    {
        $user = $request->user();
        $esDuenioOAdmin = $user && ($user->id === $publicacion->usuario_id || $user->esAdmin());

        // Si la publicación está bloqueada y quien consulta no es dueño ni admin, responder 404 (KAN-249).
        if ($publicacion->estado === Publicacion::ESTADO_BLOQUEADA && ! $esDuenioOAdmin) {
            abort(404);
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
        $miDenuncia = $publicacion->denuncias()
            ->where('usuario_id', $request->user()->id)
            ->first(['estado', 'created_at']);

        // Última solicitud de compra del usuario logueado sobre esta publicación (KAN-116),
        // para mostrar en qué quedó en vez del botón. La última porque, si le rechazaron
        // una, puede volver a solicitar. Solo estado y fecha.
        $miSolicitud = $publicacion->solicitudesCompra()
            ->where('usuario_id', $request->user()->id)
            ->latest()
            ->latest('id')
            ->first(['estado', 'created_at']);

        // Si la publicación está marcada como favorita por el usuario logueado (KAN-247).
        $esFavorito = $publicacion->favoritos()
            ->where('usuario_id', $request->user()->id)
            ->exists();

        $user = $request->user();
        $esDuenioOAdmin = $user && ($user->id === $publicacion->usuario_id || $user->esAdmin());

        // Distancia en km entre el usuario que mira y el productor (KAN-272)
        $distanciaKm = null;
        $productor = $publicacion->usuario;
        if ($user && $user->lat !== null && $user->lng !== null && $productor && $productor->lat !== null && $productor->lng !== null) {
            $lat1 = deg2rad((float) $user->lat);
            $lng1 = deg2rad((float) $user->lng);
            $lat2 = deg2rad((float) $productor->lat);
            $lng2 = deg2rad((float) $productor->lng);

            $clampedCos = min(1.0, max(-1.0, sin($lat1) * sin($lat2) + cos($lat1) * cos($lat2) * cos($lng2 - $lng1)));
            $distanciaKm = round(6371 * acos($clampedCos), 1);
        }

        // Ocultar las coordenadas exactas de la chacra del productor (KAN-272)
        if ($productor) {
            $productor->makeHidden(['email', 'lat', 'lng']);
        }

        return Inertia::render('Publicaciones/Show', [
            'publicacion' => $publicacion->makeHidden($esDuenioOAdmin ? [] : ['motivo_bloqueo', 'bloqueada_por', 'bloqueada_at']),
            'distancia_km' => $distanciaKm,
            'puntuacion_promedio' => $publicacion->puntuacionPromedio(),
            'mi_denuncia' => $miDenuncia,
            'mi_solicitud' => $miSolicitud,
            'es_favorito' => $esFavorito,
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
        unset($validated['fotos'], $validated['fotos_eliminar']);

        $publicacion->update($validated);

        // Eliminar fotos seleccionadas
        if (! empty($fotosEliminar)) {
            $publicacion->fotos()->whereIn('id', $fotosEliminar)->get()->each(function (PublicacionFoto $foto) {
                $foto->delete();
            });
        }

        // Agregar nuevas fotos
        if (! empty($fotos)) {
            $ultimoOrden = (int) $publicacion->fotos()->max('orden');
            $orden = $ultimoOrden ? $ultimoOrden + 1 : 0;

            foreach ($fotos as $archivo) {
                $ruta = $archivo->store("publicaciones/{$publicacion->id}", 'public');
                $publicacion->fotos()->create([
                    'ruta' => $ruta,
                    'orden' => $orden++,
                ]);
            }
        }

        return redirect()->route('publicaciones.show', $publicacion)
            ->with('success', 'Publicación actualizada exitosamente.');
    }

    /**
     * Change the publication's state (activa, pausada, vendida).
     */
    public function cambiarEstado(CambiarEstadoPublicacionRequest $request, Publicacion $publicacion): RedirectResponse
    {
        $publicacion->update($request->validated());

        return back(fallback: route('publicaciones.show', $publicacion))
            ->with('success', 'Estado de la publicación actualizado exitosamente.');
    }

    /**
     * Devuelve el precio promedio sugerido para una categoría basado en publicaciones activas
     * e incluye las referencias oficiales vigentes del Consorcio (KAN-338).
     */
    public function precioSugerido(Request $request, Categoria $categoria): JsonResponse
    {
        // ?unidad=kg compara solo publicaciones con la misma unidad (KAN-132).
        // Sin unidad se comporta como antes: toda la categoría.
        $unidad = $request->filled('unidad') ? (string) $request->query('unidad') : null;
        $titulo = $request->filled('titulo') ? (string) $request->query('titulo') : null;

        $estadisticas = Publicacion::estadisticasPrecio($categoria->id, $unidad);

        // Referencias del mes actual para esta categoría con precio de referencia
        $referenciasQuery = ReferenciaMensual::query()
            ->vigentes()
            ->where('categoria_id', $categoria->id)
            ->whereNotNull('precio_referencia');

        if ($unidad) {
            $referenciasQuery->whereRaw('LOWER(TRIM(unidad)) = ?', [mb_strtolower(trim($unidad))]);
        }

        $referencias = $referenciasQuery->get()->map(function (ReferenciaMensual $ref) use ($titulo) {
            $coincide = false;
            if ($titulo) {
                // Comparar sin distinguir mayúsculas ni acentos
                $normalizar = function (string $str) {
                    $str = mb_strtolower(trim($str), 'UTF-8');
                    $reemplazos = [
                        'á' => 'a', 'é' => 'e', 'í' => 'i', 'ó' => 'o', 'ú' => 'u',
                        'ä' => 'a', 'ë' => 'e', 'ï' => 'i', 'ö' => 'o', 'ü' => 'u',
                        'ñ' => 'n',
                    ];

                    return strtr($str, $reemplazos);
                };

                $tituloNorm = $normalizar($titulo);
                $prodNorm = $normalizar($ref->producto);

                // Coincide si el título contiene el producto completo o alguna de sus palabras clave significativas (>3 letras)
                if (str_contains($tituloNorm, $prodNorm)) {
                    $coincide = true;
                } else {
                    $palabras = array_filter(explode(' ', $prodNorm), fn ($p) => mb_strlen($p) > 3);
                    foreach ($palabras as $palabra) {
                        // Buscar coincidencia de raíz de palabra (ej: "perita" con "peritas" o "tomate" con "tomates")
                        $raiz = rtrim($palabra, 's');
                        if (str_contains($tituloNorm, $raiz)) {
                            $coincide = true;
                            break;
                        }
                    }
                }
            }

            return [
                'id' => $ref->id,
                'producto' => $ref->producto,
                'unidad' => $ref->unidad,
                'precio' => (float) $ref->precio_referencia,
                'coincide' => $coincide,
            ];
        });

        return response()->json([
            'precio_promedio' => $estadisticas['promedio'] ?? null,
            'precio_mediana' => $estadisticas['mediana'] ?? null,
            'precio_minimo' => $estadisticas['minimo'] ?? null,
            'precio_maximo' => $estadisticas['maximo'] ?? null,
            'cantidad' => $estadisticas['cantidad'] ?? 0,
            'referencias' => $referencias,
        ]);
    }

    /**
     * Devuelve las publicaciones activas georreferenciadas (cuyo dueño tiene lat y lng no nulos) para el mapa.
     */
    public function mapa(): JsonResponse
    {
        $publicaciones = Publicacion::query()
            ->where('estado', Publicacion::ESTADO_ACTIVA)
            ->whereHas('usuario', function ($query) {
                $query->whereNotNull('lat')->whereNotNull('lng');
            })
            ->with('usuario:id,lat,lng')
            ->get(['id', 'usuario_id', 'titulo', 'precio', 'unidad'])
            ->map(function (Publicacion $publicacion) {
                return [
                    'id' => $publicacion->id,
                    'titulo' => $publicacion->titulo,
                    'precio' => $publicacion->precio,
                    'unidad' => $publicacion->unidad,
                    'lat' => (float) $publicacion->usuario->lat,
                    'lng' => (float) $publicacion->usuario->lng,
                ];
            });

        return response()->json($publicaciones);
    }

    /**
     * Devuelve las publicaciones sugeridas para el usuario autenticado,
     * basadas en su historial (categorías de favoritos o reseñas),
     * priorizando socios validados del Consorcio y con fallback a las más recientes.
     */
    public function sugeridas(Request $request): JsonResponse
    {
        $user = $request->user();

        // 1. Obtener categorías de interés a partir de favoritos o reseñas
        $categoriasDeInteres = collect();

        if ($user) {
            $categoriasFavoritos = $user->favoritos()
                ->with('publicacion:id,categoria_id')
                ->get()
                ->pluck('publicacion.categoria_id')
                ->filter();

            $categoriasResenas = $user->resenas()
                ->with('publicacion:id,categoria_id')
                ->get()
                ->pluck('publicacion.categoria_id')
                ->filter();

            $categoriasDeInteres = $categoriasFavoritos->merge($categoriasResenas)->unique();
        }

        // 2. Construir la consulta de publicaciones sugeridas activas.
        // No se sugieren las publicaciones del propio usuario (KAN-170).
        $query = Publicacion::query()
            ->where('publicaciones.estado', Publicacion::ESTADO_ACTIVA)
            ->when($user, fn ($q) => $q->where('publicaciones.usuario_id', '!=', $user->id));

        if ($categoriasDeInteres->isNotEmpty()) {
            $query->whereIn('publicaciones.categoria_id', $categoriasDeInteres);
        }

        // 3. Priorizar socios validados y luego más recientes
        $publicaciones = $query
            ->orderByDesc(
                User::selectRaw('COALESCE(socio_validado, 0)')->whereColumn('users.id', 'publicaciones.usuario_id')
            )
            ->latest('publicaciones.created_at')
            ->with([
                'categoria:id,nombre',
                'usuario:id,name,socio_validado',
                // Solo la portada, igual que el listado (KAN-170).
                'fotos' => fn ($q) => $q->orderBy('orden')->limit(1),
            ])
            ->withAvg('resenas as puntuacion_promedio', 'puntuacion')
            ->paginate(10);

        return response()->json($publicaciones);
    }
}

<?php

namespace App\Services;

use App\Models\Alerta;
use App\Models\Auditoria;
use App\Models\Categoria;
use App\Models\Publicacion;
use App\Models\PublicacionFoto;
use App\Models\ReferenciaMensual;
use App\Models\Resena;
use App\Models\SolicitudCompra;
use App\Models\User;
use Illuminate\Contracts\Pagination\LengthAwarePaginator;
use Illuminate\Database\Eloquent\Builder;
use Illuminate\Database\Eloquent\Collection;
use Illuminate\Http\UploadedFile;
use Illuminate\Support\Collection as SupportCollection;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Storage;

class PublicacionService
{
    public function __construct(
        protected SolicitudCompraService $solicitudService
    ) {}

    /**
     * Elimina una publicación desde la moderación. No se borra de la base: deja de
     * verse, pero conserva fotos, reseñas y denuncias para poder revisarla o restaurarla.
     * Las solicitudes de compra pendientes se rechazan y se les avisa a los compradores.
     */
    public function eliminar(Publicacion $publicacion, User $admin): void
    {
        $rechazadas = DB::transaction(function () use ($publicacion, $admin) {
            $publicacion->delete();

            $rechazadas = $this->solicitudService->rechazarPendientes($publicacion);

            // Las alertas que llevaban a la publicación dejan de enlazarla: daría 404.
            Alerta::where('publicacion_id', $publicacion->id)->update(['publicacion_id' => null]);

            Auditoria::registrar(
                admin: $admin,
                accion: 'eliminar_publicacion',
                auditable: $publicacion,
                detalle: [
                    'publicacion_id' => $publicacion->id,
                    'titulo' => $publicacion->titulo,
                ],
            );

            return $rechazadas;
        });

        // Fuera de la transacción: si algo falla arriba, no se avisa de algo que no pasó.
        $this->solicitudService->avisarPublicacionEliminada($rechazadas, $publicacion);
    }

    /**
     * Si un administrador editó la publicación de otro, registra qué cambió. Lo que cada
     * uno hace con las suyas no se registra. Se llama después de guardar.
     */
    public function registrarEdicionDeAdmin(
        Publicacion $publicacion,
        User $usuario,
        int $fotosAgregadas = 0,
        int $fotosEliminadas = 0,
    ): void {
        if (! $usuario->esAdmin() || $usuario->id === $publicacion->usuario_id) {
            return;
        }

        $fotos = [];
        if ($fotosAgregadas > 0) {
            $fotos[] = ['campo' => 'fotos_agregadas', 'antes' => null, 'despues' => $fotosAgregadas];
        }
        if ($fotosEliminadas > 0) {
            $fotos[] = ['campo' => 'fotos_eliminadas', 'antes' => null, 'despues' => $fotosEliminadas];
        }

        Auditoria::registrarCambios($usuario, 'editar_publicacion', $publicacion, $publicacion->titulo, $fotos);
    }

    /**
     * Restaura una publicación eliminada. Si estaba activa vuelve pausada, para que el
     * productor decida cuándo mostrarla. Si estaba bloqueada, sigue bloqueada.
     */
    public function restaurar(Publicacion $publicacion, User $admin): void
    {
        DB::transaction(function () use ($publicacion, $admin): void {
            if ($publicacion->estado === Publicacion::ESTADO_ACTIVA) {
                $publicacion->estado = Publicacion::ESTADO_PAUSADA;
            }

            $publicacion->restore();

            Auditoria::registrar(
                admin: $admin,
                accion: 'restaurar_publicacion',
                auditable: $publicacion,
                detalle: ['titulo' => $publicacion->titulo],
            );
        });
    }

    /**
     * Construye la consulta base del listado público de publicaciones activas,
     * compartida entre el controlador web y el controlador de la API.
     *
     * @return Builder<Publicacion>
     */
    public function consultaMarketplace(?string $q = null, mixed $categoriaId = null, ?float $lat = null, ?float $lng = null): Builder
    {
        $query = Publicacion::query()
            ->where('publicaciones.estado', Publicacion::ESTADO_ACTIVA)
            ->when($q, function (Builder $query, string $q) {
                $query->where(function (Builder $w) use ($q) {
                    $w->where('publicaciones.titulo', 'like', "%{$q}%")
                        ->orWhere('publicaciones.descripcion', 'like', "%{$q}%");
                });
            })
            ->when($categoriaId !== null && $categoriaId !== '', function (Builder $query) use ($categoriaId) {
                $query->where('publicaciones.categoria_id', $categoriaId);
            })
            ->orderByDesc(
                User::selectRaw('COALESCE(socio_validado, 0)')->whereColumn('users.id', 'publicaciones.usuario_id')
            );

        if ($lat !== null && $lng !== null) {
            $cosFormula = "cos(radians({$lat})) * cos(radians(users.lat)) * cos(radians(users.lng) - radians({$lng})) + sin(radians({$lat})) * sin(radians(users.lat))";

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
            $query->latest('publicaciones.created_at')
                ->latest('publicaciones.id');
        }

        return $query;
    }

    /**
     * Categorías ordenadas alfabéticamente con su cantidad de publicaciones activas.
     *
     * @return Collection<int, Categoria>
     */
    public function categoriasConConteo(): Collection
    {
        return Categoria::withCount([
            'publicaciones' => fn ($q) => $q->where('estado', Publicacion::ESTADO_ACTIVA),
        ])
            ->orderBy('nombre')
            ->get();
    }

    /**
     * Almacena fotos nuevas asociadas a una publicación preservando el orden. Las guarda
     * sin la ubicación ni los demás datos ocultos que agregan las cámaras.
     *
     * @param  array<int, UploadedFile>  $fotos
     */
    public function guardarFotos(Publicacion $publicacion, array $fotos, int $ordenInicial = 0): void
    {
        $orden = $ordenInicial;

        foreach ($fotos as $archivo) {
            if (! $archivo instanceof UploadedFile) {
                continue;
            }

            $ruta = "publicaciones/{$publicacion->id}/{$archivo->hashName()}";
            Storage::disk('public')->put($ruta, LimpiadorFotos::limpiar($archivo->getContent()));
            $publicacion->fotos()->create([
                'ruta' => $ruta,
                'orden' => $orden++,
            ]);
        }
    }

    /**
     * Elimina, reordena y agrega fotos de una publicación.
     *
     * @param  array<int, UploadedFile>  $fotosNuevas
     * @param  array<int, int|string>  $fotosEliminar
     * @param  array<int, int|string>|null  $fotosOrden
     */
    public function actualizarFotos(
        Publicacion $publicacion,
        array $fotosNuevas = [],
        array $fotosEliminar = [],
        ?array $fotosOrden = null,
    ): void {
        if (! empty($fotosEliminar)) {
            $publicacion->fotos()
                ->whereIn('id', $fotosEliminar)
                ->get()
                ->each(function (PublicacionFoto $foto) {
                    $foto->delete();
                });
        }

        if (! empty($fotosOrden)) {
            $orden = 0;
            foreach ($fotosOrden as $fotoId) {
                $actualizadas = $publicacion->fotos()
                    ->where('id', $fotoId)
                    ->update(['orden' => $orden]);
                if ($actualizadas > 0) {
                    $orden++;
                }
            }
        }

        if (! empty($fotosNuevas)) {
            $ultimoOrden = $publicacion->fotos()->max('orden');
            $ordenInicial = $ultimoOrden !== null ? ((int) $ultimoOrden + 1) : 0;
            $this->guardarFotos($publicacion, $fotosNuevas, $ordenInicial);
        }
    }

    /**
     * Listado de publicaciones del productor autenticado (todos los estados) + resumen.
     *
     * @return array<string, mixed>
     */
    public function misPublicaciones(User $user, ?string $estado = null): array
    {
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

        return [
            'publicaciones' => $publicaciones,
            'resumen' => [
                'activas' => Publicacion::where('usuario_id', $user->id)->where('estado', Publicacion::ESTADO_ACTIVA)->count(),
                'pausadas' => Publicacion::where('usuario_id', $user->id)->where('estado', Publicacion::ESTADO_PAUSADA)->count(),
                'vendidas' => Publicacion::where('usuario_id', $user->id)->where('estado', Publicacion::ESTADO_VENDIDA)->count(),
                'bloqueadas' => Publicacion::where('usuario_id', $user->id)->where('estado', Publicacion::ESTADO_BLOQUEADA)->count(),
                'solicitudes_pendientes' => SolicitudCompra::whereHas('publicacion', fn ($q) => $q->where('usuario_id', $user->id))
                    ->where('estado', SolicitudCompra::ESTADO_PENDIENTE)
                    ->count(),
            ],
            'filtros' => [
                'estado' => $filtroEstado,
            ],
        ];
    }

    /**
     * Calcula el precio sugerido del marketplace y las referencias oficiales vigentes del Consorcio.
     *
     * @return array<string, mixed>
     */
    public function precioSugerido(Categoria $categoria, ?string $unidad = null, ?string $titulo = null): array
    {
        $estadisticas = Publicacion::estadisticasPrecio($categoria->id, $unidad);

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

                if (str_contains($tituloNorm, $prodNorm)) {
                    $coincide = true;
                } else {
                    $palabras = array_filter(explode(' ', $prodNorm), fn ($p) => mb_strlen($p) > 3);
                    foreach ($palabras as $palabra) {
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

        return [
            'precio_promedio' => $estadisticas['promedio'] ?? null,
            'precio_mediana' => $estadisticas['mediana'] ?? null,
            'precio_minimo' => $estadisticas['minimo'] ?? null,
            'precio_maximo' => $estadisticas['maximo'] ?? null,
            'cantidad' => $estadisticas['cantidad'] ?? 0,
            'referencias' => $referencias,
        ];
    }

    /**
     * Publicaciones activas georreferenciadas para el mapa.
     *
     * @return SupportCollection<int, array<string, mixed>>
     */
    public function publicacionesMapa(): SupportCollection
    {
        return Publicacion::query()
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
    }

    /**
     * Datos públicos del perfil de un productor (aborta con 404 si no es productor o está inhabilitado).
     *
     * @return array<string, mixed>
     */
    public function perfilPublicoProductor(User $usuario): array
    {
        if (! $usuario->esProductor() || $usuario->estaInhabilitado()) {
            abort(404);
        }

        $publicaciones = $usuario->publicaciones()
            ->where('estado', Publicacion::ESTADO_ACTIVA)
            ->with([
                'categoria:id,nombre',
                'usuario:id,name,socio_validado',
                'fotos' => fn ($q) => $q->orderBy('orden')->limit(1),
            ])
            ->withAvg('resenas as puntuacion_promedio', 'puntuacion')
            ->latest('created_at')
            ->latest('id')
            ->paginate(12)
            ->withQueryString();

        $resenasStats = Resena::query()
            ->whereHas('publicacion', fn ($q) => $q->where('usuario_id', $usuario->id))
            ->selectRaw('COUNT(*) as total, AVG(puntuacion) as promedio')
            ->first();

        $cantidadResenas = (int) ($resenasStats?->total ?? 0);
        $promedioResenas = $cantidadResenas > 0 ? round((float) $resenasStats->promedio, 2) : null;

        return [
            'productor' => [
                'id' => $usuario->id,
                'name' => $usuario->name,
                'socio_validado' => (bool) $usuario->socio_validado,
                'localidad' => $usuario->localidad,
                'created_at' => $usuario->created_at,
            ],
            'publicaciones' => $publicaciones,
            'puntuacion_promedio' => $promedioResenas,
            'promedio_resenas' => $promedioResenas,
            'cantidad_resenas' => $cantidadResenas,
        ];
    }

    /**
     * Otras publicaciones activas del mismo productor, para el pie del detalle.
     *
     * @return Collection<int, Publicacion>
     */
    public function masDelProductor(Publicacion $publicacion): Collection
    {
        return Publicacion::query()
            ->where('usuario_id', $publicacion->usuario_id)
            ->whereKeyNot($publicacion->id)
            ->where('estado', Publicacion::ESTADO_ACTIVA)
            ->with([
                'categoria:id,nombre',
                'usuario:id,name,socio_validado',
                'fotos' => fn ($q) => $q->orderBy('orden')->limit(1),
            ])
            ->withAvg('resenas as puntuacion_promedio', 'puntuacion')
            ->latest('created_at')
            ->latest('id')
            ->limit(10)
            ->get();
    }

    /**
     * Publicaciones sugeridas para el usuario autenticado basadas en su historial
     * (categorías de favoritos o reseñas), priorizando socios validados del Consorcio.
     */
    public function publicacionesSugeridas(?User $user): LengthAwarePaginator
    {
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

        $query = Publicacion::query()
            ->where('publicaciones.estado', Publicacion::ESTADO_ACTIVA)
            ->when($user, fn ($q) => $q->where('publicaciones.usuario_id', '!=', $user->id));

        if ($categoriasDeInteres->isNotEmpty()) {
            $query->whereIn('publicaciones.categoria_id', $categoriasDeInteres);
        }

        return $query
            ->orderByDesc(
                User::selectRaw('COALESCE(socio_validado, 0)')->whereColumn('users.id', 'publicaciones.usuario_id')
            )
            ->latest('publicaciones.created_at')
            ->with([
                'categoria:id,nombre',
                'usuario:id,name,telefono,localidad,socio_validado',
                'fotos' => fn ($q) => $q->orderBy('orden')->limit(1),
            ])
            ->withAvg('resenas as puntuacion_promedio', 'puntuacion')
            ->paginate(10);
    }
}

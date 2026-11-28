<?php

namespace App\Services;

use App\Models\Categoria;
use App\Models\Publicacion;
use App\Models\PublicacionFoto;
use App\Models\User;
use Illuminate\Database\Eloquent\Builder;
use Illuminate\Database\Eloquent\Collection;
use Illuminate\Http\UploadedFile;
use Illuminate\Support\Facades\DB;

class PublicacionService
{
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
     * Almacena fotos nuevas asociadas a una publicación preservando el orden.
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

            $ruta = $archivo->store("publicaciones/{$publicacion->id}", 'public');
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
}

<?php

namespace App\Http\Resources;

use App\Models\Publicacion;
use Illuminate\Http\Request;
use Illuminate\Http\Resources\Json\JsonResource;

class PublicacionResource extends JsonResource
{
    /**
     * Transform the resource into an array.
     *
     * @return array<string, mixed>
     */
    public function toArray(Request $request): array
    {
        return [
            'id' => $this->id,
            'usuario_id' => $this->usuario_id,
            'categoria_id' => $this->categoria_id,
            'titulo' => $this->titulo,
            'descripcion' => $this->descripcion,
            'precio' => $this->precio,
            'unidad' => $this->unidad,
            'stock' => $this->stock,
            'estado' => $this->estado,
            'motivo_bloqueo' => $this->when(
                $this->estado === Publicacion::ESTADO_BLOQUEADA && $request->user()?->id === $this->usuario_id,
                $this->motivo_bloqueo
            ),
            'distancia' => $this->whenNotNull($this->distancia),
            'distancia_km' => $this->whenNotNull($this->distancia_km),
            'es_favorito' => $this->when(isset($this->es_favorito), (bool) $this->es_favorito),
            'mi_solicitud' => $this->when(
                array_key_exists('mi_solicitud', $this->resource->getAttributes()),
                fn () => $this->resource->getAttribute('mi_solicitud')
            ),
            'mi_denuncia' => $this->when(
                array_key_exists('mi_denuncia', $this->resource->getAttributes()),
                fn () => $this->resource->getAttribute('mi_denuncia')
            ),
            'puntuacion_promedio' => isset($this->puntuacion_promedio)
                ? (float) $this->puntuacion_promedio
                : ($this->relationLoaded('resenas') ? $this->puntuacionPromedio() : null),
            'usuario' => $this->whenLoaded('usuario', fn () => [
                'id' => $this->usuario->id,
                'name' => $this->usuario->name,
                'telefono' => $this->usuario->telefono,
                'localidad' => $this->usuario->localidad,
                'socio_validado' => (bool) $this->usuario->socio_validado,
            ]),
            'categoria' => new CategoriaResource($this->whenLoaded('categoria')),
            'fotos' => $this->whenLoaded('fotos', fn () => $this->fotos->map(fn ($foto) => [
                'id' => $foto->id,
                'ruta' => $foto->ruta,
                'url' => $foto->url,
                'orden' => $foto->orden,
            ])->values()),
            'resenas' => $this->whenLoaded('resenas'),
            'created_at' => $this->created_at,
            'updated_at' => $this->updated_at,
        ];
    }
}

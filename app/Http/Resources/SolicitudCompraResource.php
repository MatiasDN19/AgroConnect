<?php

namespace App\Http\Resources;

use App\Models\SolicitudCompra;
use Illuminate\Http\Request;
use Illuminate\Http\Resources\Json\JsonResource;

class SolicitudCompraResource extends JsonResource
{
    /**
     * Transform the resource into an array.
     *
     * @return array<string, mixed>
     */
    public function toArray(Request $request): array
    {
        $user = $request->user();
        $esComprador = $user && $user->id === $this->usuario_id;
        $esAceptada = $this->estado === SolicitudCompra::ESTADO_ACEPTADA;

        $comprador = $this->relationLoaded('usuario') ? $this->usuario : null;
        $productor = $this->relationLoaded('publicacion') ? $this->publicacion?->usuario : null;

        return [
            'id' => $this->id,
            'publicacion_id' => $this->publicacion_id,
            'usuario_id' => $this->usuario_id,
            'cantidad' => $this->cantidad,
            'mensaje' => $this->mensaje,
            'estado' => $this->estado,
            'created_at' => $this->created_at,
            'updated_at' => $this->updated_at,
            'publicacion' => $this->whenLoaded('publicacion', function () {
                return [
                    'id' => $this->publicacion->id,
                    'titulo' => $this->publicacion->titulo,
                    'precio' => $this->publicacion->precio,
                    'unidad' => $this->publicacion->unidad,
                    'portada' => $this->publicacion->relationLoaded('fotos') ? $this->publicacion->fotos?->first()?->url : null,
                    'fotos' => $this->publicacion->relationLoaded('fotos') ? $this->publicacion->fotos : null,
                ];
            }),
            // Datos del comprador (visto por el productor): teléfono y email solo si fue aceptada
            'comprador' => $this->when($comprador !== null, function () use ($comprador, $esAceptada) {
                return [
                    'id' => $comprador->id,
                    'name' => $comprador->name,
                    ...($esAceptada ? [
                        'email' => $comprador->email,
                        'telefono' => $comprador->telefono,
                    ] : []),
                ];
            }),
            // Datos del productor (visto por el comprador en enviadas): teléfono solo si fue aceptada
            'productor' => $this->when($productor !== null && $esComprador, function () use ($productor, $esAceptada) {
                return [
                    'id' => $productor->id,
                    'name' => $productor->name,
                    'socio_validado' => (bool) $productor->socio_validado,
                    ...($esAceptada ? [
                        'telefono' => $productor->telefono,
                    ] : []),
                ];
            }),
        ];
    }
}

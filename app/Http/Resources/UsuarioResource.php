<?php

namespace App\Http\Resources;

use Illuminate\Http\Request;
use Illuminate\Http\Resources\Json\JsonResource;

class UsuarioResource extends JsonResource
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
            'name' => $this->name,
            'email' => $this->email,
            'rol' => $this->rol,
            'telefono' => $this->telefono,
            'lat' => $this->lat !== null ? (float) $this->lat : null,
            'lng' => $this->lng !== null ? (float) $this->lng : null,
            'localidad' => $this->localidad,
            'notificar_por_mail' => (bool) $this->notificar_por_mail,
            'numero_socio' => $this->numero_socio,
            'socio_validado' => (bool) $this->socio_validado,
            'email_verified_at' => $this->email_verified_at,
        ];
    }
}

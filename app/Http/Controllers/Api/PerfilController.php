<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Http\Requests\ProfileUpdateRequest;
use App\Http\Requests\UpdateNumeroSocioRequest;
use App\Http\Resources\UsuarioResource;
use Illuminate\Http\Request;

class PerfilController extends Controller
{
    /**
     * Devuelve el perfil del usuario autenticado.
     */
    public function show(Request $request): UsuarioResource
    {
        return new UsuarioResource($request->user());
    }

    /**
     * Actualiza los datos del perfil reutilizando las validaciones web (ProfileUpdateRequest).
     */
    public function update(ProfileUpdateRequest $request): UsuarioResource
    {
        $user = $request->user()->actualizarPerfil($request->validated());

        return new UsuarioResource($user);
    }

    /**
     * Registra o actualiza el número de socio dejando la validación pendiente.
     */
    public function solicitarSocio(UpdateNumeroSocioRequest $request): UsuarioResource
    {
        $user = $request->user()->solicitarValidacionSocio($request->validated('numero_socio'));

        return (new UsuarioResource($user))->additional([
            'message' => 'Número de socio enviado. Pendiente de validación por el Consorcio.',
        ]);
    }
}

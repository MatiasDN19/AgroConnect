<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Http\Resources\UsuarioResource;
use App\Models\User;
use App\Services\SocialAuthService;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Validation\Rule;

class SocialController extends Controller
{
    private const PROVEEDORES_PERMITIDOS = ['google', 'facebook'];

    public function __construct(private SocialAuthService $socialAuthService) {}

    /**
     * Autentica al usuario desde la app móvil usando un token nativo de Google o Facebook.
     */
    public function login(Request $request, string $proveedor): JsonResponse
    {
        abort_if(! in_array($proveedor, self::PROVEEDORES_PERMITIDOS, true), 404);

        $validated = $request->validate([
            'token' => ['required', 'string'],
        ], [
            'token.required' => 'El token de autenticación es obligatorio.',
        ]);

        try {
            $perfilSocial = $this->socialAuthService->resolverPerfilDesdeToken($proveedor, $validated['token']);
        } catch (\Throwable) {
            return response()->json([
                'message' => 'El token de '.ucfirst($proveedor).' es inválido o venció.',
                'code' => 'token_social_invalido',
            ], 401);
        }

        if (empty($perfilSocial['email'])) {
            return response()->json([
                'message' => 'La cuenta de '.ucfirst($proveedor).' no tiene un correo electrónico asociado.',
                'code' => 'token_social_invalido',
            ], 401);
        }

        $resultado = $this->socialAuthService->encontrarOVincularUsuario($proveedor, $perfilSocial);
        $user = $resultado['user'];

        if ($user->estaInhabilitado()) {
            return response()->json([
                'message' => 'Tu cuenta fue inhabilitada, contactá al administrador.',
                'code' => 'cuenta_inhabilitada',
            ], 403);
        }

        $token = $user->createToken('mobile')->plainTextToken;

        return response()->json([
            'token' => $token,
            'user' => (new UsuarioResource($user))->resolve($request),
            'necesita_rol' => (bool) $user->rol_pendiente,
        ]);
    }

    /**
     * Permite elegir el rol (productor o comprador) en el primer ingreso con red social.
     */
    public function elegirRol(Request $request): JsonResponse
    {
        $user = $request->user();

        if (! $user->rol_pendiente) {
            return response()->json([
                'message' => 'Tu cuenta ya tiene un rol asignado.',
                'code' => 'rol_ya_asignado',
            ], 403);
        }

        $validated = $request->validate([
            'rol' => ['required', 'string', Rule::in([User::ROL_PRODUCTOR, User::ROL_COMPRADOR])],
        ]);

        $user->update([
            'rol' => $validated['rol'],
            'rol_pendiente' => false,
        ]);

        return response()->json([
            'message' => 'Rol guardado correctamente.',
            'user' => (new UsuarioResource($user->fresh()))->resolve($request),
        ]);
    }
}

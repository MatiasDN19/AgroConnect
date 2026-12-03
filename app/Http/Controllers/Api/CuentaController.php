<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Http\Requests\EliminarCuentaRequest;
use App\Services\CuentaService;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Hash;
use Illuminate\Support\Facades\Password;
use Illuminate\Validation\Rules\Password as PasswordRule;
use Illuminate\Validation\ValidationException;

class CuentaController extends Controller
{
    /**
     * Reenvía el enlace de verificación de correo electrónico al usuario autenticado.
     */
    public function reenviarVerificacion(Request $request): JsonResponse
    {
        if ($request->user()->hasVerifiedEmail()) {
            return response()->json([
                'message' => 'El correo electrónico ya está verificado.',
            ]);
        }

        $request->user()->sendEmailVerificationNotification();

        return response()->json([
            'message' => 'Se envió un nuevo enlace de verificación a tu correo.',
        ]);
    }

    /**
     * Envía el enlace para restablecer la contraseña al correo indicado (mismo mail que la web).
     *
     * @throws ValidationException
     */
    public function olvideContrasena(Request $request): JsonResponse
    {
        $request->validate([
            'email' => ['required', 'email'],
        ]);

        $status = Password::sendResetLink($request->only('email'));

        if ($status === Password::RESET_LINK_SENT) {
            return response()->json([
                'message' => __($status),
            ]);
        }

        throw ValidationException::withMessages([
            'email' => [trans($status)],
        ]);
    }

    /**
     * Cambia la contraseña del usuario autenticado verificando la actual y revocando otros tokens.
     */
    public function cambiarContrasena(Request $request): JsonResponse
    {
        $validated = $request->validate([
            'current_password' => ['required', 'current_password'],
            'password' => ['required', PasswordRule::defaults(), 'confirmed'],
        ]);

        $user = $request->user();

        $user->update([
            'password' => Hash::make($validated['password']),
        ]);

        $tokenActualId = $user->currentAccessToken()?->id;

        $user->tokens()
            ->when($tokenActualId, fn ($query) => $query->where('id', '!=', $tokenActualId))
            ->delete();

        return response()->json([
            'message' => 'Contraseña actualizada correctamente.',
        ]);
    }

    /**
     * Elimina definitivamente la cuenta del usuario autenticado, borra sus datos
     * y archivos asociados y revoca todos sus tokens de Sanctum.
     */
    public function eliminarCuenta(EliminarCuentaRequest $request, CuentaService $cuentaService): JsonResponse
    {
        $user = $request->user();

        if ($cuentaService->esUltimoAdminActivo($user)) {
            return response()->json([
                'message' => 'No podés eliminar tu cuenta porque sos el único administrador activo de la plataforma.',
                'code' => 'ultimo_administrador',
            ], 403);
        }

        $cuentaService->eliminarCuenta($user);

        return response()->json([
            'message' => 'Tu cuenta y todos tus datos fueron eliminados correctamente.',
        ]);
    }
}

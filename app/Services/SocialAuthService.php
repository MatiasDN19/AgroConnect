<?php

namespace App\Services;

use App\Models\CuentaSocial;
use App\Models\User;
use Illuminate\Support\Facades\Hash;
use Illuminate\Support\Facades\Http;
use Illuminate\Support\Str;
use InvalidArgumentException;
use Laravel\Socialite\Facades\Socialite;

class SocialAuthService
{
    /**
     * Obtiene el perfil del proveedor a partir de un token nativo (id_token JWT de Google o access_token OAuth).
     *
     * @return array{id: string, email: string|null, name: string|null, nickname: string|null}
     */
    public function resolverPerfilDesdeToken(string $proveedor, string $token): array
    {
        if ($proveedor === 'google' && substr_count($token, '.') === 2) {
            $response = Http::timeout(8)->get('https://oauth2.googleapis.com/tokeninfo', [
                'id_token' => $token,
            ]);

            if (! $response->ok()) {
                throw new InvalidArgumentException('El token de Google no es válido.');
            }

            $payload = $response->json();
            $sub = $payload['sub'] ?? null;
            $email = $payload['email'] ?? null;
            $emailVerificado = filter_var($payload['email_verified'] ?? false, FILTER_VALIDATE_BOOLEAN);

            if (! $sub || ! $email || ! $emailVerificado) {
                throw new InvalidArgumentException('El token de Google no contiene una cuenta verificada.');
            }

            $clientIdsPermitidos = array_values(array_filter([
                config('services.google.client_id'),
                config('services.google.android_client_id'),
                config('services.google.ios_client_id'),
            ]));

            if (! empty($clientIdsPermitidos) && ! in_array($payload['aud'] ?? null, $clientIdsPermitidos, true)) {
                throw new InvalidArgumentException('El token de Google no corresponde a esta aplicación.');
            }

            return [
                'id' => (string) $sub,
                'email' => (string) $email,
                'name' => isset($payload['name']) ? (string) $payload['name'] : null,
                'nickname' => null,
            ];
        }

        $socialUser = Socialite::driver($proveedor)->stateless()->userFromToken($token);

        return [
            'id' => (string) $socialUser->getId(),
            'email' => $socialUser->getEmail(),
            'name' => $socialUser->getName(),
            'nickname' => $socialUser->getNickname(),
        ];
    }

    /**
     * Busca, vincula o crea la cuenta del usuario autenticado por red social.
     *
     * @param  array{id: string, email: string|null, name: string|null, nickname: string|null}  $perfilSocial
     * @return array{user: User, es_nuevo: bool}
     */
    public function encontrarOVincularUsuario(string $proveedor, array $perfilSocial): array
    {
        $cuentaSocial = CuentaSocial::where('proveedor', $proveedor)
            ->where('proveedor_id', $perfilSocial['id'])
            ->first();

        $esNuevo = false;

        if ($cuentaSocial) {
            $user = $cuentaSocial->usuario;
        } else {
            $user = User::where('email', $perfilSocial['email'])->first();

            if ($user) {
                if (! $user->hasVerifiedEmail()) {
                    $user->forceFill(['email_verified_at' => now()])->save();
                }

                $user->cuentasSociales()->create([
                    'proveedor' => $proveedor,
                    'proveedor_id' => $perfilSocial['id'],
                ]);
            } else {
                $user = User::create([
                    'name' => $perfilSocial['name'] ?: $perfilSocial['nickname'] ?: 'Usuario',
                    'email' => $perfilSocial['email'],
                    'password' => Hash::make(Str::random(32)),
                    'rol' => User::ROL_PRODUCTOR,
                    'rol_pendiente' => true,
                ]);
                $user->forceFill(['email_verified_at' => now()])->save();

                $user->cuentasSociales()->create([
                    'proveedor' => $proveedor,
                    'proveedor_id' => $perfilSocial['id'],
                ]);

                $esNuevo = true;
            }
        }

        return [
            'user' => $user,
            'es_nuevo' => $esNuevo,
        ];
    }
}

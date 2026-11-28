<?php

namespace App\Http\Controllers\Auth;

use App\Http\Controllers\Controller;
use App\Models\User;
use App\Services\SocialAuthService;
use Illuminate\Http\RedirectResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Auth;
use Illuminate\Validation\Rule;
use Inertia\Inertia;
use Inertia\Response;
use Laravel\Socialite\Facades\Socialite;
use Symfony\Component\HttpFoundation\RedirectResponse as SymfonyRedirectResponse;

class SocialController extends Controller
{
    private const PROVEEDORES_PERMITIDOS = ['google', 'facebook', 'apple'];

    public function __construct(private SocialAuthService $socialAuthService) {}

    /**
     * Redirigir al proveedor OAuth.
     */
    public function redirigir(string $proveedor): RedirectResponse|SymfonyRedirectResponse
    {
        abort_if(! in_array($proveedor, self::PROVEEDORES_PERMITIDOS), 404);

        return Socialite::driver($proveedor)->redirect();
    }

    /**
     * Procesar el callback del proveedor OAuth.
     */
    public function callback(string $proveedor): RedirectResponse
    {
        abort_if(! in_array($proveedor, self::PROVEEDORES_PERMITIDOS), 404);

        try {
            $socialUser = Socialite::driver($proveedor)->user();
        } catch (\Throwable $e) {
            return redirect()->route('login')->withErrors([
                'email' => 'No se pudo autenticar con '.ucfirst($proveedor).'. Por favor intentá nuevamente.',
            ]);
        }

        $email = $socialUser->getEmail();

        if (! $email) {
            return redirect()->route('login')->withErrors([
                'email' => 'La cuenta de '.ucfirst($proveedor).' no tiene un correo electrónico asociado.',
            ]);
        }

        $resultado = $this->socialAuthService->encontrarOVincularUsuario($proveedor, [
            'id' => (string) $socialUser->getId(),
            'email' => $email,
            'name' => $socialUser->getName(),
            'nickname' => $socialUser->getNickname(),
        ]);

        $user = $resultado['user'];
        $esNuevo = $resultado['es_nuevo'];

        if ($user->estaInhabilitado()) {
            return redirect()->route('login')->withErrors([
                'email' => 'Tu cuenta fue inhabilitada, contactá al administrador.',
            ]);
        }

        Auth::login($user);
        request()->session()->regenerate();

        if ($esNuevo) {
            return redirect()->route('rol.elegir');
        }

        return redirect()->intended(route('publicaciones.index', absolute: false));
    }

    /**
     * Mostrar la vista para elegir rol en el primer ingreso con red social.
     */
    public function mostrarElegirRol(): Response
    {
        return Inertia::render('Auth/ElegirRol');
    }

    /**
     * Guardar el rol seleccionado por el usuario.
     */
    public function guardarRol(Request $request): RedirectResponse
    {
        $validated = $request->validate([
            'rol' => ['required', 'string', Rule::in([User::ROL_PRODUCTOR, User::ROL_COMPRADOR])],
        ]);

        $request->user()->update([
            'rol' => $validated['rol'],
            'rol_pendiente' => false,
        ]);

        return redirect()->route('publicaciones.index');
    }
}

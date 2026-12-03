<?php

namespace App\Http\Controllers\Auth;

use App\Http\Controllers\Controller;
use App\Http\Requests\Auth\LoginRequest;
use App\Mail\CodigoVerificacionMail;
use App\Models\CodigoVerificacion;
use Illuminate\Http\RedirectResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Auth;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Hash;
use Illuminate\Support\Facades\Log;
use Illuminate\Support\Facades\Mail;
use Illuminate\Support\Facades\Route;
use Inertia\Inertia;
use Inertia\Response;
use Throwable;

class AuthenticatedSessionController extends Controller
{
    /**
     * Display the login view.
     */
    public function create(): Response
    {
        return Inertia::render('Auth/Login', [
            'canResetPassword' => Route::has('password.request'),
            'status' => session('status'),
        ]);
    }

    /**
     * Handle an incoming authentication request.
     */
    public function store(LoginRequest $request): RedirectResponse
    {
        $request->authenticate();

        $request->session()->regenerate();

        $user = Auth::user();

        if ($user && $user->esAdmin()) {
            try {
                DB::transaction(function () use ($user): void {
                    CodigoVerificacion::where('usuario_id', $user->id)->delete();

                    $codigo = str_pad((string) random_int(0, 999999), 6, '0', STR_PAD_LEFT);

                    CodigoVerificacion::create([
                        'usuario_id' => $user->id,
                        'codigo' => Hash::make($codigo),
                        'expira_at' => now()->addMinutes(10),
                        'intentos' => 0,
                    ]);

                    Mail::to($user->email)->send(new CodigoVerificacionMail($codigo));
                });
            } catch (Throwable $e) {
                Log::error('Error al enviar código de verificación 2FA al iniciar sesión.', [
                    'usuario_id' => $user->id,
                    'error' => $e->getMessage(),
                ]);

                Auth::guard('web')->logout();
                $request->session()->invalidate();
                $request->session()->regenerateToken();

                return redirect()->route('login')->withErrors([
                    'email' => 'No pudimos enviar el código de verificación a tu correo. Intentá nuevamente en unos minutos.',
                ]);
            }

            $request->session()->put('dos_pasos_pendiente', true);

            return redirect()->route('dos-pasos.index');
        }

        return redirect()->intended(route('publicaciones.index', absolute: false));
    }

    /**
     * Destroy an authenticated session.
     */
    public function destroy(Request $request): RedirectResponse
    {
        Auth::guard('web')->logout();

        $request->session()->invalidate();

        $request->session()->regenerateToken();

        return redirect('/');
    }
}

<?php

namespace App\Http\Controllers\Auth;

use App\Http\Controllers\Controller;
use App\Mail\CodigoVerificacionMail;
use App\Models\CodigoVerificacion;
use Illuminate\Http\RedirectResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Hash;
use Illuminate\Support\Facades\Log;
use Illuminate\Support\Facades\Mail;
use Illuminate\Validation\ValidationException;
use Inertia\Inertia;
use Inertia\Response;
use Throwable;

class DosPasosController extends Controller
{
    /**
     * Muestra la pantalla para ingresar el código de verificación en dos pasos.
     */
    public function create(Request $request): Response|RedirectResponse
    {
        $user = $request->user();

        if (! $user || ! $user->esAdmin() || ! $request->session()->get('dos_pasos_pendiente', false)) {
            return redirect()->route('publicaciones.index');
        }

        return Inertia::render('Auth/DosPasos', [
            'email' => $user->email,
            'status' => session('status'),
        ]);
    }

    /**
     * Verifica el código ingresado por el administrador.
     */
    public function store(Request $request): RedirectResponse
    {
        $user = $request->user();

        if (! $user || ! $user->esAdmin() || ! $request->session()->get('dos_pasos_pendiente', false)) {
            return redirect()->route('publicaciones.index');
        }

        $request->validate([
            'codigo' => ['required', 'string'],
        ], [
            'codigo.required' => 'Ingresá el código de verificación.',
        ]);

        $codigoRegistro = CodigoVerificacion::where('usuario_id', $user->id)->first();

        if (! $codigoRegistro || $codigoRegistro->estaVencido()) {
            throw ValidationException::withMessages([
                'codigo' => 'El código venció o es inválido. Por favor, solicitá uno nuevo.',
            ]);
        }

        if ($codigoRegistro->superoIntentos()) {
            $codigoRegistro->delete();

            throw ValidationException::withMessages([
                'codigo' => 'Superaste el límite de intentos permitidos. El código fue invalidado, por favor solicitá uno nuevo.',
            ]);
        }

        $codigoRegistro->increment('intentos');

        if (! Hash::check($request->codigo, $codigoRegistro->codigo)) {
            $intentosRestantes = max(0, 5 - $codigoRegistro->intentos);

            if ($intentosRestantes === 0) {
                $codigoRegistro->delete();

                throw ValidationException::withMessages([
                    'codigo' => 'Superaste el límite de intentos permitidos. El código fue invalidado, por favor solicitá uno nuevo.',
                ]);
            }

            throw ValidationException::withMessages([
                'codigo' => "Código incorrecto. Te quedan {$intentosRestantes} intentos.",
            ]);
        }

        $codigoRegistro->delete();
        $request->session()->forget('dos_pasos_pendiente');

        return redirect()->intended(route('admin.resumen', absolute: false));
    }

    /**
     * Genera y reenvía un nuevo código de verificación por correo.
     */
    public function reenviar(Request $request): RedirectResponse
    {
        $user = $request->user();

        if (! $user || ! $user->esAdmin() || ! $request->session()->get('dos_pasos_pendiente', false)) {
            return redirect()->route('publicaciones.index');
        }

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
            Log::error('Error al reenviar código de verificación 2FA.', [
                'usuario_id' => $user->id,
                'error' => $e->getMessage(),
            ]);

            return back()->withErrors([
                'codigo' => 'No pudimos reenviar el código de verificación a tu correo. Intentá nuevamente en unos minutos.',
            ]);
        }

        return back()->with('status', 'codigo-enviado');
    }
}

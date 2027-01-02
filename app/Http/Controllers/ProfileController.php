<?php

namespace App\Http\Controllers;

use App\Http\Requests\EliminarCuentaRequest;
use App\Http\Requests\ProfileUpdateRequest;
use App\Http\Requests\UpdateNumeroSocioRequest;
use App\Services\CuentaService;
use Illuminate\Contracts\Auth\MustVerifyEmail;
use Illuminate\Http\RedirectResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Auth;
use Illuminate\Support\Facades\Redirect;
use Inertia\Inertia;
use Inertia\Response;

class ProfileController extends Controller
{
    /**
     * Display the user's profile form.
     */
    public function edit(Request $request): Response
    {
        $user = $request->user();

        return Inertia::render('Profile/Edit', [
            'mustVerifyEmail' => $user instanceof MustVerifyEmail,
            'status' => session('status'),
            'socio_validado' => (bool) $user->socio_validado,
            'socio_rechazo' => $user->socio_rechazado_at ? [
                'numero' => $user->socio_numero_rechazado,
                'motivo' => $user->socio_motivo_rechazo,
            ] : null,
        ]);
    }

    /**
     * Update the user's profile information.
     */
    public function update(ProfileUpdateRequest $request): RedirectResponse
    {
        $request->user()->actualizarPerfil($request->validated());

        return Redirect::route('profile.edit');
    }

    /**
     * Delete the user's account.
     */
    public function destroy(EliminarCuentaRequest $request, CuentaService $cuentaService): RedirectResponse
    {
        $user = $request->user();

        if ($cuentaService->esUltimoAdminActivo($user)) {
            return back()->withErrors([
                'password' => 'No podés eliminar tu cuenta porque sos el único administrador activo de la plataforma.',
            ]);
        }

        Auth::logout();

        $cuentaService->eliminarCuenta($user);

        $request->session()->invalidate();
        $request->session()->regenerateToken();

        return Redirect::to('/');
    }

    /**
     * Update the user's partner number and reset verification.
     */
    public function updateSocio(UpdateNumeroSocioRequest $request): RedirectResponse
    {
        $request->user()->solicitarValidacionSocio($request->validated('numero_socio'));

        return Redirect::route('profile.edit')->with('status', 'socio-actualizado');
    }
}

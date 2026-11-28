<?php

namespace App\Http\Middleware;

use Closure;
use Illuminate\Http\Request;
use Symfony\Component\HttpFoundation\Response;

class AsegurarDosPasos
{
    /**
     * Handle an incoming request.
     *
     * @param  Closure(Request): (Response)  $next
     */
    public function handle(Request $request, Closure $next): Response
    {
        if ($request->user() && $request->user()->esAdmin() && $request->session()->get('dos_pasos_pendiente', false)) {
            if ($request->is('api/*') || $request->expectsJson()) {
                return response()->json([
                    'message' => 'Se requiere verificación en dos pasos.',
                    'code' => 'dos_pasos_requerido',
                ], 403);
            }

            return redirect()->route('dos-pasos.index');
        }

        return $next($request);
    }
}

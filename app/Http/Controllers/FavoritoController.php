<?php

namespace App\Http\Controllers;

use App\Models\Favorito;
use App\Models\Publicacion;
use Illuminate\Http\RedirectResponse;
use Illuminate\Http\Request;
use Inertia\Inertia;
use Inertia\Response as InertiaResponse;

class FavoritoController extends Controller
{
    /**
     * Listar las publicaciones favoritas del usuario autenticado.
     */
    public function index(Request $request): InertiaResponse
    {
        $favoritos = Favorito::query()
            ->where('usuario_id', $request->user()->id)
            ->whereHas('publicacion') // sin las eliminadas
            ->with([
                'publicacion' => fn ($query) => $query
                    ->withAvg('resenas as puntuacion_promedio', 'puntuacion')
                    ->with([
                        'categoria:id,nombre',
                        'usuario:id,name,socio_validado',
                        'fotos' => fn ($fotosQuery) => $fotosQuery->orderBy('orden')->limit(1),
                    ]),
            ])
            ->latest()
            ->latest('id')
            ->get();

        $favoritos->each(function (Favorito $favorito): void {
            if ($favorito->publicacion && $favorito->publicacion->puntuacion_promedio !== null) {
                $favorito->publicacion->puntuacion_promedio = (float) $favorito->publicacion->puntuacion_promedio;
            }
        });

        return Inertia::render('Favoritos/Index', [
            'favoritos' => $favoritos,
        ]);
    }

    /**
     * Agregar una publicación a favoritos.
     * Es idempotente mediante firstOrCreate.
     */
    public function store(Request $request, Publicacion $publicacion): RedirectResponse
    {
        Favorito::firstOrCreate([
            'usuario_id' => $request->user()->id,
            'publicacion_id' => $publicacion->id,
        ]);

        return back()->with('success', 'Publicación agregada a tus favoritos.');
    }

    /**
     * Quitar una publicación de favoritos.
     * Solo el dueño del favorito puede eliminarlo.
     */
    public function destroy(Request $request, Publicacion $publicacion): RedirectResponse
    {
        Favorito::query()
            ->where('usuario_id', $request->user()->id)
            ->where('publicacion_id', $publicacion->id)
            ->delete();

        return back()->with('success', 'Publicación eliminada de tus favoritos.');
    }
}

<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Http\Resources\PublicacionResource;
use App\Models\Favorito;
use App\Models\Publicacion;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Http\Resources\Json\AnonymousResourceCollection;

class FavoritoController extends Controller
{
    /**
     * Listar las publicaciones favoritas del usuario autenticado (paginadas con datos de tarjeta).
     */
    public function index(Request $request): AnonymousResourceCollection
    {
        $usuario = $request->user();

        $publicaciones = Publicacion::query()
            ->whereHas('favoritos', function ($q) use ($usuario) {
                $q->where('usuario_id', $usuario->id);
            })
            ->with([
                'categoria:id,nombre',
                'usuario:id,name,telefono,localidad,socio_validado',
                'fotos' => fn ($q) => $q->orderBy('orden')->limit(1),
            ])
            ->withAvg('resenas as puntuacion_promedio', 'puntuacion')
            ->latest('id')
            ->paginate(12);

        // Al ser el listado de favoritos del usuario, todas tienen es_favorito = true
        $publicaciones->getCollection()->each(function (Publicacion $publicacion) {
            $publicacion->es_favorito = true;
        });

        return PublicacionResource::collection($publicaciones);
    }

    /**
     * Agregar una publicación a favoritos (idempotente mediante firstOrCreate).
     */
    public function store(Request $request, Publicacion $publicacion): JsonResponse
    {
        Favorito::firstOrCreate([
            'usuario_id' => $request->user()->id,
            'publicacion_id' => $publicacion->id,
        ]);

        return response()->json([
            'message' => 'Publicación agregada a favoritos.',
            'es_favorito' => true,
        ], 200);
    }

    /**
     * Quitar una publicación de favoritos (idempotente).
     */
    public function destroy(Request $request, Publicacion $publicacion): JsonResponse
    {
        Favorito::query()
            ->where('usuario_id', $request->user()->id)
            ->where('publicacion_id', $publicacion->id)
            ->delete();

        return response()->json([
            'message' => 'Publicación eliminada de favoritos.',
            'es_favorito' => false,
        ], 200);
    }
}

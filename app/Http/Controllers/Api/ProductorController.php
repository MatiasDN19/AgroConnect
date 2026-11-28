<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Http\Resources\PublicacionResource;
use App\Models\User;
use App\Services\PublicacionService;
use Illuminate\Http\Resources\Json\AnonymousResourceCollection;

class ProductorController extends Controller
{
    public function __construct(private PublicacionService $publicacionService) {}

    /**
     * Perfil público de un productor con su resumen de reseñas y publicaciones activas.
     */
    public function show(User $usuario): AnonymousResourceCollection
    {
        $datos = $this->publicacionService->perfilPublicoProductor($usuario);

        return PublicacionResource::collection($datos['publicaciones'])->additional([
            'productor' => $datos['productor'],
            'puntuacion_promedio' => $datos['puntuacion_promedio'],
            'promedio_resenas' => $datos['promedio_resenas'],
            'cantidad_resenas' => $datos['cantidad_resenas'],
        ]);
    }
}

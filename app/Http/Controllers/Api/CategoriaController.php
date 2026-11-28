<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Http\Resources\CategoriaResource;
use App\Services\PublicacionService;
use Illuminate\Http\Resources\Json\AnonymousResourceCollection;

class CategoriaController extends Controller
{
    public function __construct(private PublicacionService $publicacionService) {}

    /**
     * Listar todas las categorías disponibles con su cantidad de publicaciones activas.
     */
    public function index(): AnonymousResourceCollection
    {
        return CategoriaResource::collection($this->publicacionService->categoriasConConteo());
    }
}

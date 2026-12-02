<?php

namespace App\Http\Controllers;

use App\Models\User;
use App\Services\PublicacionService;
use Inertia\Inertia;
use Inertia\Response as InertiaResponse;

class ProductorController extends Controller
{
    public function __construct(private PublicacionService $publicacionService) {}

    /**
     * Muestra el perfil público de un productor.
     */
    public function show(User $usuario): InertiaResponse
    {
        return Inertia::render('Productores/Show', $this->publicacionService->perfilPublicoProductor($usuario));
    }
}

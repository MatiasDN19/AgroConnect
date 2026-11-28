<?php

namespace App\Http\Controllers\Admin;

use App\Http\Controllers\Controller;
use App\Models\Auditoria;
use Illuminate\Http\Request;
use Inertia\Inertia;
use Inertia\Response;

class ActividadController extends Controller
{
    /**
     * Listado paginado de actividad de administradores con filtro opcional por acción.
     */
    public function index(Request $request): Response
    {
        $actividades = Auditoria::query()
            ->with('admin:id,name,email')
            ->when($request->filled('accion'), function ($query) use ($request) {
                $query->where('accion', $request->input('accion'));
            })
            ->latest('created_at')
            ->paginate(20)
            ->withQueryString();

        return Inertia::render('Admin/Actividad/Index', [
            'actividades' => $actividades,
            'filtros' => $request->only(['accion']),
        ]);
    }
}

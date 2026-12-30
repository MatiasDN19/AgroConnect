<?php

namespace App\Http\Controllers\Admin;

use App\Http\Controllers\Controller;
use App\Models\Auditoria;
use App\Models\Denuncia;
use App\Models\Publicacion;
use App\Models\User;
use Illuminate\Database\Eloquent\Relations\MorphTo;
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
            ->with([
                'admin:id,name',
                'auditable' => fn (MorphTo $auditable) => $auditable
                    ->morphWith([
                        Denuncia::class => ['publicacion:id,titulo'],
                    ])
                    // Las eliminadas también: el admin las puede abrir para revisarlas.
                    ->constrain([
                        Publicacion::class => fn ($query) => $query->withTrashed(),
                    ]),
            ])
            ->when($request->filled('accion'), function ($query) use ($request) {
                $accion = (string) $request->input('accion');
                $query->whereIn('accion', Auditoria::GRUPOS[$accion] ?? [$accion]);
            })
            ->latest('created_at')
            ->paginate(20)
            ->withQueryString()
            // Solo lo que muestra la línea de tiempo (KAN-315): del usuario afectado
            // viaja el nombre, no el resto de sus datos.
            ->through(fn (Auditoria $auditoria) => [
                ...$auditoria->only(['id', 'accion', 'detalle', 'created_at']),
                'admin' => $auditoria->admin?->only(['id', 'name']),
                'afectado' => match (true) {
                    $auditoria->auditable instanceof User => $auditoria->auditable->name,
                    $auditoria->auditable instanceof Denuncia => $auditoria->auditable->publicacion?->titulo,
                    default => $auditoria->detalle['titulo'] ?? null,
                },
                // Para enlazar la publicación. null si ya no existe (por ejemplo, si el
                // productor eliminó su cuenta).
                'publicacion_id' => match (true) {
                    $auditoria->auditable instanceof Publicacion => $auditoria->auditable->id,
                    $auditoria->auditable instanceof Denuncia => $auditoria->auditable->publicacion?->id,
                    default => null,
                },
            ]);

        return Inertia::render('Admin/Actividad/Index', [
            'actividades' => $actividades,
            'filtros' => $request->only(['accion']),
        ]);
    }
}

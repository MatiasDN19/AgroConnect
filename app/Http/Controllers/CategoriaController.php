<?php

namespace App\Http\Controllers;

use App\Http\Requests\StoreCategoriaRequest;
use App\Http\Requests\UpdateCategoriaRequest;
use App\Models\Auditoria;
use App\Models\Categoria;
use Illuminate\Database\Eloquent\Collection;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\RedirectResponse;
use Illuminate\Http\Request;
use Inertia\Inertia;
use Inertia\Response;

class CategoriaController extends Controller
{
    /**
     * Display a listing of available categories for navigation and filtering.
     *
     * @return JsonResponse|Collection<int, Categoria>
     */
    public function listado(): JsonResponse|Collection
    {
        $categorias = Categoria::orderBy('nombre')->get();

        if (request()->wantsJson()) {
            return response()->json($categorias);
        }

        return $categorias;
    }

    /**
     * Display a listing of the resource.
     */
    public function index(): Response
    {
        return Inertia::render('Admin/Categorias/Index', [
            'categorias' => Categoria::withCount('publicaciones')->orderBy('nombre')->get(),
        ]);
    }

    /**
     * Show the form for creating a new resource.
     */
    public function create(): RedirectResponse
    {
        return redirect()->route('categorias.index');
    }

    /**
     * Store a newly created resource in storage.
     */
    public function store(StoreCategoriaRequest $request): RedirectResponse
    {
        $categoria = Categoria::create($request->validated());

        Auditoria::registrar($request->user(), 'crear_categoria', $categoria, ['titulo' => $categoria->nombre]);

        return redirect()->route('categorias.index')
            ->with('success', 'Categoría creada exitosamente.');
    }

    /**
     * Display the specified resource.
     */
    public function show(Categoria $categoria): RedirectResponse
    {
        return redirect()->route('categorias.index');
    }

    /**
     * Show the form for editing the specified resource.
     */
    public function edit(Categoria $categoria): RedirectResponse
    {
        return redirect()->route('categorias.index');
    }

    /**
     * Update the specified resource in storage.
     */
    public function update(UpdateCategoriaRequest $request, Categoria $categoria): RedirectResponse
    {
        $nombreAnterior = $categoria->nombre;
        $categoria->update($request->validated());

        Auditoria::registrarCambios($request->user(), 'editar_categoria', $categoria, $nombreAnterior);

        return redirect()->route('categorias.index')
            ->with('success', 'Categoría actualizada exitosamente.');
    }

    /**
     * Remove the specified resource from storage.
     */
    public function destroy(Request $request, Categoria $categoria): RedirectResponse
    {
        if ($categoria->publicaciones()->exists()) {
            return redirect()->route('categorias.index')
                ->with('error', 'No se puede eliminar la categoría porque tiene publicaciones asociadas.');
        }

        // Las eliminadas no se ven en el listado, pero siguen usando la categoría.
        if ($categoria->publicaciones()->onlyTrashed()->exists()) {
            return redirect()->route('categorias.index')
                ->with('error', 'No se puede eliminar la categoría porque la usan publicaciones eliminadas, que se conservan para poder revisarlas.');
        }

        $categoria->delete();

        Auditoria::registrar($request->user(), 'eliminar_categoria', $categoria, [
            'titulo' => $categoria->nombre,
            'datos' => $categoria->only(['descripcion']),
        ]);

        return redirect()->route('categorias.index')
            ->with('success', 'Categoría eliminada exitosamente.');
    }
}

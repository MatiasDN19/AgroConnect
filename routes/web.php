<?php

use App\Http\Controllers\Admin\ActividadController;
use App\Http\Controllers\Admin\ConfiguracionController;
use App\Http\Controllers\Admin\ExportacionController;
use App\Http\Controllers\Admin\MetricasController;
use App\Http\Controllers\Admin\PublicacionModeracionController;
use App\Http\Controllers\Admin\ReferenciaMensualController;
use App\Http\Controllers\Admin\UsuarioController;
use App\Http\Controllers\AlertaController;
use App\Http\Controllers\CategoriaController;
use App\Http\Controllers\DenunciaController;
use App\Http\Controllers\FavoritoController;
use App\Http\Controllers\LandingController;
use App\Http\Controllers\ProductorController;
use App\Http\Controllers\ProfileController;
use App\Http\Controllers\PublicacionController;
use App\Http\Controllers\ResenaController;
use App\Http\Controllers\SocioController;
use App\Http\Controllers\SolicitudCompraController;
use App\Models\Publicacion;
use Illuminate\Support\Facades\Route;
use Illuminate\Support\Str;
use Inertia\Inertia;

Route::get('/', [LandingController::class, 'index'])->name('landing');

// Cómo eliminar la cuenta (KAN-367): pública y sin login, porque Google Play
// pide un link que funcione aunque la persona ya no pueda entrar.
Route::inertia('/eliminar-cuenta', 'EliminarCuenta')->name('cuenta.eliminar');

// Términos y condiciones y política de privacidad (KAN-244). El texto vive en
// docs/terminos-y-condiciones.md (KAN-243): se convierte a HTML acá, así hay
// una sola versión del texto legal. Públicas, sin login.
Route::get('/terminos', function () {
    $markdown = file_get_contents(base_path('docs/terminos-y-condiciones.md'));

    return Inertia::render('Terminos', [
        // El archivo es nuestro (no lo escribe ningún usuario): se permite el
        // HTML que trae, como el ancla de la sección de privacidad.
        'contenido' => Str::markdown($markdown, ['html_input' => 'allow']),
    ]);
})->name('terminos');
// El link que pide Google Play: la misma página, en la sección de privacidad.
Route::redirect('/privacidad', '/terminos#privacidad')->name('privacidad');

// Detalle de una publicación: también se ve sin cuenta, con menos datos (KAN-321).
// whereNumber: si no, "crear" o "mapa" entrarían acá.
Route::get('/publicaciones/{publicacion}', [PublicacionController::class, 'show'])
    ->whereNumber('publicacion')
    ->withTrashed() // solo la ve un admin: lo controla el controller
    ->can('view', 'publicacion')
    ->name('publicaciones.show');

Route::middleware('auth')->group(function () {
    Route::get('/categorias/disponibles', [CategoriaController::class, 'listado'])->name('categorias.disponibles');
    Route::get('/categorias/{categoria}/precio-sugerido', [PublicacionController::class, 'precioSugerido'])->name('categorias.precio-sugerido');

    Route::get('/publicaciones', [PublicacionController::class, 'index'])->name('publicaciones.index');
    Route::get('/publicaciones/sugeridas', [PublicacionController::class, 'sugeridas'])->name('publicaciones.sugeridas');
    Route::get('/publicaciones/mapa', [PublicacionController::class, 'mapa'])->name('publicaciones.mapa');

    Route::get('/mis-publicaciones', [PublicacionController::class, 'misPublicaciones'])
        ->can('create', Publicacion::class)
        ->name('publicaciones.mias');
    // Tiene que ir antes de /publicaciones/{publicacion}, si no "crear" se toma como id.
    Route::middleware('verified')->group(function () {
        Route::get('/publicaciones/crear', [PublicacionController::class, 'create'])
            ->can('create', Publicacion::class)
            ->name('publicaciones.create');
        Route::post('/publicaciones', [PublicacionController::class, 'store'])->name('publicaciones.store');
        Route::get('/publicaciones/{publicacion}/editar', [PublicacionController::class, 'edit'])
            ->can('update', 'publicacion')
            ->name('publicaciones.edit');
        Route::match(['put', 'patch'], '/publicaciones/{publicacion}', [PublicacionController::class, 'update'])->name('publicaciones.update');
        Route::patch('/publicaciones/{publicacion}/estado', [PublicacionController::class, 'cambiarEstado'])->name('publicaciones.estado');
        Route::post('/publicaciones/{publicacion}/resenas', [ResenaController::class, 'store'])
            ->middleware('throttle:envios')
            ->name('publicaciones.resenas.store');
        Route::post('/publicaciones/{publicacion}/denuncias', [DenunciaController::class, 'store'])
            ->middleware('throttle:envios')
            ->name('publicaciones.denuncias.store');
        Route::post('/publicaciones/{publicacion}/solicitudes-compra', [SolicitudCompraController::class, 'store'])
            ->middleware('throttle:envios')
            ->name('solicitudes-compra.store');
    });

    Route::get('/favoritos', [FavoritoController::class, 'index'])->name('favoritos.index');
    Route::post('/publicaciones/{publicacion}/favorito', [FavoritoController::class, 'store'])->name('favoritos.store');
    Route::delete('/publicaciones/{publicacion}/favorito', [FavoritoController::class, 'destroy'])->name('favoritos.destroy');

    Route::get('/productores/{usuario}', [ProductorController::class, 'show'])->name('productores.show');

    Route::get('/solicitudes-compra', [SolicitudCompraController::class, 'index'])->name('solicitudes-compra.index');
    Route::get('/mis-solicitudes', [SolicitudCompraController::class, 'enviadas'])->name('solicitudes-compra.enviadas');
    Route::patch('/mis-solicitudes/{solicitud}/cancelar', [SolicitudCompraController::class, 'cancelar'])->name('solicitudes-compra.cancelar');
    Route::patch('/solicitudes-compra/{solicitud}', [SolicitudCompraController::class, 'resolve'])->name('solicitudes-compra.resolve');

    Route::get('/alertas', [AlertaController::class, 'index'])->name('alertas.index');
    Route::patch('/alertas/leidas', [AlertaController::class, 'marcarTodasLeidas'])->name('alertas.marcar-todas');
    Route::patch('/alertas/{alerta}/leida', [AlertaController::class, 'marcarLeida'])->name('alertas.marcar-leida');

    Route::get('/profile', [ProfileController::class, 'edit'])->name('profile.edit');
    Route::patch('/profile', [ProfileController::class, 'update'])->name('profile.update');
    Route::patch('/perfil/socio', [ProfileController::class, 'updateSocio'])->name('profile.socio.update');
    Route::delete('/profile', [ProfileController::class, 'destroy'])->name('profile.destroy');
});

Route::middleware(['auth', 'admin'])->group(function () {
    Route::get('/admin/resumen', [MetricasController::class, 'index'])->name('admin.resumen');
    Route::get('/admin/metricas', [MetricasController::class, 'index'])->name('admin.metricas.index');
    Route::get('/admin/actividad', [ActividadController::class, 'index'])->name('admin.actividad.index');
    Route::resource('categorias', CategoriaController::class);
    Route::get('/admin/denuncias', [DenunciaController::class, 'index'])->name('admin.denuncias.index');
    Route::patch('/admin/denuncias/{denuncia}', [DenunciaController::class, 'update'])->name('admin.denuncias.update');
    Route::get('/admin/usuarios', [UsuarioController::class, 'index'])->name('admin.usuarios.index');
    Route::patch('/admin/usuarios/{usuario}/inhabilitar', [UsuarioController::class, 'toggleInhabilitado'])->name('admin.usuarios.inhabilitar');
    Route::patch('/admin/usuarios/{usuario}/rol', [UsuarioController::class, 'cambiarRol'])->name('admin.usuarios.rol');
    Route::get('/admin/socios', [SocioController::class, 'index'])->name('admin.socios.index');
    Route::match(['post', 'patch'], '/admin/socios/{usuario}/aceptar', [SocioController::class, 'aceptar'])->name('admin.socios.aceptar');
    Route::match(['post', 'patch'], '/admin/socios/{usuario}/rechazar', [SocioController::class, 'rechazar'])->name('admin.socios.rechazar');
    Route::get('/admin/configuracion', [ConfiguracionController::class, 'edit'])->name('admin.configuracion.edit');
    Route::put('/admin/configuracion', [ConfiguracionController::class, 'update'])->name('admin.configuracion.update');
    Route::get('/admin/publicaciones', [PublicacionModeracionController::class, 'index'])->name('admin.publicaciones.index');
    Route::patch('/admin/publicaciones/{publicacion}/bloquear', [PublicacionModeracionController::class, 'bloquear'])->name('admin.publicaciones.bloquear');
    Route::patch('/admin/publicaciones/{publicacion}/desbloquear', [PublicacionModeracionController::class, 'desbloquear'])->name('admin.publicaciones.desbloquear');
    Route::delete('/admin/publicaciones/{publicacion}', [PublicacionModeracionController::class, 'destroy'])->name('admin.publicaciones.destroy');
    Route::patch('/admin/publicaciones/{publicacion}/restaurar', [PublicacionModeracionController::class, 'restaurar'])
        ->withTrashed()
        ->name('admin.publicaciones.restaurar');

    Route::get('/admin/referencias', [ReferenciaMensualController::class, 'index'])->name('admin.referencias.index');
    Route::post('/admin/referencias', [ReferenciaMensualController::class, 'store'])->name('admin.referencias.store');
    Route::put('/admin/referencias/{referencia}', [ReferenciaMensualController::class, 'update'])->name('admin.referencias.update');
    Route::delete('/admin/referencias/{referencia}', [ReferenciaMensualController::class, 'destroy'])->name('admin.referencias.destroy');
    Route::post('/admin/referencias/copiar-mes-anterior', [ReferenciaMensualController::class, 'copiarMesAnterior'])->name('admin.referencias.copiar-mes-anterior');

    Route::get('/admin/exportar/socios', [ExportacionController::class, 'socios'])->name('admin.exportar.socios');
    Route::get('/admin/exportar/usuarios', [ExportacionController::class, 'usuarios'])->name('admin.exportar.usuarios');
    Route::get('/admin/exportar/solicitudes', [ExportacionController::class, 'solicitudes'])->name('admin.exportar.solicitudes');
    Route::get('/admin/exportar/{tipo}', [ExportacionController::class, 'exportar'])->name('admin.exportar');
});

require __DIR__.'/auth.php';

<?php

use App\Http\Controllers\Api\AlertaController;
use App\Http\Controllers\Api\AuthController;
use App\Http\Controllers\Api\CategoriaController;
use App\Http\Controllers\Api\CuentaController;
use App\Http\Controllers\Api\DenunciaController;
use App\Http\Controllers\Api\FavoritoController;
use App\Http\Controllers\Api\PerfilController;
use App\Http\Controllers\Api\PlanNutrirController;
use App\Http\Controllers\Api\ProductorController;
use App\Http\Controllers\Api\PublicacionController;
use App\Http\Controllers\Api\PushTokenController;
use App\Http\Controllers\Api\ResenaController;
use App\Http\Controllers\Api\SocialController;
use App\Http\Controllers\Api\SolicitudCompraController;
use App\Http\Controllers\Auth\EmailVerificationNotificationController;
use App\Http\Resources\UsuarioResource;
use App\Models\Publicacion;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Route;

Route::post('/login', [AuthController::class, 'login'])->middleware('throttle:api-login');
Route::post('/register', [AuthController::class, 'register'])->middleware('throttle:api-register');
Route::post('/auth/{proveedor}', [SocialController::class, 'login'])
    ->whereIn('proveedor', ['google', 'facebook'])
    ->middleware('throttle:api-social');
Route::post('/contrasena/olvide', [CuentaController::class, 'olvideContrasena'])->middleware('throttle:api-recuperar-contrasena');
Route::get('/categorias', [CategoriaController::class, 'index']);
Route::get('/plan-nutrir/demanda', [PlanNutrirController::class, 'demanda']);

Route::middleware('auth:sanctum')->group(function () {
    Route::post('/logout', [AuthController::class, 'logout']);
    Route::post('/auth/rol', [SocialController::class, 'elegirRol']);
    Route::post('/email/verification-notification', [EmailVerificationNotificationController::class, 'store'])->middleware('throttle:6,1');
    Route::post('/email/reenviar-verificacion', [CuentaController::class, 'reenviarVerificacion'])->middleware('throttle:1,1');
    Route::put('/contrasena', [CuentaController::class, 'cambiarContrasena']);

    Route::get('/user', function (Request $request) {
        return response()->json((new UsuarioResource($request->user()))->resolve($request));
    });
    Route::delete('/user', [CuentaController::class, 'eliminarCuenta'])->middleware('throttle:5,1');

    Route::get('/perfil', [PerfilController::class, 'show']);
    Route::patch('/perfil', [PerfilController::class, 'update']);
    Route::patch('/perfil/socio', [PerfilController::class, 'solicitarSocio']);

    Route::get('/publicaciones', [PublicacionController::class, 'index']);
    Route::get('/publicaciones/sugeridas', [PublicacionController::class, 'sugeridas']);
    Route::get('/publicaciones/mapa', [PublicacionController::class, 'mapa']);
    Route::get('/publicaciones/{publicacion}', [PublicacionController::class, 'show']);

    Route::get('/mis-publicaciones', [PublicacionController::class, 'misPublicaciones'])
        ->can('create', Publicacion::class);
    Route::get('/categorias/{categoria}/precio-sugerido', [PublicacionController::class, 'precioSugerido']);
    Route::get('/productores/{usuario}', [ProductorController::class, 'show']);

    Route::get('/favoritos', [FavoritoController::class, 'index']);
    Route::post('/publicaciones/{publicacion}/favorito', [FavoritoController::class, 'store']);
    Route::delete('/publicaciones/{publicacion}/favorito', [FavoritoController::class, 'destroy']);

    Route::middleware('verified')->group(function () {
        Route::post('/publicaciones', [PublicacionController::class, 'store']);
        Route::put('/publicaciones/{publicacion}', [PublicacionController::class, 'update']);
        Route::patch('/publicaciones/{publicacion}/estado', [PublicacionController::class, 'cambiarEstado']);

        Route::post('/publicaciones/{publicacion}/resenas', [ResenaController::class, 'store'])->middleware('throttle:envios');

        Route::post('/denuncias', [DenunciaController::class, 'store'])->middleware('throttle:envios');
        Route::post('/publicaciones/{publicacion}/denuncias', [DenunciaController::class, 'store'])->middleware('throttle:envios');

        Route::post('/publicaciones/{publicacion}/solicitudes-compra', [SolicitudCompraController::class, 'store'])->middleware('throttle:envios');
    });

    Route::get('/solicitudes-compra/recibidas', [SolicitudCompraController::class, 'recibidas']);
    Route::get('/solicitudes-compra/enviadas', [SolicitudCompraController::class, 'enviadas']);
    Route::get('/solicitudes-compra/pendientes/cantidad', [SolicitudCompraController::class, 'cantidadPendientes']);
    Route::patch('/solicitudes-compra/{solicitud}', [SolicitudCompraController::class, 'resolve']);
    Route::patch('/solicitudes-compra/{solicitud}/cancelar', [SolicitudCompraController::class, 'cancelar']);

    Route::get('/publicaciones/{publicacion}/resenas', [ResenaController::class, 'index']);

    Route::get('/alertas', [AlertaController::class, 'index']);
    Route::patch('/alertas/leidas', [AlertaController::class, 'marcarTodasLeidas']);
    Route::patch('/alertas/{alerta}/leida', [AlertaController::class, 'marcarLeida']);

    Route::post('/push-token', [PushTokenController::class, 'store']);
});

<?php

use App\Models\Alerta;
use App\Models\Categoria;
use App\Models\CuentaSocial;
use App\Models\Denuncia;
use App\Models\Favorito;
use App\Models\Publicacion;
use App\Models\Resena;
use App\Models\SolicitudCompra;
use App\Models\User;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Hash;
use Illuminate\Support\Facades\Storage;

test('un usuario no autenticado recibe 401 al intentar eliminar su cuenta por api', function () {
    $this->deleteJson('/api/user', ['password' => 'password'])
        ->assertUnauthorized()
        ->assertJson([
            'code' => 'no_autenticado',
        ]);
});

test('eliminar cuenta por api exige la contrasena actual valida y no borra nada si falla', function () {
    $user = User::factory()->create([
        'password' => Hash::make('ClaveSegura1'),
    ]);
    $token = $user->createToken('mobile')->plainTextToken;

    $this->withToken($token)
        ->deleteJson('/api/user', [])
        ->assertStatus(422)
        ->assertJsonValidationErrors(['password']);

    $this->withToken($token)
        ->deleteJson('/api/user', ['password' => 'Incorrecta99'])
        ->assertStatus(422)
        ->assertJsonValidationErrors(['password']);

    expect($user->fresh())->not->toBeNull();
    expect($user->tokens()->count())->toBe(1);
});

test('productor elimina su cuenta por api borrando publicaciones, fotos del disco, favoritos, cuentas sociales y todos los tokens', function () {
    Storage::fake('public');

    $categoria = Categoria::factory()->create();
    $productor = User::factory()->create([
        'rol' => User::ROL_PRODUCTOR,
        'password' => Hash::make('ClaveProd1'),
    ]);
    $otroProductor = User::factory()->create(['rol' => User::ROL_PRODUCTOR]);
    $comprador = User::factory()->create(['rol' => User::ROL_COMPRADOR]);

    $tokenActual = $productor->createToken('telefono')->plainTextToken;
    $otroToken = $productor->createToken('tablet')->plainTextToken;

    // Publicación propia con fotos reales en el disco fake
    $pubPropia = Publicacion::factory()->create([
        'usuario_id' => $productor->id,
        'categoria_id' => $categoria->id,
        'estado' => Publicacion::ESTADO_ACTIVA,
    ]);
    $rutaFotoPropia = "publicaciones/{$pubPropia->id}/banana.jpg";
    Storage::disk('public')->put($rutaFotoPropia, 'img-bytes');
    $pubPropia->fotos()->create(['ruta' => $rutaFotoPropia, 'orden' => 0]);

    // Publicación ajena con foto que NO debe tocarse
    $pubAjena = Publicacion::factory()->create([
        'usuario_id' => $otroProductor->id,
        'categoria_id' => $categoria->id,
        'estado' => Publicacion::ESTADO_ACTIVA,
    ]);
    $rutaFotoAjena = "publicaciones/{$pubAjena->id}/tomate.jpg";
    Storage::disk('public')->put($rutaFotoAjena, 'img-ajena');
    $pubAjena->fotos()->create(['ruta' => $rutaFotoAjena, 'orden' => 0]);

    // Datos asociados al productor y a su publicación
    Favorito::create(['usuario_id' => $productor->id, 'publicacion_id' => $pubAjena->id]);
    Favorito::create(['usuario_id' => $comprador->id, 'publicacion_id' => $pubPropia->id]);
    CuentaSocial::create([
        'usuario_id' => $productor->id,
        'proveedor' => 'google',
        'proveedor_id' => 'google-delete-1',
    ]);
    Alerta::create([
        'usuario_id' => $productor->id,
        'publicacion_id' => $pubPropia->id,
        'tipo' => 'nueva_solicitud_compra',
        'mensaje' => 'Alerta propia',
        'leida' => false,
    ]);
    $alertaComprador = Alerta::create([
        'usuario_id' => $comprador->id,
        'publicacion_id' => $pubPropia->id,
        'tipo' => 'solicitud_compra_aceptada',
        'mensaje' => 'Alerta del comprador',
        'leida' => false,
    ]);
    $solicitudRecibida = SolicitudCompra::create([
        'usuario_id' => $comprador->id,
        'publicacion_id' => $pubPropia->id,
        'cantidad' => 2,
        'estado' => SolicitudCompra::ESTADO_PENDIENTE,
    ]);
    $resenaRecibida = Resena::factory()->create([
        'usuario_id' => $comprador->id,
        'publicacion_id' => $pubPropia->id,
    ]);
    DB::table('password_reset_tokens')->insert([
        'email' => $productor->email,
        'token' => 'reset-token-123',
        'created_at' => now(),
    ]);

    $this->withToken($tokenActual)
        ->deleteJson('/api/user', ['password' => 'ClaveProd1'])
        ->assertOk()
        ->assertJson([
            'message' => 'Tu cuenta y todos tus datos fueron eliminados correctamente.',
        ]);

    // Usuario, publicaciones, fotos en BD y en disco eliminados
    $this->assertDatabaseMissing('users', ['id' => $productor->id]);
    $this->assertDatabaseMissing('publicaciones', ['id' => $pubPropia->id]);
    $this->assertDatabaseMissing('publicacion_fotos', ['publicacion_id' => $pubPropia->id]);
    Storage::disk('public')->assertMissing($rutaFotoPropia);

    // Datos relacionados del usuario eliminados
    $this->assertDatabaseMissing('favoritos', ['usuario_id' => $productor->id]);
    $this->assertDatabaseMissing('favoritos', ['publicacion_id' => $pubPropia->id]);
    $this->assertDatabaseMissing('cuentas_sociales', ['usuario_id' => $productor->id]);
    $this->assertDatabaseMissing('alertas', ['usuario_id' => $productor->id]);
    $this->assertDatabaseMissing('solicitudes_compra', ['id' => $solicitudRecibida->id]);
    $this->assertDatabaseMissing('resenas', ['id' => $resenaRecibida->id]);
    $this->assertDatabaseMissing('password_reset_tokens', ['email' => $productor->email]);
    $this->assertDatabaseMissing('personal_access_tokens', ['tokenable_id' => $productor->id]);

    // Datos de terceros preservados (y alerta de tercero con publicacion_id en null)
    $this->assertDatabaseHas('users', ['id' => $otroProductor->id]);
    $this->assertDatabaseHas('publicaciones', ['id' => $pubAjena->id]);
    Storage::disk('public')->assertExists($rutaFotoAjena);
    expect($alertaComprador->fresh()->publicacion_id)->toBeNull();

    // Ninguno de los tokens Sanctum vuelve a autenticar
    auth()->forgetGuards();
    $this->withToken($tokenActual)->getJson('/api/perfil')
        ->assertUnauthorized()
        ->assertJson(['code' => 'no_autenticado']);

    auth()->forgetGuards();
    $this->withToken($otroToken)->getJson('/api/perfil')
        ->assertUnauthorized()
        ->assertJson(['code' => 'no_autenticado']);
});

test('comprador elimina su cuenta por api y se borran sus resenas, solicitudes enviadas, denuncias y favoritos sin afectar al productor', function () {
    $productor = User::factory()->create(['rol' => User::ROL_PRODUCTOR]);
    $comprador = User::factory()->create([
        'rol' => User::ROL_COMPRADOR,
        'password' => Hash::make('ClaveComp1'),
    ]);
    $publicacion = Publicacion::factory()->create([
        'usuario_id' => $productor->id,
        'estado' => Publicacion::ESTADO_ACTIVA,
    ]);

    $resena = Resena::factory()->create([
        'usuario_id' => $comprador->id,
        'publicacion_id' => $publicacion->id,
        'puntuacion' => 5,
    ]);
    $solicitud = SolicitudCompra::create([
        'usuario_id' => $comprador->id,
        'publicacion_id' => $publicacion->id,
        'cantidad' => 1,
        'estado' => SolicitudCompra::ESTADO_PENDIENTE,
    ]);
    $denuncia = Denuncia::create([
        'usuario_id' => $comprador->id,
        'publicacion_id' => $publicacion->id,
        'motivo' => 'Motivo de prueba',
        'estado' => Denuncia::ESTADO_PENDIENTE,
    ]);
    Favorito::create([
        'usuario_id' => $comprador->id,
        'publicacion_id' => $publicacion->id,
    ]);

    $token = $comprador->createToken('mobile')->plainTextToken;

    $this->withToken($token)
        ->deleteJson('/api/user', ['password' => 'ClaveComp1'])
        ->assertOk();

    $this->assertDatabaseMissing('users', ['id' => $comprador->id]);
    $this->assertDatabaseMissing('resenas', ['id' => $resena->id]);
    $this->assertDatabaseMissing('solicitudes_compra', ['id' => $solicitud->id]);
    $this->assertDatabaseMissing('denuncias', ['id' => $denuncia->id]);
    $this->assertDatabaseMissing('favoritos', ['usuario_id' => $comprador->id]);

    // La publicación del productor sigue intacta
    $this->assertDatabaseHas('publicaciones', ['id' => $publicacion->id]);
});

test('el unico administrador activo no puede eliminar su propia cuenta pero si puede si hay otro admin habilitado', function () {
    $adminUnico = User::factory()->create([
        'rol' => User::ROL_ADMIN,
        'password' => Hash::make('AdminClave1'),
    ]);
    $tokenAdmin = $adminUnico->createToken('mobile')->plainTextToken;

    // Un admin inhabilitado no cuenta como respaldo activo
    User::factory()->create([
        'rol' => User::ROL_ADMIN,
        'inhabilitado' => true,
    ]);

    $this->withToken($tokenAdmin)
        ->deleteJson('/api/user', ['password' => 'AdminClave1'])
        ->assertStatus(403)
        ->assertJson([
            'code' => 'ultimo_administrador',
        ]);

    expect($adminUnico->fresh())->not->toBeNull();

    // Si existe otro administrador activo, sí se permite eliminar la cuenta
    User::factory()->create([
        'rol' => User::ROL_ADMIN,
        'inhabilitado' => false,
    ]);
    $pubBloqueada = Publicacion::factory()->create([
        'estado' => Publicacion::ESTADO_BLOQUEADA,
        'motivo_bloqueo' => 'Motivo test',
        'bloqueada_por' => $adminUnico->id,
        'bloqueada_at' => now(),
    ]);

    $this->withToken($tokenAdmin)
        ->deleteJson('/api/user', ['password' => 'AdminClave1'])
        ->assertOk();

    $this->assertDatabaseMissing('users', ['id' => $adminUnico->id]);
    expect($pubBloqueada->fresh()->bloqueada_por)->toBeNull();
});

test('aplica rate limiting en DELETE /api/user tras demasiados intentos fallidos', function () {
    $user = User::factory()->create([
        'password' => Hash::make('ClaveCorrecta1'),
    ]);
    $token = $user->createToken('mobile')->plainTextToken;

    for ($i = 0; $i < 5; $i++) {
        $this->withToken($token)
            ->deleteJson('/api/user', ['password' => 'MalaClave1'])
            ->assertStatus(422);
    }

    $this->withToken($token)
        ->deleteJson('/api/user', ['password' => 'MalaClave1'])
        ->assertStatus(429)
        ->assertJson([
            'code' => 'demasiados_intentos',
        ]);
});

test('eliminar cuenta desde la web tambien borra fotos del disco y revoca tokens sanctum', function () {
    Storage::fake('public');

    $productor = User::factory()->create([
        'rol' => User::ROL_PRODUCTOR,
        'password' => Hash::make('ClaveWeb1'),
    ]);
    $tokenMovil = $productor->createToken('mobile')->plainTextToken;

    $pub = Publicacion::factory()->create([
        'usuario_id' => $productor->id,
    ]);
    $ruta = "publicaciones/{$pub->id}/portada.jpg";
    Storage::disk('public')->put($ruta, 'foto-web');
    $pub->fotos()->create(['ruta' => $ruta, 'orden' => 0]);

    $this->actingAs($productor)
        ->delete('/profile', ['password' => 'ClaveWeb1'])
        ->assertRedirect('/');

    $this->assertDatabaseMissing('users', ['id' => $productor->id]);
    $this->assertDatabaseMissing('personal_access_tokens', ['tokenable_id' => $productor->id]);
    Storage::disk('public')->assertMissing($ruta);

    auth()->forgetGuards();
    $this->withToken($tokenMovil)->getJson('/api/perfil')->assertUnauthorized();
});

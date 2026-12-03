<?php

use App\Models\User;
use Illuminate\Support\Facades\Hash;

test('el comando agroconnect:crear-admin crea un administrador con email verificado y normalizado', function () {
    $this->artisan('agroconnect:crear-admin')
        ->expectsQuestion('Nombre completo', '  Admin Consorcio  ')
        ->expectsQuestion('Correo electrónico', '  Admin.Naineck@AgroConnect.test  ')
        ->expectsQuestion('Contraseña', 'ClaveAdmin2026')
        ->expectsQuestion('Confirmar contraseña', 'ClaveAdmin2026')
        ->expectsOutput("Administrador 'Admin Consorcio' (admin.naineck@agroconnect.test) creado correctamente.")
        ->assertSuccessful();

    $admin = User::where('email', 'admin.naineck@agroconnect.test')->first();

    expect($admin)->not->toBeNull();
    expect($admin->name)->toBe('Admin Consorcio');
    expect($admin->rol)->toBe(User::ROL_ADMIN);
    expect($admin->esAdmin())->toBeTrue();
    expect($admin->email_verified_at)->not->toBeNull();
    expect($admin->inhabilitado)->toBeFalse();
    expect($admin->rol_pendiente)->toBeFalse();
    expect(Hash::check('ClaveAdmin2026', $admin->password))->toBeTrue();
});

test('el comando rechaza crear un admin con email duplicado', function () {
    User::factory()->create([
        'email' => 'existente@agroconnect.test',
    ]);

    $this->artisan('agroconnect:crear-admin')
        ->expectsQuestion('Nombre completo', 'Otro Admin')
        ->expectsQuestion('Correo electrónico', 'existente@agroconnect.test')
        ->expectsQuestion('Contraseña', 'ClaveAdmin2026')
        ->expectsQuestion('Confirmar contraseña', 'ClaveAdmin2026')
        ->expectsOutput('Ya existe un usuario registrado con ese correo electrónico.')
        ->assertFailed();

    expect(User::where('email', 'existente@agroconnect.test')->count())->toBe(1);
    expect(User::where('rol', User::ROL_ADMIN)->count())->toBe(0);
});

test('el comando valida nombre obligatorio, formato de email, fortaleza y confirmacion de contrasena', function () {
    // Contraseña sin números (falla Password::defaults) y confirmación distinta
    $this->artisan('agroconnect:crear-admin')
        ->expectsQuestion('Nombre completo', '')
        ->expectsQuestion('Correo electrónico', 'no-es-email')
        ->expectsQuestion('Contraseña', 'sololetras')
        ->expectsQuestion('Confirmar contraseña', 'otra')
        ->expectsOutput('El nombre es obligatorio.')
        ->expectsOutput('Ingresá un correo electrónico válido.')
        ->expectsOutput('La confirmación de contraseña no coincide.')
        ->assertFailed();

    expect(User::count())->toBe(0);
});

<?php

use App\Models\Configuracion;
use App\Models\User;
use Inertia\Testing\AssertableInertia as Assert;

// Página pública "Eliminar tu cuenta" (KAN-367): Google Play pide un link que
// funcione sin iniciar sesión.

test('la página para eliminar la cuenta se ve sin iniciar sesión', function () {
    $this->get('/eliminar-cuenta')
        ->assertOk()
        ->assertInertia(fn (Assert $page) => $page->component('EliminarCuenta'));
});

test('la página para eliminar la cuenta también se ve con la sesión iniciada', function () {
    $this->actingAs(User::factory()->create())
        ->get(route('cuenta.eliminar'))
        ->assertOk()
        ->assertInertia(fn (Assert $page) => $page->component('EliminarCuenta'));
});

test('la página recibe el mail de contacto cargado en Configuración', function () {
    Configuracion::fijar('contacto_email', 'consorcio@example.com');

    $this->get(route('cuenta.eliminar'))
        ->assertInertia(fn (Assert $page) => $page
            ->where('contacto.email', 'consorcio@example.com'));
});

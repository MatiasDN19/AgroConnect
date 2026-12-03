<?php

use App\Models\User;
use Inertia\Testing\AssertableInertia as Assert;

// Términos y condiciones y política de privacidad (KAN-244): públicas, con el
// texto de docs/terminos-y-condiciones.md convertido a HTML.

test('la página de términos se ve sin iniciar sesión y trae el texto del documento', function () {
    $this->get('/terminos')
        ->assertOk()
        ->assertInertia(fn (Assert $page) => $page
            ->component('Terminos')
            ->where('contenido', fn (string $html) => str_contains($html, '<h1>Términos y Condiciones')
                && str_contains($html, 'Política de Privacidad')
                && str_contains($html, 'id="privacidad"')
                && str_contains($html, '/eliminar-cuenta')));
});

test('la página de términos también se ve con la sesión iniciada', function () {
    $this->actingAs(User::factory()->create())
        ->get(route('terminos'))
        ->assertOk()
        ->assertInertia(fn (Assert $page) => $page->component('Terminos'));
});

test('/privacidad lleva a la sección de privacidad de los términos', function () {
    $this->get('/privacidad')->assertRedirect('/terminos#privacidad');
});

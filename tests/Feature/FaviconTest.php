<?php

test('la página enlaza los íconos y los archivos existen', function () {
    $respuesta = $this->get('/')->assertOk();

    foreach (['favicon.ico', 'favicon.svg', 'apple-touch-icon.png'] as $archivo) {
        $respuesta->assertSee('href="/'.$archivo.'"', false);
        expect(filesize(public_path($archivo)))->toBeGreaterThan(0);
    }
});

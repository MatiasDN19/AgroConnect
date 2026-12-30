<?php

use App\Mail\CodigoVerificacionMail;
use App\Mail\NuevaAlertaMail;
use App\Models\Alerta;
use App\Models\Publicacion;
use App\Models\User;
use App\Notifications\RestablecerPasswordNotification;
use App\Notifications\VerificarEmailNotification;
use Illuminate\Support\Facades\Mail;

// Manda el mail de verdad (al transporte "array") y devuelve sus dos versiones.
function enviarYLeer(Closure $enviar): array
{
    config(['mail.default' => 'array']);
    Mail::purge('array');
    $enviar();

    $mensaje = Mail::mailer('array')->getSymfonyTransport()->messages()->last()->getOriginalMessage();

    return [
        'asunto' => $mensaje->getSubject(),
        'html' => $mensaje->getHtmlBody(),
        'texto' => $mensaje->getTextBody(),
    ];
}

function alertaPara(User $usuario, string $mensaje): Alerta
{
    return Alerta::create([
        'usuario_id' => $usuario->id,
        'publicacion_id' => Publicacion::factory()->create()->id,
        'tipo' => 'nueva_resena',
        'mensaje' => $mensaje,
        'leida' => false,
    ]);
}

dataset('mails', [
    'cambiar la contraseña' => [fn (User $u) => $u->notifyNow(new RestablecerPasswordNotification('token-de-prueba'))],
    'verificar la cuenta' => [fn (User $u) => $u->notifyNow(new VerificarEmailNotification)],
    'código del administrador' => [fn (User $u) => Mail::to($u)->send(new CodigoVerificacionMail('123456'))],
    'nueva notificación' => [fn (User $u) => Mail::to($u)->sendNow(new NuevaAlertaMail(alertaPara($u, 'Tu publicación recibió una nueva reseña.')))],
]);

test('todos los mails usan la plantilla de AgroConnect y están en español', function (Closure $enviar) {
    $usuario = User::factory()->create(['name' => 'Marcos Test']);

    $mail = enviarYLeer(fn () => $enviar($usuario));

    expect($mail['html'])
        ->toContain('Consorcio Productivo de Laguna Naineck')
        ->toContain('images/mails/logo.png');
    expect($mail['texto'])->toContain('Consorcio Productivo de Laguna Naineck');

    foreach ($mail as $parte) {
        // Las frases que Laravel pone por defecto cuando falta la traducción.
        expect($parte)->not->toMatch('/Hello|Regards|Whoops|Reset|Verify your|trouble clicking|All rights reserved/');
    }
})->with('mails');

test('el mail para cambiar la contraseña saluda por el nombre y lleva el enlace', function () {
    $usuario = User::factory()->create(['name' => 'Marcos Test']);

    $mail = enviarYLeer(fn () => $usuario->sendPasswordResetNotification('token-de-prueba'));

    $enlace = route('password.reset', ['token' => 'token-de-prueba', 'email' => $usuario->email]);
    expect($mail['asunto'])->toBe('Elegí una contraseña nueva - AgroConnect');
    expect($mail['html'])->toContain('¡Hola, Marcos Test!')->toContain('60 minutos')->toContain(e($enlace));
    expect($mail['texto'])->toContain('¡Hola, Marcos Test!')->toContain($enlace);
});

test('el código del administrador llega en las dos versiones', function () {
    $mail = enviarYLeer(fn () => Mail::to('admin@agroconnect.test')->send(new CodigoVerificacionMail('123456')));

    expect($mail['html'])->toContain('123456');
    expect($mail['texto'])->toContain('123456');
});

test('lo que escriben los usuarios no se convierte en enlaces ni en HTML', function () {
    $trampa = '[Entrá acá](https://malo.test) <a href="https://malo.test">x</a>';
    $usuario = User::factory()->create(['name' => $trampa]);

    $alerta = enviarYLeer(fn () => Mail::to($usuario)->sendNow(new NuevaAlertaMail(alertaPara($usuario, "Tu publicación '{$trampa}' recibió una nueva reseña."))));
    $password = enviarYLeer(fn () => $usuario->sendPasswordResetNotification('token-de-prueba'));

    expect($alerta['html'])->toContain('[Entrá acá](https://malo.test)')->not->toMatch('/<a[^>]*malo\.test/');
    expect($password['html'])->toContain('[Entrá acá](https://malo.test)')->not->toMatch('/<a[^>]*malo\.test/');
});

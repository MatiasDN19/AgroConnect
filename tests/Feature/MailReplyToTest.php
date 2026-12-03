<?php

use App\Mail\CodigoVerificacionMail;
use App\Models\User;
use Illuminate\Support\Facades\Mail;

test('los correos de verificacion y de la app incluyen Reply-To global cuando MAIL_REPLY_TO_ADDRESS esta configurada', function () {
    config([
        'mail.default' => 'array',
        'mail.reply_to' => [
            'address' => 'agroconnect06@gmail.com',
            'name' => 'AgroConnect',
        ],
    ]);
    Mail::purge('array');

    $user = User::factory()->unverified()->create();
    $user->sendEmailVerificationNotification();

    Mail::to($user->email)->send(new CodigoVerificacionMail('123456'));

    $mensajes = Mail::mailer('array')->getSymfonyTransport()->messages();
    expect($mensajes)->toHaveCount(2);

    foreach ($mensajes as $enviado) {
        $replyTo = $enviado->getOriginalMessage()->getReplyTo();
        expect($replyTo)->toHaveCount(1);
        expect($replyTo[0]->getAddress())->toBe('agroconnect06@gmail.com');
        expect($replyTo[0]->getName())->toBe('AgroConnect');
    }
});

test('no se agrega Reply-To ni falla el envio cuando MAIL_REPLY_TO_ADDRESS queda vacia o nula', function () {
    config([
        'mail.default' => 'array',
        'mail.reply_to' => [
            'address' => null,
            'name' => 'AgroConnect',
        ],
    ]);
    Mail::purge('array');

    $user = User::factory()->unverified()->create();
    $user->sendEmailVerificationNotification();

    $mensajes = Mail::mailer('array')->getSymfonyTransport()->messages();
    expect($mensajes)->toHaveCount(1);
    expect($mensajes[0]->getOriginalMessage()->getReplyTo())->toBeEmpty();
});

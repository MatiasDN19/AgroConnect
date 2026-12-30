<?php

namespace App\Notifications;

use Illuminate\Auth\Notifications\ResetPassword;
use Illuminate\Notifications\Messages\MailMessage;
use Illuminate\Support\HtmlString;

class RestablecerPasswordNotification extends ResetPassword
{
    /**
     * Build the mail representation of the notification.
     *
     * @param  mixed  $notifiable
     */
    public function toMail($notifiable): MailMessage
    {
        $minutos = config('auth.passwords.'.config('auth.defaults.passwords').'.expire');

        return (new MailMessage)
            ->subject('Elegí una contraseña nueva - AgroConnect')
            ->greeting('¡Hola, '.$notifiable->name.'!')
            ->line('Recibimos un pedido para cambiar la contraseña de tu cuenta. Tocá el botón para elegir una nueva:')
            ->action('Elegir contraseña nueva', $this->resetUrl($notifiable))
            ->line(new HtmlString("El enlace vence en <strong>{$minutos} minutos</strong>. Si no lo pediste vos, no hace falta que hagas nada: tu contraseña sigue siendo la misma."));
    }
}

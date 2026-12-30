{{-- Mails que se arman con MailMessage (verificar la cuenta, cambiar la contraseña).
El saludo lleva el nombre del usuario: va en HTML y no en Markdown para que un
nombre con [texto](link) no se convierta en un enlace. --}}
<x-mail::message>
<h1>{{ $greeting ?? '¡Hola!' }}</h1>

@foreach ($introLines as $line)
{{ $line }}

@endforeach
@isset($actionText)
<x-mail::button :url="$actionUrl">
{{ $actionText }}
</x-mail::button>
@endisset

@if (! empty($outroLines))
<x-mail::panel>
@foreach ($outroLines as $line)
{{ $line }}

@endforeach
</x-mail::panel>
@endif

Un saludo,<br>
El equipo de AgroConnect

@isset($actionText)
<x-slot:subcopy>
¿El botón no funciona? Copiá y pegá este enlace en tu navegador: <span class="break-all">[{{ $displayableActionUrl }}]({{ $actionUrl }})</span>
</x-slot:subcopy>
@endisset
</x-mail::message>

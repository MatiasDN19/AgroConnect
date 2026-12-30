{{-- El nombre y el mensaje (que incluye el título de la publicación) los escriben los
usuarios: van en HTML y no en Markdown para que [texto](link) no se convierta en un enlace. --}}
<x-mail::message>
<h1>¡Hola, {{ $alerta->usuario?->name ?? 'Usuario' }}!</h1>

<p>{{ $alerta->mensaje }}</p>

@if ($alerta->publicacion_id)
<x-mail::button :url="route('publicaciones.show', $alerta->publicacion_id)">
Ver publicación
</x-mail::button>
@endif

Un saludo,<br>
El equipo de AgroConnect
</x-mail::message>

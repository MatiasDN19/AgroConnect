<x-mail::message>
<h1>¡Hola!</h1>

Ingresaste con tu cuenta de administrador. Para entrar al panel, usá este código:

<div class="codigo">{{ $codigo }}</div>

<x-mail::panel>
El código vence en <strong>10 minutos</strong>. Si no intentaste iniciar sesión, cambiá tu contraseña cuanto antes.
</x-mail::panel>

Un saludo,<br>
El equipo de AgroConnect
</x-mail::message>

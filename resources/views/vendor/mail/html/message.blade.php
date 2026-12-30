{{-- Plantilla de todos los mails de AgroConnect. Los colores están en themes/default.css. --}}
<x-mail::layout>
{{-- El celular: el layout de Laravel ya achica el cuerpo y el pie, falta el encabezado. --}}
<x-slot:head>
<style>
@media only screen and (max-width: 600px) {
.header-inner {
width: 100% !important;
}

.header-cell,
.content-cell {
padding: 20px !important;
}
}
</style>
</x-slot:head>

<x-slot:header>
<x-mail::header :url="config('app.url')" />
</x-slot:header>

{!! $slot !!}

@isset($subcopy)
<x-slot:subcopy>
<x-mail::subcopy>
{!! $subcopy !!}
</x-mail::subcopy>
</x-slot:subcopy>
@endisset

<x-slot:footer>
<x-mail::footer>
**Consorcio Productivo de Laguna Naineck**<br>
Este es un correo automático de AgroConnect.<br>
<a href="{{ config('app.url') }}">{{ parse_url(config('app.url'), PHP_URL_HOST) }}</a>
</x-mail::footer>
</x-slot:footer>
</x-mail::layout>

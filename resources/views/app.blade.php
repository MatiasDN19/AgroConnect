<!DOCTYPE html>
<html lang="{{ str_replace('_', '-', app()->getLocale()) }}" class="motion-safe:scroll-smooth">
    <head>
        <meta charset="utf-8">
        <meta name="viewport" content="width=device-width, initial-scale=1">

        <title inertia>{{ config('app.name', 'Laravel') }}</title>

        <!-- Lo que muestran los buscadores debajo del título (KAN-325) -->
        @isset($vistaPrevia)
            <meta name="description" content="{{ $vistaPrevia['descripcion'] }}">

            <!-- Lo que muestra WhatsApp al compartir una publicación (KAN-321) -->
            <meta property="og:type" content="website">
            <meta property="og:site_name" content="AgroConnect">
            <meta property="og:title" content="{{ $vistaPrevia['titulo'] }}">
            <meta property="og:description" content="{{ $vistaPrevia['descripcion'] }}">
            <meta property="og:image" content="{{ $vistaPrevia['imagen'] }}">
            <meta property="og:url" content="{{ $vistaPrevia['url'] }}">

            <!-- Se comparten por link, pero no aparecen en Google: tienen el nombre del productor. -->
            <meta name="robots" content="noindex">
        @else
            <meta name="description" content="AgroConnect es el marketplace del Consorcio Productivo de Laguna Naineck, Formosa: comprale directo a los productores de la zona, sin intermediarios.">
        @endisset

        <!-- Ícono de la pestaña. El .ico es para navegadores viejos y el .png, para
             cuando se guarda la web en la pantalla de inicio del celular. -->
        <link rel="icon" href="/favicon.ico" sizes="32x32">
        <link rel="icon" href="/favicon.svg" type="image/svg+xml">
        <link rel="apple-touch-icon" href="/apple-touch-icon.png">

        <!-- Fuentes de la marca: Manrope (texto), Bricolage Grotesque (títulos) y Caveat Brush (acento manuscrito) -->
        <link rel="preconnect" href="https://fonts.googleapis.com">
        <link rel="preconnect" href="https://fonts.gstatic.com" crossorigin>
        <link href="https://fonts.googleapis.com/css2?family=Bricolage+Grotesque:opsz,wght@12..96,600;12..96,700;12..96,800&family=Caveat+Brush&family=Manrope:wght@400;500;600;700;800&display=swap" rel="stylesheet" />

        <!-- Fondo de la página antes de que carguen los estilos y React (KAN-349):
             sin esto se ve un fogonazo blanco al entrar. Mismo color que marca.fondo
             en tailwind.config.js. -->
        <style>html, body { background-color: #E8EEF5; }</style>

        <!-- Scripts -->
        @routes
        @viteReactRefresh
        @vite(['resources/js/app.tsx', "resources/js/Pages/{$page['component']}.tsx"])
        @inertiaHead
    </head>
    <body class="font-sans antialiased">
        @inertia
    </body>
</html>

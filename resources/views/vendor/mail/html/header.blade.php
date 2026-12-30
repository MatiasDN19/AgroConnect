@props(['url'])
{{-- El nombre va también como texto: muchos programas de correo no muestran las
imágenes hasta que uno las acepta. El logo es PNG porque Outlook no lee WebP. --}}
<tr>
<td class="header" align="center">
<table class="header-inner" align="center" width="570" cellpadding="0" cellspacing="0" role="presentation">
<tr>
<td class="header-cell">
<a href="{{ $url }}"><img src="{{ asset('images/mails/logo.png') }}" class="logo" width="56" height="56" alt=""><span class="nombre-agro">Agro</span><span class="nombre-connect">Connect</span></a>
</td>
</tr>
</table>
</td>
</tr>

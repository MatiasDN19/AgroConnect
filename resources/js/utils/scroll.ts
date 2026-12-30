// Baja (o sube) hasta el elemento con ese id. El alto del navbar fijo se
// descuenta con scroll-mt-* en el elemento de destino.
// Va directo, sin deslizarse, si el dispositivo pide menos movimiento o con
// directo: true. Esto último es para páginas recién abiertas: si algo de más
// arriba termina de cargar mientras se desliza, el destino se corre y queda corto.
export function irAlAncla(id: string, { directo = false } = {}) {
    const reducir = window.matchMedia(
        '(prefers-reduced-motion: reduce)',
    ).matches;
    document.getElementById(id)?.scrollIntoView({
        behavior: directo || reducir ? 'instant' : 'smooth',
    });
}

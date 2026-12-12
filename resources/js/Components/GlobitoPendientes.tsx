// Número de solicitudes por responder al lado de un link del menú (KAN-276).
// Ámbar, como los pendientes del panel admin. Con 0 no se muestra nada.
export default function GlobitoPendientes({ cantidad }: { cantidad: number }) {
    if (cantidad <= 0) return null;

    return (
        <span className="flex h-5 min-w-[1.25rem] items-center justify-center rounded-full bg-marca-ambar px-1.5 text-[11px] font-bold leading-none text-amber-950">
            <span aria-hidden="true">{cantidad > 9 ? '9+' : cantidad}</span>
            <span className="sr-only">
                , {cantidad} {cantidad === 1 ? 'pendiente' : 'pendientes'}
            </span>
        </span>
    );
}

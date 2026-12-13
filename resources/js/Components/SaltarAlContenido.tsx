// Primer link de cada página (KAN-325): quien navega con el teclado salta el menú
// y va directo al contenido. Solo se ve al llegar con Tab.
// El <main> de la página tiene que llevar {...DESTINO_CONTENIDO}.
export default function SaltarAlContenido() {
    return (
        <a
            href="#contenido"
            className="sr-only focus:not-sr-only focus:fixed focus:left-4 focus:top-3 focus:z-[60] focus:rounded-xl focus:bg-marca-tinta focus:px-5 focus:py-3 focus:text-sm focus:font-semibold focus:text-white focus:shadow-lg focus:outline-none focus:ring-2 focus:ring-marca-ambar"
        >
            Saltar al contenido
        </a>
    );
}

// tabIndex -1: el <main> recibe el foco al saltar (así el próximo Tab sigue desde
// ahí), pero no suma una parada más al recorrer la página.
export const DESTINO_CONTENIDO = { id: 'contenido', tabIndex: -1 } as const;

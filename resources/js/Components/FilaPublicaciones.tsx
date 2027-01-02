import PublicacionCard, {
    PublicacionResumen,
} from '@/Components/PublicacionCard';
import { ChevronLeft, ChevronRight } from 'lucide-react';
import { ReactNode, useCallback, useEffect, useRef, useState } from 'react';

// Fila de publicaciones que se desliza de costado, con flechas en la compu.
// La usan "Sugeridos para vos" (KAN-170) y "Más de este productor" (KAN-321).
// Sin publicaciones no muestra nada (ni el título).
export default function FilaPublicaciones({
    id,
    titulo,
    bajada,
    publicaciones,
    enlaceProductor = true,
}: {
    id: string;
    titulo: ReactNode;
    bajada?: ReactNode;
    publicaciones: PublicacionResumen[];
    enlaceProductor?: boolean;
}) {
    const fila = useRef<HTMLUListElement>(null);
    const [enInicio, setEnInicio] = useState(true);
    const [enFinal, setEnFinal] = useState(false);

    // Habilita o deshabilita las flechas según dónde está la fila.
    const actualizarFlechas = useCallback(() => {
        const el = fila.current;
        if (!el) return;
        setEnInicio(el.scrollLeft <= 4);
        setEnFinal(el.scrollLeft + el.clientWidth >= el.scrollWidth - 4);
    }, []);

    useEffect(() => {
        actualizarFlechas();
        window.addEventListener('resize', actualizarFlechas);
        return () => window.removeEventListener('resize', actualizarFlechas);
    }, [publicaciones, actualizarFlechas]);

    const desplazar = (direccion: 1 | -1) => {
        const el = fila.current;
        if (!el) return;
        const reducir = window.matchMedia(
            '(prefers-reduced-motion: reduce)',
        ).matches;
        el.scrollBy({
            left: direccion * el.clientWidth * 0.85,
            behavior: reducir ? 'auto' : 'smooth',
        });
    };

    if (publicaciones.length === 0) return null;

    const hayMasDeUnaPantalla = !(enInicio && enFinal);

    return (
        <section aria-labelledby={id} className="aparecer space-y-4">
            <div className="flex items-end justify-between gap-4">
                <div>
                    <h2
                        id={id}
                        className="flex items-center gap-2 font-display text-xl font-bold text-marca-tinta"
                    >
                        {titulo}
                    </h2>
                    {bajada && (
                        <p className="text-sm text-slate-600">{bajada}</p>
                    )}
                </div>

                {hayMasDeUnaPantalla && (
                    <div className="hidden gap-2 sm:flex">
                        <BotonFlecha
                            etiqueta="Ver las anteriores"
                            onClick={() => desplazar(-1)}
                            deshabilitado={enInicio}
                        >
                            <ChevronLeft className="h-5 w-5" />
                        </BotonFlecha>
                        <BotonFlecha
                            etiqueta="Ver más"
                            onClick={() => desplazar(1)}
                            deshabilitado={enFinal}
                        >
                            <ChevronRight className="h-5 w-5" />
                        </BotonFlecha>
                    </div>
                )}
            </div>

            {/* snap: al soltar, la fila "encaja" en una tarjeta. pb deja lugar a la barra. */}
            <ul
                ref={fila}
                onScroll={actualizarFlechas}
                className="-mx-4 flex snap-x snap-mandatory gap-4 overflow-x-auto scroll-smooth px-4 pb-3 motion-reduce:scroll-auto sm:mx-0 sm:px-0"
            >
                {publicaciones.map((publicacion) => (
                    <li
                        key={publicacion.id}
                        className="w-64 shrink-0 snap-start sm:w-72"
                    >
                        <PublicacionCard
                            publicacion={publicacion}
                            enlaceProductor={enlaceProductor}
                        />
                    </li>
                ))}
            </ul>
        </section>
    );
}

function BotonFlecha({
    etiqueta,
    onClick,
    deshabilitado,
    children,
}: {
    etiqueta: string;
    onClick: () => void;
    deshabilitado: boolean;
    children: ReactNode;
}) {
    return (
        <button
            type="button"
            onClick={onClick}
            disabled={deshabilitado}
            aria-label={etiqueta}
            className="rounded-full bg-white p-2 text-slate-700 shadow-sm ring-1 ring-slate-200 transition hover:bg-slate-50 focus:outline-none focus-visible:ring-2 focus-visible:ring-marca-azul disabled:cursor-not-allowed disabled:opacity-40"
        >
            {children}
        </button>
    );
}

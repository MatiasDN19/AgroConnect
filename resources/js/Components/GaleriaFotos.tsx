import PlaceholderCategoria from '@/Components/PlaceholderCategoria';
import { PublicacionFoto } from '@/types';
import { Dialog, DialogPanel } from '@headlessui/react';
import { ChevronLeft, ChevronRight, Expand, X } from 'lucide-react';
import { useEffect, useRef, useState } from 'react';

// Fila de fotos que se desliza con el dedo y "encaja" de a una. La foto actual
// sale siempre de la posición de la fila: así dedo, flechas y miniaturas no se
// pueden desincronizar.
function usePista(inicial = 0) {
    const pista = useRef<HTMLUListElement>(null);
    const [actual, setActual] = useState(inicial);

    const alDeslizar = () => {
        const el = pista.current;
        if (el?.clientWidth) {
            setActual(Math.round(el.scrollLeft / el.clientWidth));
        }
    };

    const ir = (indice: number, suave = true) => {
        const el = pista.current;
        if (!el) return;
        const total = el.children.length;
        const reducido = window.matchMedia(
            '(prefers-reduced-motion: reduce)',
        ).matches;
        el.scrollTo({
            left: ((indice + total) % total) * el.clientWidth,
            behavior: suave && !reducido ? 'smooth' : 'instant',
        });
    };

    return { pista, actual, alDeslizar, ir };
}

const CLASES_PISTA =
    'flex snap-x snap-mandatory overflow-x-auto [scrollbar-width:none] [&::-webkit-scrollbar]:hidden';

// Galería del detalle de la publicación (KAN-205, rediseño en KAN-321): se
// desliza, tiene flechas y miniaturas en la compu, y se abre en pantalla
// completa. Sin fotos, el placeholder de la categoría.
export default function GaleriaFotos({
    fotos,
    titulo,
    categoria,
}: {
    fotos: PublicacionFoto[];
    titulo: string;
    categoria: string;
}) {
    const { pista, actual, alDeslizar, ir } = usePista();
    const [ampliada, setAmpliada] = useState(false);

    if (fotos.length === 0) {
        return (
            <PlaceholderCategoria
                categoria={categoria}
                className="aspect-[4/3] w-full sm:rounded-2xl"
            />
        );
    }

    const total = fotos.length;

    return (
        <div className="space-y-3">
            <div className="group relative overflow-hidden bg-slate-100 sm:rounded-2xl">
                <ul ref={pista} onScroll={alDeslizar} className={CLASES_PISTA}>
                    {fotos.map((foto, i) => (
                        <li
                            key={foto.id}
                            className="w-full shrink-0 snap-center"
                        >
                            <button
                                type="button"
                                onClick={() => setAmpliada(true)}
                                className="block w-full cursor-zoom-in focus:outline-none focus-visible:ring-4 focus-visible:ring-inset focus-visible:ring-marca-azul"
                            >
                                <img
                                    src={foto.url}
                                    alt={`${titulo}: foto ${i + 1} de ${total}`}
                                    loading={i === 0 ? 'eager' : 'lazy'}
                                    className="aspect-[4/3] w-full object-cover"
                                />
                                <span className="sr-only">
                                    Ver en pantalla completa
                                </span>
                            </button>
                        </li>
                    ))}
                </ul>

                <span
                    aria-hidden="true"
                    className="pointer-events-none absolute right-3 top-3 rounded-full bg-black/55 p-2 text-white"
                >
                    <Expand className="h-4 w-4" />
                </span>

                {total > 1 && (
                    <>
                        <Flechas actual={actual} ir={ir} />
                        <Contador actual={actual} total={total} />
                    </>
                )}
            </div>

            {total > 1 && (
                <ul className="hidden gap-2 overflow-x-auto p-1 sm:flex">
                    {fotos.map((foto, i) => (
                        <li key={foto.id} className="shrink-0">
                            <button
                                type="button"
                                onClick={() => ir(i)}
                                aria-label={`Ver foto ${i + 1} de ${total}`}
                                aria-current={i === actual ? 'true' : undefined}
                                className={`block h-16 w-20 overflow-hidden rounded-lg ring-2 transition focus:outline-none focus-visible:ring-marca-tinta ${
                                    i === actual
                                        ? 'ring-marca-azul'
                                        : 'opacity-70 ring-transparent hover:opacity-100'
                                }`}
                            >
                                <img
                                    src={foto.url}
                                    alt=""
                                    loading="lazy"
                                    className="h-full w-full object-cover"
                                />
                            </button>
                        </li>
                    ))}
                </ul>
            )}

            {ampliada && (
                <PantallaCompleta
                    fotos={fotos}
                    titulo={titulo}
                    inicial={actual}
                    onCerrar={(ultima) => {
                        setAmpliada(false);
                        ir(ultima, false);
                    }}
                />
            )}
        </div>
    );
}

function PantallaCompleta({
    onCerrar,
    ...props
}: {
    fotos: PublicacionFoto[];
    titulo: string;
    inicial: number;
    onCerrar: (ultima: number) => void;
}) {
    // La última foto vista, para que la galería quede en la misma al cerrar.
    const ultima = useRef(props.inicial);
    const cerrar = () => onCerrar(ultima.current);

    return (
        <Dialog
            open
            onClose={cerrar}
            className="relative z-50"
            aria-label={`Fotos de ${props.titulo}`}
        >
            <DialogPanel className="fixed inset-0 bg-black">
                <PistaCompleta
                    {...props}
                    onCambio={(indice) => (ultima.current = indice)}
                />
                <button
                    type="button"
                    onClick={cerrar}
                    aria-label="Cerrar"
                    className="absolute right-3 top-3 rounded-full bg-white/15 p-2.5 text-white transition hover:bg-white/25 focus:outline-none focus-visible:ring-2 focus-visible:ring-white"
                >
                    <X className="h-6 w-6" aria-hidden="true" />
                </button>
            </DialogPanel>
        </Dialog>
    );
}

function PistaCompleta({
    fotos,
    titulo,
    inicial,
    onCambio,
}: {
    fotos: PublicacionFoto[];
    titulo: string;
    inicial: number;
    onCambio: (indice: number) => void;
}) {
    const { pista, actual, alDeslizar, ir } = usePista(inicial);
    const total = fotos.length;

    // Abre en la foto que se estaba mirando.
    useEffect(() => {
        ir(inicial, false);
        // eslint-disable-next-line react-hooks/exhaustive-deps
    }, []);

    useEffect(() => {
        onCambio(actual);
    }, [actual, onCambio]);

    // Las flechas del teclado, esté donde esté el foco.
    useEffect(() => {
        const alTeclear = (e: KeyboardEvent) => {
            if (e.key !== 'ArrowLeft' && e.key !== 'ArrowRight') return;
            e.preventDefault();
            ir(actual + (e.key === 'ArrowRight' ? 1 : -1));
        };
        window.addEventListener('keydown', alTeclear);
        return () => window.removeEventListener('keydown', alTeclear);
    });

    return (
        <>
            <ul
                ref={pista}
                onScroll={alDeslizar}
                className={`h-full ${CLASES_PISTA}`}
            >
                {fotos.map((foto, i) => (
                    <li
                        key={foto.id}
                        className="flex h-full w-full shrink-0 snap-center items-center justify-center"
                    >
                        <img
                            src={foto.url}
                            alt={`${titulo}: foto ${i + 1} de ${total}`}
                            className="max-h-full max-w-full object-contain"
                        />
                    </li>
                ))}
            </ul>
            {total > 1 && (
                <>
                    <Flechas actual={actual} ir={ir} siempre />
                    <Contador actual={actual} total={total} />
                </>
            )}
        </>
    );
}

// En el celu no hacen falta (se desliza con el dedo), salvo en pantalla completa.
function Flechas({
    actual,
    ir,
    siempre = false,
}: {
    actual: number;
    ir: (indice: number) => void;
    siempre?: boolean;
}) {
    const clases = `absolute top-1/2 -translate-y-1/2 rounded-full bg-white/90 p-2 text-marca-tinta shadow transition hover:bg-white focus:outline-none focus-visible:ring-2 focus-visible:ring-marca-azul ${
        siempre ? '' : 'hidden sm:block'
    }`;

    return (
        <>
            <button
                type="button"
                onClick={() => ir(actual - 1)}
                aria-label="Foto anterior"
                className={`left-3 ${clases}`}
            >
                <ChevronLeft className="h-5 w-5" aria-hidden="true" />
            </button>
            <button
                type="button"
                onClick={() => ir(actual + 1)}
                aria-label="Foto siguiente"
                className={`right-3 ${clases}`}
            >
                <ChevronRight className="h-5 w-5" aria-hidden="true" />
            </button>
        </>
    );
}

function Contador({ actual, total }: { actual: number; total: number }) {
    return (
        <span className="pointer-events-none absolute bottom-3 right-3 rounded-full bg-black/55 px-2.5 py-0.5 text-xs font-medium text-white">
            {actual + 1} / {total}
        </span>
    );
}

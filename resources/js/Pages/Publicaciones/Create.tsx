import AvisoAlSalir from '@/Components/AvisoAlSalir';
import { Bloque, BotonGuardar, BotonSecundario } from '@/Components/Formulario';
import AuthenticatedLayout from '@/Layouts/AuthenticatedLayout';
import { Categoria, LimitesFotos, PageProps } from '@/types';
import { Head, useForm, usePage } from '@inertiajs/react';
import { Camera, Check, FileClock, Package, Tag } from 'lucide-react';
import { FormEventHandler, useEffect, useRef, useState } from 'react';
import {
    Borrador,
    borrarBorrador,
    guardarBorrador,
    leerBorrador,
} from './Partials/borradorPublicacion';
import {
    CAMPOS_POR_PASO,
    CAMPOS_TEXTO,
    DatosTexto,
    enfocarPrimerError,
    pasoConError,
    PublicacionFormData,
    textosDistintos,
    validarCampos,
} from './Partials/datosPublicacion';
import {
    CamposFotos,
    CamposPrecio,
    CamposProducto,
    SinCategorias,
} from './Partials/PublicacionForm';
import VistaPrevia from './Partials/VistaPrevia';

const PASOS = [
    {
        titulo: 'Qué vendés',
        descripcion: 'Contá qué es, para que lo encuentren.',
        Icono: Package,
    },
    {
        titulo: 'Fotos',
        descripcion: 'Son opcionales, pero ayudan a vender.',
        Icono: Camera,
    },
    {
        titulo: 'Precio y stock',
        descripcion: 'Lo podés cambiar cuando quieras.',
        Icono: Tag,
    },
];
const ULTIMO = PASOS.length - 1;

type Props = {
    categorias: Pick<Categoria, 'id' | 'nombre'>[];
    limites_fotos: LimitesFotos;
};

// Se puede llegar con datos precargados en la URL, por ejemplo desde el
// bloque del Plan Nutrir del Inicio (KAN-341):
// /publicaciones/crear?categoria_id=1&titulo=Zapallo&unidad=kg
function datosDeLaUrl(categorias: Props['categorias']): DatosTexto {
    const precarga = new URLSearchParams(window.location.search);
    const categoria = precarga.get('categoria_id') ?? '';

    return {
        // Solo si es una categoría que existe.
        categoria_id: categorias.some((c) => String(c.id) === categoria)
            ? categoria
            : '',
        titulo: (precarga.get('titulo') ?? '').slice(0, 255),
        descripcion: '',
        precio: '',
        unidad: (precarga.get('unidad') ?? '').slice(0, 50),
        stock: '',
    };
}

// Publicar en 3 pasos con vista previa (KAN-320).
export default function Create({ categorias, limites_fotos }: Props) {
    const { auth } = usePage<PageProps>().props;
    const usuarioId = auth.user.id;

    // Lo que había al entrar. Primero se elige si seguir con eso: así nunca se
    // pisa un borrador sin avisar.
    const [pendiente, setPendiente] = useState(() => leerBorrador(usuarioId));
    const [retomado, setRetomado] = useState<Borrador | null>(null);

    return (
        <AuthenticatedLayout>
            <Head title="Nueva publicación" />

            <div className="mx-auto max-w-6xl space-y-6 px-4 py-8 sm:px-6 lg:px-8">
                <h1 className="font-display text-2xl font-extrabold text-marca-tinta sm:text-3xl">
                    Nueva publicación
                </h1>

                {categorias.length === 0 ? (
                    <SinCategorias />
                ) : pendiente ? (
                    <ElegirBorrador
                        borrador={pendiente}
                        onSeguir={() => {
                            setRetomado(pendiente);
                            setPendiente(null);
                        }}
                        onDescartar={() => {
                            borrarBorrador(usuarioId);
                            setPendiente(null);
                        }}
                    />
                ) : (
                    <FormularioEnPasos
                        categorias={categorias}
                        limites_fotos={limites_fotos}
                        usuarioId={usuarioId}
                        borrador={retomado}
                    />
                )}
            </div>
        </AuthenticatedLayout>
    );
}

function ElegirBorrador({
    borrador,
    onSeguir,
    onDescartar,
}: {
    borrador: Borrador;
    onSeguir: () => void;
    onDescartar: () => void;
}) {
    const fecha = new Intl.DateTimeFormat('es-AR', {
        day: 'numeric',
        month: 'long',
        hour: '2-digit',
        minute: '2-digit',
        hourCycle: 'h23',
    }).format(new Date(borrador.guardado));

    return (
        <div className="max-w-2xl">
            <Bloque
                Icono={FileClock}
                titulo="Tenés una publicación sin terminar"
                descripcion={`La dejaste el ${fecha}.`}
            >
                <p className="break-words font-semibold text-marca-tinta">
                    {borrador.datos.titulo.trim() || 'Todavía sin título'}
                </p>
                <p className="text-sm text-slate-600">
                    Guardamos lo que escribiste. Si habías elegido fotos, vas a
                    tener que elegirlas de nuevo.
                </p>
                <div className="flex flex-wrap gap-3">
                    <BotonGuardar type="button" onClick={onSeguir}>
                        Seguir donde estaba
                    </BotonGuardar>
                    <BotonSecundario onClick={onDescartar}>
                        Empezar de cero
                    </BotonSecundario>
                </div>
            </Bloque>
        </div>
    );
}

function FormularioEnPasos({
    categorias,
    limites_fotos,
    usuarioId,
    borrador,
}: Props & { usuarioId: number; borrador: Borrador | null }) {
    // Con qué arrancaría vacío: sirve para saber si escribió algo.
    const [base] = useState(() => datosDeLaUrl(categorias));

    const { data, setData, post, processing, errors, setError, clearErrors } =
        useForm<PublicacionFormData>(() => ({
            ...base,
            ...borrador?.datos,
            fotos: [],
            fotos_eliminar: [],
        }));

    const [paso, setPaso] = useState(() =>
        Math.min(Math.max(borrador?.paso ?? 0, 0), ULTIMO),
    );
    const [haciaAtras, setHaciaAtras] = useState(false);
    const arriba = useRef<HTMLDivElement>(null);
    const ultimoCambio = useRef(0);

    const hayTexto = textosDistintos(data, base);

    // Se guarda solo, en cada cambio: si el celu cierra la página al abrir la
    // cámara, no se pierde lo escrito.
    useEffect(() => {
        if (hayTexto) guardarBorrador(usuarioId, data, paso);
        else borrarBorrador(usuarioId);
    }, [usuarioId, data, paso, hayTexto]);

    const irA = (nuevo: number) => {
        if (nuevo === paso) return;
        ultimoCambio.current = Date.now();
        setHaciaAtras(nuevo < paso);
        setPaso(nuevo);
        // El foco al comienzo del paso: lo anuncia el lector de pantalla y, en
        // el celu, no queda a mitad de página.
        setTimeout(() => {
            arriba.current?.focus({ preventScroll: true });
            arriba.current?.scrollIntoView({ block: 'start' });
        });
    };

    const mostrarErrores = (errores: Partial<Record<string, string>>) => {
        const conError = pasoConError(errores);
        if (conError >= 0) irA(conError);
        enfocarPrimerError(errores);
    };

    const enviar: FormEventHandler = (e) => {
        e.preventDefault();
        // Un doble clic en "Siguiente" no tiene que llegar a "Publicar".
        if (Date.now() - ultimoCambio.current < 400) return;

        const errores = validarCampos(
            data,
            paso < ULTIMO ? CAMPOS_POR_PASO[paso] : CAMPOS_TEXTO,
        );
        if (Object.keys(errores).length > 0) {
            setError(errores as Record<keyof PublicacionFormData, string>);
            mostrarErrores(errores);
            return;
        }

        if (paso < ULTIMO) {
            irA(paso + 1);
            return;
        }

        post(route('publicaciones.store'), {
            onSuccess: () => borrarBorrador(usuarioId),
            onError: mostrarErrores,
        });
    };

    const campos = {
        data,
        errors,
        cambiar: <K extends keyof PublicacionFormData>(
            campo: K,
            valor: PublicacionFormData[K],
        ) => {
            // El tipo de setData de Inertia no acepta un campo genérico.
            setData((previo) => ({ ...previo, [campo]: valor }));
            const resueltos = Object.keys(errors).filter((e) =>
                e.startsWith(campo),
            );
            if (resueltos.length > 0) {
                clearErrors(...(resueltos as (keyof PublicacionFormData)[]));
            }
        },
    };

    return (
        <div className="grid items-start gap-8 lg:grid-cols-[minmax(0,1fr),20rem]">
            <div
                ref={arriba}
                tabIndex={-1}
                aria-label={`Paso ${paso + 1} de ${PASOS.length}: ${PASOS[paso].titulo}`}
                role="group"
                className="min-w-0 scroll-mt-24 space-y-5 focus:outline-none"
            >
                <Progreso paso={paso} onIr={irA} />

                <form onSubmit={enviar} noValidate className="space-y-5">
                    <div
                        key={paso}
                        className={haciaAtras ? 'paso-atras' : 'paso-adelante'}
                    >
                        <Bloque {...PASOS[paso]}>
                            {paso === 0 && (
                                <CamposProducto
                                    {...campos}
                                    categorias={categorias}
                                />
                            )}
                            {paso === 1 && (
                                <CamposFotos
                                    {...campos}
                                    limitesFotos={limites_fotos}
                                />
                            )}
                            {paso === 2 && (
                                <CamposPrecio
                                    {...campos}
                                    categorias={categorias}
                                />
                            )}
                        </Bloque>
                    </div>

                    <div className="flex justify-between gap-3">
                        {paso > 0 && (
                            <BotonSecundario
                                onClick={() => irA(paso - 1)}
                                disabled={processing}
                            >
                                Atrás
                            </BotonSecundario>
                        )}
                        <BotonGuardar className="ms-auto" disabled={processing}>
                            {paso < ULTIMO
                                ? 'Siguiente'
                                : processing
                                  ? 'Publicando…'
                                  : 'Publicar'}
                        </BotonGuardar>
                    </div>
                </form>
            </div>

            <aside className="lg:sticky lg:top-24">
                <VistaPrevia data={data} categorias={categorias} />
            </aside>

            <AvisoAlSalir
                activo={hayTexto || data.fotos.length > 0}
                titulo="¿Salir sin publicar?"
                texto="Te guardamos lo que escribiste en este navegador por 7 días. Las fotos vas a tener que elegirlas de nuevo."
                onDescartar={() => borrarBorrador(usuarioId)}
            />
        </div>
    );
}

// Barra de progreso. Se puede volver tocando un paso anterior; para avanzar hay
// que pasar por "Siguiente", que valida.
function Progreso({
    paso,
    onIr,
}: {
    paso: number;
    onIr: (paso: number) => void;
}) {
    return (
        <ol className="grid grid-cols-3 gap-2 sm:gap-3">
            {PASOS.map(({ titulo }, i) => {
                const hecho = i < paso;
                const contenido = (
                    <>
                        <span
                            className={`block h-1.5 rounded-full transition-colors duration-200 ${
                                i <= paso ? 'bg-marca-azul' : 'bg-slate-300'
                            }`}
                        />
                        <span
                            className={`mt-2 flex items-center gap-1.5 text-xs sm:text-sm ${
                                i === paso
                                    ? 'font-bold text-marca-tinta'
                                    : 'font-medium text-slate-600'
                            }`}
                        >
                            {hecho ? (
                                <Check
                                    className="h-4 w-4 shrink-0 text-marca-azul-profundo"
                                    aria-hidden="true"
                                />
                            ) : (
                                <span>{i + 1}.</span>
                            )}
                            {titulo}
                        </span>
                    </>
                );

                return (
                    <li
                        key={titulo}
                        aria-current={i === paso ? 'step' : undefined}
                    >
                        {hecho ? (
                            <button
                                type="button"
                                onClick={() => onIr(i)}
                                aria-label={`Volver a ${titulo}`}
                                className="block w-full rounded text-left focus:outline-none focus-visible:ring-2 focus-visible:ring-marca-azul focus-visible:ring-offset-2"
                            >
                                {contenido}
                            </button>
                        ) : (
                            contenido
                        )}
                    </li>
                );
            })}
        </ol>
    );
}

import Avatar from '@/Components/Avatar';
import {
    BloqueVerificarEmail,
    useEmailVerificado,
} from '@/Components/AvisoVerificarEmail';
import BotonCompartir from '@/Components/BotonCompartir';
import BotonFavorito from '@/Components/BotonFavorito';
import DenunciarPublicacion, {
    MiDenuncia,
} from '@/Components/DenunciarPublicacion';
import Estrellas from '@/Components/Estrellas';
import FilaPublicaciones from '@/Components/FilaPublicaciones';
import { BotonGuardar } from '@/Components/Formulario';
import GaleriaFotos from '@/Components/GaleriaFotos';
import { PublicacionResumen } from '@/Components/PublicacionCard';
import SocioBadge from '@/Components/SocioBadge';
import SolicitarCompra, {
    MiSolicitud,
    sePuedeSolicitar,
} from '@/Components/SolicitarCompra';
import WhatsappButton from '@/Components/WhatsappButton';
import AuthenticatedLayout from '@/Layouts/AuthenticatedLayout';
import PublicoLayout from '@/Layouts/PublicoLayout';
import {
    Categoria,
    PageProps,
    Publicacion,
    PublicacionFoto,
    User,
} from '@/types';
import { textoDistancia } from '@/utils/distancia';
import { formatearPrecio } from '@/utils/formato';
import { numeroWhatsapp } from '@/utils/whatsapp';
import { Head, Link, usePage } from '@inertiajs/react';
import { ChevronLeft, MapPin, Phone } from 'lucide-react';
import { ReactNode, useEffect, useState } from 'react';
import { AccionesDueno, Moderacion } from './Partials/AccionesPublicacion';
import AvisosPublicacion from './Partials/AvisosPublicacion';
import ResenasPublicacion, {
    ResenaDetalle,
} from './Partials/ResenasPublicacion';

// Lo que manda PublicacionController::show() (con las relaciones cargadas).
// Sin cuenta no viajan el teléfono ni los nombres de las reseñas (KAN-321).
type PublicacionDetalle = Publicacion & {
    categoria: Pick<Categoria, 'id' | 'nombre'>;
    usuario: Pick<
        User,
        'id' | 'name' | 'telefono' | 'socio_validado' | 'localidad'
    >;
    resenas: ResenaDetalle[];
    fotos: PublicacionFoto[];
};

const CLASES_TARJETA =
    'bg-white p-5 shadow-sm ring-1 ring-slate-200/70 sm:rounded-2xl sm:p-6';

export default function Show({
    publicacion,
    puntuacion_promedio,
    mi_denuncia,
    mi_solicitud,
    distancia_km,
    es_favorito,
    mas_del_productor,
}: PageProps<{
    publicacion: PublicacionDetalle;
    puntuacion_promedio: number | null;
    // Distancia entre el que mira y el productor (KAN-272). null si alguno de
    // los dos no tiene ubicación. Las coordenadas nunca llegan.
    distancia_km: number | null;
    // Denuncia del usuario logueado sobre esta publicación (KAN-65).
    mi_denuncia: MiDenuncia | null;
    // Última solicitud de compra del usuario logueado (KAN-116).
    mi_solicitud: MiSolicitud | null;
    // Si el usuario la tiene en favoritos (KAN-247).
    es_favorito: boolean;
    mas_del_productor: PublicacionResumen[];
}>) {
    // null: alguien que abrió un link compartido y no tiene cuenta.
    const usuario = usePage().props.auth.user as User | null;
    const productor = publicacion.usuario;

    // Si se llega con #resenas (alerta de reseña nueva, KAN-344), bajar hasta
    // las reseñas: Inertia no hace scroll al ancla al navegar.
    useEffect(() => {
        if (window.location.hash !== '#resenas') return;
        const reducido = window.matchMedia(
            '(prefers-reduced-motion: reduce)',
        ).matches;
        document
            .getElementById('resenas')
            ?.scrollIntoView({ behavior: reducido ? 'auto' : 'smooth' });
    }, []);

    const esDueno = usuario?.id === publicacion.usuario_id;
    const esAdmin = usuario?.rol === 'admin';
    // Misma regla que PublicacionPolicy::update. Es solo para mostrar el botón:
    // si alguien entra a /editar sin permiso, la ruta igual responde 403.
    const puedeEditar = esDueno || esAdmin;
    // El dueño no se compra ni se denuncia a sí mismo, y el admin modera desde
    // su panel. El backend valida lo mismo (KAN-65/116).
    const esComprador = usuario !== null && !puedeEditar;

    const activa = publicacion.estado === 'activa';
    const bloqueada = publicacion.estado === 'bloqueada';
    // Eliminada: solo la ve un admin, para revisarla o restaurarla.
    const eliminada = Boolean(publicacion.deleted_at);

    // Cuentas sin verificar: avisar antes de dejarlas completar un formulario (KAN-312).
    const emailVerificado = useEmailVerificado();
    const [solicitando, setSolicitando] = useState(false);
    const puedeSolicitar =
        esComprador &&
        emailVerificado &&
        sePuedeSolicitar(activa, mi_solicitud);

    // En el celu, contacto y solicitud van en la barra fija de abajo.
    const conBarra =
        !usuario || (esComprador && (puedeSolicitar || !!productor.telefono));
    const soloCompu = conBarra ? 'max-lg:hidden' : '';

    const contacto = (clases: string, corto = false) => (
        <Contacto
            productor={productor}
            titulo={publicacion.titulo}
            className={clases}
            corto={corto}
        />
    );

    const Layout = usuario ? AuthenticatedLayout : PublicoLayout;

    return (
        <Layout>
            <Head title={publicacion.titulo} />

            <div className="mx-auto flex max-w-7xl flex-col gap-6 pb-4 sm:px-6 sm:py-6 lg:px-8">
                {usuario && (
                    <Link
                        href={route('publicaciones.index')}
                        className="hidden w-fit items-center gap-1 rounded text-sm font-medium text-slate-600 hover:text-marca-azul-profundo focus:outline-none focus-visible:ring-2 focus-visible:ring-marca-azul sm:flex"
                    >
                        <ChevronLeft className="h-4 w-4" aria-hidden="true" />
                        Volver al marketplace
                    </Link>
                )}

                <AvisosPublicacion
                    publicacion={publicacion}
                    puedeEditar={puedeEditar}
                    esAdmin={esAdmin}
                />

                {/* En el celu: fotos, precio, descripción y reseñas. En la compu, la
                    tarjeta del precio va a la derecha y acompaña al bajar. El 1fr hace
                    que su alto extra no separe las fotos de la descripción. */}
                <div className="grid gap-4 sm:gap-6 lg:grid-cols-[minmax(0,1fr),22rem] lg:grid-rows-[auto,1fr] xl:grid-cols-[minmax(0,1fr),24rem]">
                    <div className="min-w-0">
                        <GaleriaFotos
                            fotos={publicacion.fotos}
                            titulo={publicacion.titulo}
                            categoria={publicacion.categoria.nombre}
                        />
                    </div>

                    <aside
                        className={`space-y-5 self-start lg:sticky lg:top-[5.5rem] lg:col-start-2 lg:row-span-2 lg:row-start-1 ${CLASES_TARJETA}`}
                    >
                        <div className="space-y-3">
                            <span className="inline-block rounded-full bg-sky-50 px-3 py-1 text-xs font-medium text-marca-azul-profundo">
                                {publicacion.categoria.nombre}
                            </span>
                            <h1 className="break-words font-display text-2xl font-extrabold leading-tight text-marca-tinta">
                                {publicacion.titulo}
                            </h1>
                            {puntuacion_promedio !== null && (
                                <a
                                    href="#resenas"
                                    className="flex w-fit items-center gap-2 rounded text-sm text-slate-600 hover:underline focus:outline-none focus-visible:ring-2 focus-visible:ring-marca-azul"
                                >
                                    <Estrellas valor={puntuacion_promedio} />
                                    {publicacion.resenas.length}{' '}
                                    {publicacion.resenas.length === 1
                                        ? 'reseña'
                                        : 'reseñas'}
                                </a>
                            )}
                            <p className="text-slate-600">
                                <span className="font-display text-3xl font-extrabold text-marca-tinta">
                                    {formatearPrecio(publicacion.precio)}
                                </span>{' '}
                                por {publicacion.unidad}
                            </p>
                            <p className="text-sm text-slate-600">
                                {publicacion.stock > 0 ? (
                                    <>
                                        Stock disponible:{' '}
                                        <strong className="text-marca-tinta">
                                            {publicacion.stock.toLocaleString(
                                                'es-AR',
                                            )}{' '}
                                            {publicacion.unidad}
                                        </strong>
                                    </>
                                ) : (
                                    <strong className="text-red-700">
                                        Sin stock disponible
                                    </strong>
                                )}
                            </p>
                        </div>

                        {/* Favoritos (KAN-188): no en las propias. Compartir: solo
                            las activas, las demás no se ven sin cuenta. */}
                        {((usuario && !esDueno && !eliminada) || activa) && (
                            <div className="flex flex-wrap gap-2">
                                {usuario && !esDueno && !eliminada && (
                                    <BotonFavorito
                                        publicacionId={publicacion.id}
                                        esFavorito={es_favorito}
                                    />
                                )}
                                {activa && !eliminada && (
                                    <BotonCompartir
                                        titulo={publicacion.titulo}
                                        url={route(
                                            'publicaciones.show',
                                            publicacion.id,
                                        )}
                                    />
                                )}
                            </div>
                        )}

                        <div className="space-y-3 border-t border-slate-100 pt-5">
                            <FichaProductor
                                productor={productor}
                                distanciaKm={esDueno ? null : distancia_km}
                                conEnlace={usuario !== null}
                            />

                            {!usuario ? (
                                <InvitacionCuenta />
                            ) : !productor.telefono ? (
                                <p className="text-sm text-slate-500">
                                    No cargó un teléfono de contacto.
                                </p>
                            ) : esDueno ? (
                                <p className="text-sm text-slate-600">
                                    Tu teléfono de contacto:{' '}
                                    <span className="font-medium text-marca-tinta">
                                        {productor.telefono}
                                    </span>
                                </p>
                            ) : (
                                contacto(`w-full ${soloCompu}`)
                            )}

                            {/* Con la publicación pausada o vendida no se puede pedir,
                                pero si ya había una solicitud se sigue viendo en qué
                                quedó. */}
                            {esComprador &&
                                (activa || mi_solicitud) &&
                                (emailVerificado || mi_solicitud ? (
                                    <SolicitarCompra
                                        publicacion={publicacion}
                                        miSolicitud={mi_solicitud}
                                        disponible={activa}
                                        abierto={solicitando}
                                        setAbierto={setSolicitando}
                                        claseBoton={
                                            puedeSolicitar ? soloCompu : ''
                                        }
                                    />
                                ) : (
                                    <BloqueVerificarEmail accion="solicitar una compra" />
                                ))}
                        </div>

                        {puedeEditar && !bloqueada && !eliminada && (
                            <AccionesDueno publicacion={publicacion} />
                        )}
                        {esAdmin && <Moderacion publicacion={publicacion} />}

                        {esComprador && (
                            <div className="border-t border-slate-100 pt-4">
                                {emailVerificado || mi_denuncia ? (
                                    <DenunciarPublicacion
                                        publicacionId={publicacion.id}
                                        miDenuncia={mi_denuncia}
                                    />
                                ) : (
                                    <BloqueVerificarEmail accion="denunciar una publicación" />
                                )}
                            </div>
                        )}
                    </aside>

                    <div className="min-w-0 space-y-4 sm:space-y-6">
                        <section className={CLASES_TARJETA}>
                            <h2 className="font-display text-xl font-bold text-marca-tinta">
                                Descripción
                            </h2>
                            {/* whitespace-pre-line respeta los saltos de línea que
                                escribió el productor */}
                            <p className="mt-2 whitespace-pre-line break-words text-slate-700">
                                {publicacion.descripcion}
                            </p>
                        </section>

                        <ResenasPublicacion
                            publicacionId={publicacion.id}
                            resenas={publicacion.resenas}
                            promedio={puntuacion_promedio}
                            usuario={usuario}
                            puedeResenar={!esDueno && !eliminada}
                        />
                    </div>
                </div>

                <div className="px-4 pt-4 sm:px-0">
                    <FilaPublicaciones
                        id="titulo-mas-del-productor"
                        titulo={
                            esDueno
                                ? 'Tus otras publicaciones'
                                : 'Más de este productor'
                        }
                        publicaciones={mas_del_productor}
                        enlaceProductor={false}
                    />
                </div>
            </div>

            {conBarra && (
                <BarraFija
                    precio={publicacion.precio}
                    unidad={publicacion.unidad}
                >
                    {usuario ? (
                        <>
                            {contacto('shrink-0', true)}
                            {puedeSolicitar && (
                                <BotonGuardar
                                    type="button"
                                    onClick={() => setSolicitando(true)}
                                    className="shrink-0 !px-4"
                                >
                                    Solicitar
                                </BotonGuardar>
                            )}
                        </>
                    ) : (
                        <Link
                            href={route('login')}
                            className="shrink-0 rounded-lg bg-marca-azul-profundo px-4 py-2.5 text-sm font-semibold text-white shadow-sm focus:outline-none focus-visible:ring-2 focus-visible:ring-marca-azul focus-visible:ring-offset-2"
                        >
                            Ingresar para comprar
                        </Link>
                    )}
                </BarraFija>
            )}
        </Layout>
    );
}

// Solo en el celu: precio y botones siempre a mano.
function BarraFija({
    precio,
    unidad,
    children,
}: {
    precio: string;
    unidad: string;
    children: ReactNode;
}) {
    // Le deja lugar abajo a la página y a los avisos (ver app.css).
    useEffect(() => {
        document.body.classList.add('con-barra-fija');
        return () => document.body.classList.remove('con-barra-fija');
    }, []);

    return (
        <div className="fixed inset-x-0 bottom-0 z-30 flex h-[4.5rem] items-center gap-2 border-t border-slate-200 bg-white px-4 shadow-[0_-8px_24px_-12px_rgba(15,37,64,0.18)] lg:hidden">
            <p className="me-auto min-w-0 leading-tight">
                <span className="block truncate font-display text-lg font-extrabold text-marca-tinta">
                    {formatearPrecio(precio)}
                </span>
                <span className="block truncate text-xs text-slate-600">
                    por {unidad}
                </span>
            </p>
            {children}
        </div>
    );
}

// Contacto (KAN-271): un solo camino, sin repetir el número. Con un celular
// válido, WhatsApp (KAN-178); con un fijo o mal cargado, llamar.
function Contacto({
    productor,
    titulo,
    className,
    corto,
}: {
    productor: PublicacionDetalle['usuario'];
    titulo: string;
    className: string;
    corto: boolean;
}) {
    if (!productor.telefono) return null;

    if (numeroWhatsapp(productor.telefono)) {
        return (
            <WhatsappButton
                telefono={productor.telefono}
                mensaje={`¡Hola ${productor.name}! Vi tu publicación "${titulo}" en AgroConnect y quería hacerte una consulta.`}
                texto={corto ? 'WhatsApp' : undefined}
                className={className}
            />
        );
    }

    return (
        <a
            href={`tel:${productor.telefono.replace(/[^\d+]/g, '')}`}
            className={`inline-flex items-center justify-center gap-2 rounded-lg bg-white px-4 py-2.5 text-sm font-semibold text-slate-700 shadow-sm ring-1 ring-slate-300 transition hover:bg-slate-50 focus:outline-none focus-visible:ring-2 focus-visible:ring-marca-azul focus-visible:ring-offset-2 ${className}`}
        >
            <Phone className="h-4 w-4" aria-hidden="true" />
            {corto ? 'Llamar' : `Llamar al ${productor.telefono}`}
        </a>
    );
}

function InvitacionCuenta() {
    return (
        <div className="space-y-3 rounded-xl bg-sky-50 p-4">
            <p className="text-sm text-marca-tinta">
                Con una cuenta gratis podés escribirle al productor, solicitar
                la compra y guardar tus favoritos.
            </p>
            <div className="grid gap-2 text-center text-sm font-semibold">
                <Link
                    href={route('login')}
                    className="rounded-lg bg-marca-azul-profundo px-4 py-2.5 text-white shadow-sm transition hover:bg-marca-azul focus:outline-none focus-visible:ring-2 focus-visible:ring-marca-azul focus-visible:ring-offset-2"
                >
                    Ingresar
                </Link>
                <Link
                    href={route('register')}
                    className="rounded-lg bg-white px-4 py-2.5 text-marca-azul-profundo ring-1 ring-slate-300 transition hover:bg-slate-50 focus:outline-none focus-visible:ring-2 focus-visible:ring-marca-azul"
                >
                    Crear cuenta
                </Link>
            </div>
        </div>
    );
}

function FichaProductor({
    productor,
    distanciaKm,
    conEnlace,
}: {
    productor: PublicacionDetalle['usuario'];
    distanciaKm: number | null;
    // El perfil público (KAN-262) pide cuenta: sin sesión va solo el nombre.
    conEnlace: boolean;
}) {
    // "Laguna Naineck · a 12 km" (KAN-274): lo que haya de las dos cosas.
    const ubicacion = [
        productor.localidad?.trim(),
        distanciaKm == null ? null : textoDistancia(Number(distanciaKm)),
    ]
        .filter(Boolean)
        .join(' · ')
        // Si solo está la distancia, arranca con mayúscula: "A 12 km".
        .replace(/^a /, 'A ');

    return (
        <div className="flex gap-3">
            <Avatar nombre={productor.name} tamano="mediano" />
            <div className="min-w-0 space-y-1.5">
                {conEnlace ? (
                    <Link
                        href={route('productores.show', productor.id)}
                        className="block w-fit max-w-full break-words rounded font-semibold text-marca-tinta underline-offset-2 hover:text-marca-azul-profundo hover:underline focus:outline-none focus-visible:ring-2 focus-visible:ring-marca-azul"
                    >
                        {productor.name}
                    </Link>
                ) : (
                    <p className="break-words font-semibold text-marca-tinta">
                        {productor.name}
                    </p>
                )}
                {productor.socio_validado && <SocioBadge />}
                {ubicacion && (
                    <p className="flex items-center gap-1.5 text-sm text-slate-600">
                        <MapPin
                            className="h-4 w-4 shrink-0 text-marca-azul"
                            aria-hidden="true"
                        />
                        {ubicacion}
                    </p>
                )}
                {conEnlace && (
                    <Link
                        href={route('productores.show', productor.id)}
                        className="inline-block rounded text-sm font-medium text-marca-azul-profundo underline-offset-2 hover:underline focus:outline-none focus-visible:ring-2 focus-visible:ring-marca-azul"
                    >
                        Ver perfil →
                    </Link>
                )}
            </div>
        </div>
    );
}

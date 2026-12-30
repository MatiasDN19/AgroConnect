import Navegacion from '@/Components/Landing/Navegacion';
import Pie from '@/Components/Landing/Pie';
import { DESTINO_CONTENIDO } from '@/Components/SaltarAlContenido';
import { PageProps, User } from '@/types';
import { Head, Link, usePage } from '@inertiajs/react';
import {
    Archive,
    Globe,
    Mail,
    Smartphone,
    Trash2,
    TriangleAlert,
} from 'lucide-react';
import { ReactNode } from 'react';

// Cómo eliminar la cuenta (KAN-367). Pública y sin login: Google Play pide un
// link donde se explique cómo borrar la cuenta y los datos, que funcione aunque
// la persona no tenga la app o ya no pueda entrar.
// Lo que dice "Qué se borra" tiene que coincidir con lo que hace el backend al
// eliminar un usuario (borrado en cascada de todo lo suyo).

// Si el admin no cargó un mail de contacto en Configuración, se usa el del
// proyecto.
const EMAIL_PROYECTO = 'agroconnect06@gmail.com';
const PLAZO = '7 días hábiles';
const DIAS_BACKUP = 14;

const SE_BORRA = [
    'Tus datos de cuenta: nombre, email, teléfono, localidad, ubicación y número de socio.',
    'Tus publicaciones, con sus fotos.',
    'Las reseñas que escribiste.',
    'Las solicitudes de compra que hiciste o recibiste.',
    'Tus favoritos, alertas y denuncias.',
    'Se cierran las sesiones abiertas en la web y en la app.',
];

export default function EliminarCuenta() {
    const { auth, contacto } = usePage<PageProps>().props;
    const usuario = auth.user as User | null;
    const email = contacto?.email || EMAIL_PROYECTO;
    const asunto = encodeURIComponent('Baja de cuenta');

    return (
        <div className="min-h-screen bg-marca-fondo text-marca-tinta">
            <Head title="Eliminar tu cuenta" />

            <Navegacion usuario={usuario} />

            <main
                {...DESTINO_CONTENIDO}
                className="mx-auto max-w-3xl px-4 pb-20 pt-8 focus:outline-none sm:px-6"
            >
                <span className="flex h-14 w-14 items-center justify-center rounded-2xl bg-red-50 text-red-600 ring-1 ring-red-100">
                    <Trash2 className="h-7 w-7" aria-hidden="true" />
                </span>
                <h1 className="mt-4 font-display text-3xl font-extrabold tracking-tight sm:text-4xl">
                    Eliminar tu cuenta de AgroConnect
                </h1>
                <p className="mt-3 text-lg text-slate-600">
                    Podés eliminar tu cuenta cuando quieras, desde la web o
                    desde la app. Al hacerlo se borran tu cuenta y todo lo que
                    cargaste.
                </p>

                <div
                    role="note"
                    className="mt-6 flex gap-3 rounded-2xl bg-amber-50 p-4 text-sm text-amber-900 ring-1 ring-amber-200"
                >
                    <TriangleAlert
                        className="mt-0.5 h-5 w-5 shrink-0"
                        aria-hidden="true"
                    />
                    <p>
                        <strong className="font-semibold">
                            No se puede deshacer.
                        </strong>{' '}
                        Si después querés volver a usar AgroConnect, vas a tener
                        que crear una cuenta nueva y cargar todo otra vez.
                    </p>
                </div>

                <Seccion titulo="Cómo eliminarla vos">
                    <div className="grid gap-4 sm:grid-cols-2">
                        <Tarjeta icono={Globe} titulo="Desde la web">
                            <ol className="list-decimal space-y-1.5 ps-5">
                                <li>
                                    <Link
                                        href={route('login')}
                                        className="font-medium text-marca-azul-profundo underline-offset-2 hover:underline"
                                    >
                                        Ingresá
                                    </Link>{' '}
                                    a tu cuenta.
                                </li>
                                <li>
                                    Tocá tu nombre, arriba a la derecha, y elegí{' '}
                                    <strong>Mi perfil</strong>.
                                </li>
                                <li>
                                    Al final de la página, en{' '}
                                    <strong>Eliminar cuenta</strong>, tocá{' '}
                                    <strong>Eliminar mi cuenta</strong>.
                                </li>
                                <li>Confirmá con tu contraseña.</li>
                            </ol>
                        </Tarjeta>
                        <Tarjeta icono={Smartphone} titulo="Desde la app">
                            <ol className="list-decimal space-y-1.5 ps-5">
                                <li>
                                    Abrí la app y tocá el círculo con tus
                                    iniciales, arriba a la derecha.
                                </li>
                                <li>
                                    Elegí <strong>Mi perfil</strong>.
                                </li>
                                <li>
                                    Al final, tocá{' '}
                                    <strong>Eliminar mi cuenta</strong>.
                                </li>
                                <li>Confirmá con tu contraseña.</li>
                            </ol>
                        </Tarjeta>
                    </div>
                </Seccion>

                <Seccion titulo="Si no podés entrar a tu cuenta">
                    <Tarjeta icono={Mail} titulo="Pedila por mail">
                        <p>
                            Escribinos a{' '}
                            <a
                                href={`mailto:${email}?subject=${asunto}`}
                                className="break-all font-medium text-marca-azul-profundo underline-offset-2 hover:underline"
                            >
                                {email}
                            </a>{' '}
                            con el asunto <strong>«Baja de cuenta»</strong>,{' '}
                            <strong>
                                desde el mismo email con el que te registraste
                            </strong>
                            : así sabemos que la cuenta es tuya. La eliminamos
                            dentro de los {PLAZO} y te avisamos cuando esté
                            hecho.
                        </p>
                    </Tarjeta>
                </Seccion>

                <Seccion titulo="Qué se borra">
                    <ul className="space-y-2">
                        {SE_BORRA.map((item) => (
                            <li key={item} className="flex gap-2.5">
                                <Trash2
                                    className="mt-1 h-4 w-4 shrink-0 text-slate-400"
                                    aria-hidden="true"
                                />
                                <span>{item}</span>
                            </li>
                        ))}
                    </ul>
                    <p className="mt-3 text-sm text-slate-500">
                        Se borra en el momento en que confirmás. No guardamos
                        una copia aparte de tu cuenta.
                    </p>
                </Seccion>

                <Seccion titulo="Qué se conserva y por cuánto tiempo">
                    <Tarjeta icono={Archive} titulo="Copias de seguridad">
                        <p>
                            Para poder recuperar el sistema ante una falla,
                            todas las noches se hace una copia de seguridad de
                            la base de datos y de las fotos. Esas copias se
                            borran solas a los {DIAS_BACKUP} días, así que tus
                            datos pueden quedar en ellas hasta {DIAS_BACKUP}{' '}
                            días después de eliminar la cuenta. Solo se usan
                            para restaurar el sistema y nadie las consulta.
                        </p>
                    </Tarjeta>
                </Seccion>
            </main>

            <Pie />
        </div>
    );
}

function Seccion({
    titulo,
    children,
}: {
    titulo: string;
    children: ReactNode;
}) {
    return (
        <section className="mt-10">
            <h2 className="mb-4 font-display text-xl font-bold">{titulo}</h2>
            <div className="text-slate-700">{children}</div>
        </section>
    );
}

function Tarjeta({
    icono: Icono,
    titulo,
    children,
}: {
    icono: typeof Globe;
    titulo: string;
    children: ReactNode;
}) {
    return (
        <div className="rounded-2xl bg-white p-5 shadow-sm ring-1 ring-slate-200">
            <h3 className="mb-3 flex items-center gap-2 font-semibold text-marca-tinta">
                <Icono className="h-5 w-5 text-marca-azul" aria-hidden="true" />
                {titulo}
            </h3>
            <div className="text-sm leading-relaxed">{children}</div>
        </div>
    );
}

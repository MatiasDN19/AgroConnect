import CampoCodigo from '@/Components/Auth/CampoCodigo';
import GuestLayout from '@/Layouts/GuestLayout';
import { Head, router, useForm } from '@inertiajs/react';
import { CircleCheck, ShieldCheck } from 'lucide-react';
import { ReactNode, useEffect, useState } from 'react';

// Verificación en dos pasos del admin (KAN-314, backend en KAN-301).
// Después de ingresar con usuario y contraseña, a los admins les llega un
// código de 6 dígitos por mail y no pueden entrar al panel hasta ponerlo.
// Usa el mismo GuestLayout que el login y "Verificá tu email".

// El backend deja reenviar un código por minuto (throttle:1,1). El login
// recién mandó uno, así que la espera arranca corriendo.
const ESPERA_SEGUNDOS = 60;

// "matias@gmail.com" -> "m***@gmail.com": alcanza para reconocerlo sin
// mostrarlo entero en pantalla.
function enmascarar(email: string) {
    const [usuario, dominio] = email.split('@');
    if (!dominio) return email;
    return `${usuario.charAt(0)}***@${dominio}`;
}

export default function DosPasos({
    email,
    status,
}: {
    email: string;
    status?: string;
}) {
    const form = useForm({ codigo: '' });
    const reenvio = useForm({});
    const [espera, setEspera] = useState(ESPERA_SEGUNDOS);
    const [intentoFallido, setIntentoFallido] = useState(0);

    // Cuenta regresiva de a un segundo hasta llegar a 0.
    useEffect(() => {
        if (espera <= 0) return;
        const t = setTimeout(() => setEspera((s) => s - 1), 1000);
        return () => clearTimeout(t);
    }, [espera]);

    // Se envía solo al completar el sexto dígito.
    const verificar = (codigo: string) => {
        if (form.processing) return;
        form.transform(() => ({ codigo }));
        form.post(route('dos-pasos.store'), {
            preserveScroll: true,
            onError: () => setIntentoFallido((n) => n + 1),
        });
    };

    const reenviar = () => {
        reenvio.post(route('dos-pasos.reenviar'), {
            preserveScroll: true,
            onSuccess: () => {
                form.clearErrors();
                setEspera(ESPERA_SEGUNDOS);
            },
        });
    };

    // Cierra la sesión a medio entrar y vuelve al formulario de ingreso.
    const volver = () => {
        router.post(
            route('logout'),
            {},
            { onSuccess: () => router.visit(route('login')) },
        );
    };

    return (
        <>
            <Head title="Verificación en dos pasos" />

            <span className="flex h-14 w-14 items-center justify-center rounded-2xl bg-sky-50 text-marca-azul ring-1 ring-sky-100">
                <ShieldCheck className="h-7 w-7" aria-hidden="true" />
            </span>

            <h1 className="mt-4 font-display text-2xl font-extrabold tracking-tight">
                Verificá que sos vos
            </h1>
            <p className="mt-1 text-sm text-slate-500">
                Te mandamos un código de 6 dígitos a{' '}
                <strong className="font-semibold text-marca-tinta">
                    {enmascarar(email)}
                </strong>
                . Vence en 10 minutos.
            </p>
            <p className="mt-2 text-xs text-slate-400">
                Si no lo ves, fijate en la carpeta de spam o promociones.
            </p>

            {status === 'codigo-enviado' && (
                <div
                    role="status"
                    className="mt-4 flex gap-2 rounded-lg bg-green-50 p-3 text-sm font-medium text-green-800"
                >
                    <CircleCheck
                        className="mt-0.5 h-4 w-4 shrink-0"
                        aria-hidden="true"
                    />
                    Te mandamos un código nuevo. El anterior ya no sirve.
                </div>
            )}

            <div className="mt-6">
                <CampoCodigo
                    alCompletar={verificar}
                    error={form.errors.codigo}
                    deshabilitado={form.processing}
                    intentoFallido={intentoFallido}
                />
                <p
                    aria-live="polite"
                    className="mt-2 h-5 text-sm text-slate-500"
                >
                    {form.processing ? 'Verificando…' : ''}
                </p>
            </div>

            <div className="mt-4 space-y-3">
                <button
                    type="button"
                    onClick={reenviar}
                    disabled={reenvio.processing || espera > 0}
                    className="w-full rounded-xl bg-marca-tinta px-4 py-3 text-sm font-semibold text-white shadow-sm transition hover:bg-marca-azul-profundo focus:outline-none focus-visible:ring-2 focus-visible:ring-marca-azul focus-visible:ring-offset-2 disabled:opacity-60"
                >
                    {espera > 0
                        ? `Podés pedir otro código en ${espera} s`
                        : 'Reenviar código'}
                </button>

                <button
                    type="button"
                    onClick={volver}
                    className="w-full rounded-xl py-2 text-center text-sm font-medium text-slate-500 hover:text-marca-tinta hover:underline"
                >
                    Volver al inicio de sesión
                </button>
            </div>
        </>
    );
}

// Layout persistente, como el login: no se desmonta al llegar desde ahí.
DosPasos.layout = (page: ReactNode) => <GuestLayout>{page}</GuestLayout>;

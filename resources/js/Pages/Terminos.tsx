import Navegacion from '@/Components/Landing/Navegacion';
import Pie from '@/Components/Landing/Pie';
import { DESTINO_CONTENIDO } from '@/Components/SaltarAlContenido';
import { PageProps, User } from '@/types';
import { Head, usePage } from '@inertiajs/react';
import { useEffect } from 'react';

// Términos y condiciones y política de privacidad (KAN-244). El texto es el de
// docs/terminos-y-condiciones.md (KAN-243), que el servidor ya manda
// convertido a HTML: acá solo se le da el estilo de la landing.
// /privacidad redirige a /terminos#privacidad (el link para Google Play).

// Estilos para el HTML que viene del Markdown (títulos, listas, negritas,
// links), sin sumar el plugin de tipografía de Tailwind.
const ESTILOS_TEXTO = [
    'text-slate-700 leading-relaxed',
    '[&_h1]:font-display [&_h1]:text-3xl [&_h1]:font-extrabold [&_h1]:tracking-tight [&_h1]:text-marca-tinta sm:[&_h1]:text-4xl',
    '[&_h2]:mt-10 [&_h2]:scroll-mt-6 [&_h2]:font-display [&_h2]:text-xl [&_h2]:font-bold [&_h2]:text-marca-tinta',
    '[&_h3]:mt-6 [&_h3]:font-semibold [&_h3]:text-marca-tinta',
    '[&_p]:mt-3',
    '[&_ul]:mt-3 [&_ul]:list-disc [&_ul]:space-y-2 [&_ul]:ps-5',
    '[&_ol]:mt-3 [&_ol]:list-decimal [&_ol]:space-y-2 [&_ol]:ps-5',
    '[&_li_ul]:mt-2',
    '[&_strong]:font-semibold [&_strong]:text-marca-tinta',
    '[&_a]:font-medium [&_a]:text-marca-azul-profundo [&_a]:underline-offset-2 hover:[&_a]:underline',
    '[&_hr]:my-8 [&_hr]:border-slate-200',
    // El ancla de privacidad: que al saltar ahí no quede pegada arriba.
    '[&_#privacidad]:block [&_#privacidad]:scroll-mt-6',
].join(' ');

export default function Terminos({ contenido }: { contenido: string }) {
    const { auth } = usePage<PageProps>().props;
    const usuario = auth.user as User | null;

    // Inertia no salta solo a la sección cuando se llega con #privacidad
    // (la página se arma después de cargar): se lo pedimos al navegador.
    useEffect(() => {
        const id = window.location.hash.slice(1);
        if (id) document.getElementById(id)?.scrollIntoView();
    }, []);

    return (
        <div className="min-h-screen bg-marca-fondo text-marca-tinta">
            <Head title="Términos y condiciones" />

            <Navegacion usuario={usuario} />

            <main
                {...DESTINO_CONTENIDO}
                className="mx-auto max-w-3xl px-4 pb-20 pt-8 focus:outline-none sm:px-6"
            >
                <article
                    className={ESTILOS_TEXTO}
                    // El HTML sale de un archivo del repo, no de algo que
                    // escriban los usuarios.
                    dangerouslySetInnerHTML={{ __html: contenido }}
                />
            </main>

            <Pie />
        </div>
    );
}

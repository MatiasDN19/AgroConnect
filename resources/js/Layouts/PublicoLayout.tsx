import { LogoConNombre } from '@/Components/Landing/Navegacion';
import Pie from '@/Components/Landing/Pie';
import SaltarAlContenido, {
    DESTINO_CONTENIDO,
} from '@/Components/SaltarAlContenido';
import { Link } from '@inertiajs/react';
import { PropsWithChildren } from 'react';

// Para las páginas del marketplace que se pueden ver sin cuenta (KAN-321).
export default function PublicoLayout({ children }: PropsWithChildren) {
    return (
        <div className="flex min-h-screen flex-col overflow-x-clip bg-marca-fondo">
            <SaltarAlContenido />
            <header className="sticky top-0 z-40 border-b border-slate-200/80 bg-white/90 backdrop-blur-md">
                <div className="mx-auto flex h-16 max-w-7xl items-center justify-between gap-3 px-4 sm:px-6 lg:px-8">
                    <Link
                        href="/"
                        aria-label="AgroConnect, inicio"
                        className="origin-left scale-75 rounded-xl focus:outline-none focus-visible:ring-2 focus-visible:ring-marca-azul sm:scale-90"
                    >
                        <LogoConNombre />
                    </Link>
                    <div className="flex shrink-0 items-center gap-2">
                        <Link
                            href={route('register')}
                            className="hidden rounded-lg px-3 py-2 text-sm font-semibold text-marca-azul-profundo hover:bg-sky-50 focus:outline-none focus-visible:ring-2 focus-visible:ring-marca-azul sm:block"
                        >
                            Crear cuenta
                        </Link>
                        <Link
                            href={route('login')}
                            className="rounded-lg bg-marca-azul-profundo px-4 py-2 text-sm font-semibold text-white shadow-sm transition hover:bg-marca-azul focus:outline-none focus-visible:ring-2 focus-visible:ring-marca-azul focus-visible:ring-offset-2"
                        >
                            Ingresar
                        </Link>
                    </div>
                </div>
            </header>

            <main
                {...DESTINO_CONTENIDO}
                className="flex-1 scroll-mt-16 pb-16 focus:outline-none"
            >
                {children}
            </main>

            <Pie />
        </div>
    );
}

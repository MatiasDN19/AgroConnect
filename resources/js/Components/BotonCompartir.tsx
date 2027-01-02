import { avisar } from '@/Components/Avisos/avisos';
import { Share2 } from 'lucide-react';

// Compartir un link (KAN-321): en el celu abre el menú del teléfono (WhatsApp,
// etc.) y en la compu lo copia.
export default function BotonCompartir({
    titulo,
    url,
}: {
    titulo: string;
    url: string;
}) {
    const compartir = async () => {
        const esTactil = window.matchMedia('(pointer: coarse)').matches;

        if (esTactil && navigator.share) {
            // Si cierra el menú sin elegir, el navegador lo informa como error.
            await navigator.share({ title: titulo, url }).catch(() => {});
            return;
        }

        try {
            await navigator.clipboard.writeText(url);
            avisar(
                'exito',
                'Copiamos el link. Ya lo podés pegar donde quieras.',
            );
        } catch {
            avisar(
                'error',
                'No pudimos copiar el link. Copialo desde la barra del navegador.',
            );
        }
    };

    return (
        <button
            type="button"
            onClick={compartir}
            className="inline-flex items-center gap-2 rounded-full bg-white px-3.5 py-1.5 text-sm font-medium text-slate-600 ring-1 ring-slate-300 transition-colors duration-150 hover:bg-slate-50 focus:outline-none focus-visible:ring-2 focus-visible:ring-marca-azul active:scale-[0.97]"
        >
            <Share2 className="h-4 w-4 text-slate-500" aria-hidden="true" />
            Compartir
        </button>
    );
}

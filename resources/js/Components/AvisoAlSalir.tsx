import { BotonGuardar, BotonSecundario } from '@/Components/Formulario';
import Modal from '@/Components/Modal';
import { PendingVisit } from '@inertiajs/core';
import { router } from '@inertiajs/react';
import { useEffect, useRef, useState } from 'react';

// Pregunta antes de irse de un formulario con cambios sin guardar (KAN-320).
// - Links y buscador de AgroConnect, y cerrar sesión: este cartel.
// - Cerrar la pestaña, recargar o ir a otro sitio: el cartel del navegador, que
//   no deja cambiar el texto.
// El botón "atrás" no se puede frenar con Inertia.
export default function AvisoAlSalir({
    activo,
    titulo,
    texto,
    onDescartar,
}: {
    activo: boolean;
    titulo: string;
    texto: string;
    // Si hay borrador: suma un botón para salir sin dejarlo guardado.
    onDescartar?: () => void;
}) {
    const [visita, setVisita] = useState<PendingVisit | null>(null);
    // Ya confirmó: dejar pasar la visita que se repite.
    const confirmado = useRef(false);

    useEffect(() => {
        if (!activo) return;

        const alCerrar = (e: BeforeUnloadEvent) => e.preventDefault();
        window.addEventListener('beforeunload', alCerrar);

        const dejarDeEscuchar = router.on('before', (evento) => {
            if (confirmado.current) return;
            const nueva = evento.detail.visit;
            // Enviar el formulario no es irse; cerrar sesión sí.
            const seVa =
                nueva.method === 'get' ||
                nueva.url.pathname.endsWith('/logout');
            // Las de fondo (precargas, alertas) no cambian de página. Un link a esta
            // misma página sí cuenta: la arranca de cero.
            const deFondo =
                nueva.prefetch || nueva.async || nueva.only.length > 0;
            if (!seVa || deFondo) return;

            setVisita(nueva);
            return false;
        });

        return () => {
            window.removeEventListener('beforeunload', alCerrar);
            dejarDeEscuchar();
        };
    }, [activo]);

    const salir = () => {
        if (!visita) return;
        const { url, method, data } = visita;
        setVisita(null);
        confirmado.current = true;
        router.visit(url, {
            method,
            data,
            // Si la visita falla y se queda acá, vuelve a preguntar.
            onFinish: () => (confirmado.current = false),
        });
    };

    return (
        <Modal
            show={visita !== null}
            maxWidth="md"
            onClose={() => setVisita(null)}
        >
            <div className="p-6">
                <h2 className="font-display text-lg font-bold text-marca-tinta">
                    {titulo}
                </h2>
                <p className="mt-1 text-sm text-slate-600">{texto}</p>
                <div className="mt-6 flex flex-wrap justify-end gap-3">
                    {onDescartar && (
                        <BotonSecundario
                            peligro
                            onClick={() => {
                                onDescartar();
                                salir();
                            }}
                        >
                            Descartar y salir
                        </BotonSecundario>
                    )}
                    <BotonSecundario onClick={salir}>Salir</BotonSecundario>
                    <BotonGuardar type="button" onClick={() => setVisita(null)}>
                        Seguir acá
                    </BotonGuardar>
                </div>
            </div>
        </Modal>
    );
}

import InputError from '@/Components/InputError';
import {
    ClipboardEvent,
    KeyboardEvent,
    useEffect,
    useRef,
    useState,
} from 'react';

// Código de verificación del admin (KAN-314): un casillero por dígito.
// - Al escribir avanza solo al siguiente; con Backspace vuelve al anterior.
// - Se puede pegar el código entero, y en el celu el teclado lo sugiere
//   desde el mail (autoComplete="one-time-code").
// - Cuando están los 6 dígitos avisa con alCompletar, así se envía solo.
// - Cada casillero guarda su dígito: borrar uno del medio no corre los demás.
// - "intentoFallido" sube con cada código incorrecto: se vacían los
//   casilleros y tiemblan una vez (salvo con "reducir movimiento", ver
//   .temblar en app.css).

const LARGO = 6;
const VACIO = Array<string>(LARGO).fill('');

type Props = {
    alCompletar: (codigo: string) => void;
    error?: string;
    deshabilitado?: boolean;
    intentoFallido: number;
};

export default function CampoCodigo({
    alCompletar,
    error,
    deshabilitado,
    intentoFallido,
}: Props) {
    const casilleros = useRef<(HTMLInputElement | null)[]>([]);
    const [digitos, setDigitos] = useState<string[]>(VACIO);
    const [temblando, setTemblando] = useState(false);

    const enfocar = (i: number) =>
        casilleros.current[Math.max(0, Math.min(i, LARGO - 1))]?.focus();

    // Al abrir la pantalla, el cursor arranca en el primer casillero.
    useEffect(() => enfocar(0), []);

    // Código incorrecto: vacía, tiembla y vuelve al primer casillero.
    useEffect(() => {
        if (intentoFallido === 0) return;
        setDigitos(VACIO);
        setTemblando(true);
        enfocar(0);
    }, [intentoFallido]);

    const actualizar = (lista: string[]) => {
        setDigitos(lista);
        if (lista.every((d) => d !== '')) alCompletar(lista.join(''));
    };

    // Pone los dígitos desde el casillero "desde" en adelante. Sirve para un
    // dígito tipeado, para un código pegado y para el autocompletado del celu.
    const escribir = (desde: number, texto: string) => {
        if (deshabilitado) return;
        const nuevos = texto.replace(/\D/g, '').slice(0, LARGO - desde);
        if (nuevos === '') return;

        const lista = [...digitos];
        nuevos.split('').forEach((d, j) => (lista[desde + j] = d));
        enfocar(desde + nuevos.length);
        actualizar(lista);
    };

    const borrar = (i: number) => {
        const lista = [...digitos];
        lista[i] = '';
        setDigitos(lista);
    };

    const teclas = (i: number, e: KeyboardEvent<HTMLInputElement>) => {
        if (e.key === 'Backspace') {
            if (deshabilitado) return;
            e.preventDefault();
            if (digitos[i]) {
                borrar(i);
            } else if (i > 0) {
                borrar(i - 1);
                enfocar(i - 1);
            }
        } else if (e.key === 'ArrowLeft') {
            e.preventDefault();
            enfocar(i - 1);
        } else if (e.key === 'ArrowRight') {
            e.preventDefault();
            enfocar(i + 1);
        }
    };

    const pegar = (i: number, e: ClipboardEvent<HTMLInputElement>) => {
        e.preventDefault();
        escribir(i, e.clipboardData.getData('text'));
    };

    return (
        <div>
            <div
                role="group"
                aria-label="Código de verificación de 6 dígitos"
                aria-describedby={error ? 'codigo-error' : undefined}
                className={`flex justify-between gap-2 ${temblando ? 'temblar' : ''}`}
                onAnimationEnd={() => setTemblando(false)}
            >
                {digitos.map((d, i) => (
                    <input
                        key={i}
                        ref={(el) => {
                            casilleros.current[i] = el;
                        }}
                        type="text"
                        inputMode="numeric"
                        pattern="[0-9]*"
                        // El celu sugiere el código del mail solo en el primero;
                        // al elegirlo llega entero y escribir() lo reparte.
                        autoComplete={i === 0 ? 'one-time-code' : 'off'}
                        aria-label={`Dígito ${i + 1} de ${LARGO}`}
                        aria-invalid={error ? true : undefined}
                        value={d}
                        // Solo lectura (no disabled) mientras se envía: así,
                        // si el código falla, se puede volver a enfocar.
                        readOnly={deshabilitado}
                        onChange={(e) => escribir(i, e.target.value)}
                        onKeyDown={(e) => teclas(i, e)}
                        onPaste={(e) => pegar(i, e)}
                        onFocus={(e) => e.target.select()}
                        className={`h-14 w-full min-w-0 rounded-xl border bg-slate-100 text-center font-display text-2xl font-extrabold text-marca-tinta transition-[border-color,background-color,box-shadow] duration-150 focus:bg-white focus:ring-1 motion-reduce:transition-none ${deshabilitado ? 'opacity-60' : ''} ${
                            error
                                ? 'border-red-500 focus:border-red-600 focus:ring-red-600'
                                : 'border-transparent focus:border-marca-azul focus:ring-marca-azul'
                        }`}
                    />
                ))}
            </div>

            <InputError
                id="codigo-error"
                role="alert"
                message={error}
                className="mt-2"
            />
        </div>
    );
}

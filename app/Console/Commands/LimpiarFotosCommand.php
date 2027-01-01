<?php

namespace App\Console\Commands;

use App\Services\LimpiadorFotos;
use Illuminate\Console\Command;
use Illuminate\Support\Facades\Storage;

/**
 * Limpia las fotos subidas antes de que el servidor les quitara la ubicación. Incluye las
 * de publicaciones eliminadas, que se conservan. Se puede correr más de una vez: las que
 * ya están limpias no se tocan.
 */
class LimpiarFotosCommand extends Command
{
    protected $signature = 'agroconnect:limpiar-fotos {--simular : Muestra cuántas cambiaría, sin modificar nada}';

    protected $description = 'Quita la ubicación y otros datos ocultos de las fotos ya publicadas';

    public function handle(): int
    {
        $disco = Storage::disk('public');
        $simular = (bool) $this->option('simular');
        $cambiadas = 0;
        $fallidas = 0;
        $rutas = $disco->allFiles('publicaciones');

        foreach ($rutas as $ruta) {
            $original = $disco->get($ruta);
            if ($original === null) {
                $this->error("No se pudo leer: {$ruta}");
                $fallidas++;

                continue;
            }

            $limpia = LimpiadorFotos::limpiar($original);
            if ($limpia === $original) {
                continue;
            }

            // Se escribe aparte y se reemplaza al final: si se corta, la foto no queda a medias.
            if (! $simular && ! ($disco->put("{$ruta}.nueva", $limpia) && $disco->move("{$ruta}.nueva", $ruta))) {
                $this->error("No se pudo guardar: {$ruta}");
                $fallidas++;

                continue;
            }
            $cambiadas++;
        }

        $this->info(sprintf('Fotos revisadas: %d. %s: %d.', count($rutas), $simular ? 'Con datos para quitar' : 'Limpiadas', $cambiadas));

        return $fallidas === 0 ? self::SUCCESS : self::FAILURE;
    }
}

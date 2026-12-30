# Backups y restauración — AgroConnect

Cómo se guardan las copias de seguridad de AgroConnect y cómo recuperar la web a partir de ellas.

Los comandos se corren en el servidor, por SSH, con un usuario que tenga `sudo`. Cuando aparece `Enter password:`, se pide la contraseña del usuario `root` **de MySQL**, que no es la del servidor.

> **Este documento no lleva contraseñas, claves ni datos de acceso.** Van en un gestor de contraseñas.

---

## 1. Qué se guarda y dónde

| Hora | Qué pasa | Dónde queda | Cuánto se conserva |
|---|---|---|---|
| 3:30 | Copia de la base de datos y de las fotos | Servidor, en `/var/backups/agroconnect` | 14 días |
| 3:45 | Esas copias se cifran y se suben | Google Drive de AgroConnect, carpeta `backups` | 14 días |

Cada noche se generan dos archivos:

- `db-AAAA-MM-DD_HHMM.sql.gz`: la base de datos.
- `fotos-AAAA-MM-DD_HHMM.tar.gz`: las fotos subidas por los usuarios.

En Drive tienen además la terminación `.bin` y **no se pueden abrir directamente**, porque están cifrados.

Los 14 días no son casuales: es el plazo que prometen los términos (punto 5.2.1) y la página de eliminar cuenta. Por eso Drive borra las copias sin pasar por la papelera. Si se cambia el plazo, hay que cambiarlo en los tres lugares.

**No entran en el backup:**

- **El archivo `.env`**, con la configuración y las contraseñas de la web. Hay que guardar una copia en el gestor de contraseñas y actualizarla cuando cambie.
- **El código**, que está en el repositorio de GitHub.

## 2. Qué hay que tener guardado

| Dato | Para qué sirve | Si se pierde |
|---|---|---|
| Clave 1 (`password`) y clave 2 (`password2`) del cifrado | Abrir los backups de Drive | **Los backups de Drive no se pueden recuperar** si tampoco está el servidor |
| Cuenta de Google de AgroConnect | Entrar al Drive | No se llega a las copias externas |
| ID y secreto de cliente de Google | Conectar el servidor con Drive | Se crean otros, pero rclone no ve lo que subió con los anteriores |
| Contraseña de `root` de MySQL | Restaurar la base | Hay que restablecerla en el servidor |
| Archivo `.env` de producción | Configurar un servidor nuevo | Hay que rearmarlo a mano |

Las claves del cifrado no se guardan en el mismo Drive que los backups.

## 3. Control de rutina

Una vez por semana conviene mirar que la subida siga funcionando, porque **si falla no avisa a nadie**:

```bash
sudo tail -n 5 /var/log/agroconnect-subir-backups.log
```

La última línea tiene que decir `subida a Drive OK` con la fecha del día. También se puede entrar a Drive y ver que estén los dos archivos de hoy.

Para correr todo a mano:

```bash
sudo /usr/local/bin/agroconnect-backup
sudo /usr/local/bin/agroconnect-subir-backups
```

## 4. Probar un backup sin tocar la web

Se carga en una base aparte. Conviene hacerlo cada tanto: un backup que nunca se probó puede no servir. Se probó así, con éxito, el 29/12/2026.

**1.** Elegir la fecha. Este comando muestra lo que hay en Drive:

```bash
sudo rclone lsl agroconnect-cifrado:
```

**2.** Guardar la fecha y la hora del backup elegido, tal como figuran en el nombre. Los pasos que siguen usan ese dato, así que van en la misma ventana:

```bash
FECHA=2026-12-29_0330
```

**3.** Bajar los dos archivos. Quedan ya descifrados:

```bash
sudo rclone copy agroconnect-cifrado: /root/restauracion --include "*$FECHA*" -v
```

**4.** Cargar la base en una base de prueba:

```bash
sudo mysql -p -e "CREATE DATABASE agroconnect_prueba"
sudo zcat "/root/restauracion/db-$FECHA.sql.gz" | sudo mysql -p agroconnect_prueba
```

**5.** Comprobar que haya datos:

```bash
sudo mysql -p -e "SELECT (SELECT COUNT(*) FROM agroconnect_prueba.users) usuarios, (SELECT COUNT(*) FROM agroconnect_prueba.publicaciones) publicaciones, (SELECT COUNT(*) FROM agroconnect_prueba.publicacion_fotos) fotos"
```

**6.** Borrar la prueba, porque contiene datos personales:

```bash
sudo mysql -p -e "DROP DATABASE agroconnect_prueba"
sudo rm -r /root/restauracion
```

## 5. Restaurar la web en el mismo servidor

Para cuando el servidor anda pero se perdieron o dañaron los datos.

> ⚠️ **Esto reemplaza los datos actuales.** Lo que se haya cargado después del backup elegido desaparece de la web.

**1.** Seguir los pasos 1 a 5 de la sección 4, para confirmar que el backup elegido sirve. No borrar todavía `/root/restauracion`.

**2.** Poner la web en mantenimiento:

```bash
cd /var/www/agroconnect && php artisan down
```

**3.** Guardar el estado actual, aunque esté dañado, por si hay que volver atrás. **Si este paso falla, no seguir:**

```bash
sudo /usr/local/bin/agroconnect-backup
```

**4.** Reemplazar la base:

```bash
sudo mysql -p -e "DROP DATABASE agroconnect; CREATE DATABASE agroconnect"
sudo zcat "/root/restauracion/db-$FECHA.sql.gz" | sudo mysql -p agroconnect
```

**5.** Reemplazar las fotos. Las actuales quedan aparte, en `public-anterior`:

```bash
sudo mv /var/www/agroconnect/storage/app/public /var/www/agroconnect/storage/app/public-anterior
sudo tar -xzf "/root/restauracion/fotos-$FECHA.tar.gz" -C /var/www/agroconnect/storage/app
```

**6.** Aplicar los cambios de estructura posteriores al backup, si los hubo, y volver a abrir la web:

```bash
php artisan migrate --force
php artisan up
php artisan queue:restart
```

**7.** Entrar a la web y revisar: iniciar sesión, abrir una publicación y ver que carguen las fotos.

**8.** Cuando esté todo bien, limpiar:

```bash
sudo mysql -p -e "DROP DATABASE IF EXISTS agroconnect_prueba"
sudo rm -r /root/restauracion /var/www/agroconnect/storage/app/public-anterior
```

## 6. Restaurar en un servidor nuevo

Para cuando se perdió el servidor. Conviene que lo haga alguien con experiencia en servidores Linux. **Este recorrido completo todavía no se probó.**

**1.** Preparar un Ubuntu con PHP 8.3 o superior, Composer, Node.js 22 o superior, MySQL 8, un servidor web y `rclone`.

**2.** Clonar la rama `main` del repositorio en `/var/www/agroconnect` y copiar ahí el `.env` guardado. Si se perdió, se arma a partir de `.env.example`, con `APP_ENV=production` y `APP_DEBUG=false`, y se genera una clave nueva con `php artisan key:generate`.

**3.** Crear en MySQL la base `agroconnect` y el usuario que indica el `.env`, con permisos sobre esa base.

**4.** Desde un navegador, entrar al Drive de AgroConnect y descargar los dos archivos `.bin` de la fecha elegida. Copiarlos al servidor, en `/root/cifrados`.

**5.** Crear la conexión que los descifra, con `sudo rclone config`. Así no hace falta conectar Drive todavía:

| Pregunta | Respuesta |
|---|---|
| Opción inicial | `n` |
| `name` | `descifrar` |
| `Storage` | `crypt` |
| `remote` | `/root/cifrados` |
| `filename_encryption` | `off` |
| `directory_name_encryption` | `false` |
| Password | `y`, y la clave 1 |
| Password2 | `y`, y la clave 2 |
| `Edit advanced config?` | `n` |

**6.** Descifrar los archivos y cargarlos, con la fecha que corresponda:

```bash
FECHA=2026-12-29_0330
sudo rclone copy descifrar: /root/restauracion -v
sudo zcat "/root/restauracion/db-$FECHA.sql.gz" | sudo mysql -p agroconnect
sudo tar -xzf "/root/restauracion/fotos-$FECHA.tar.gz" -C /var/www/agroconnect/storage/app
```

**7.** Instalar y compilar la aplicación:

```bash
cd /var/www/agroconnect
composer install --no-dev --optimize-autoloader
npm ci
npm run build
php artisan migrate --force
php artisan storage:link
php artisan optimize
```

**8.** Dar permiso de escritura sobre `storage` y `bootstrap/cache` al usuario del servidor web (normalmente `www-data`).

**9.** Configurar el servidor web, el proceso que atiende la cola (`php artisan queue:work`), el dominio y el certificado HTTPS.

**10.** Volver a armar los backups (sección 7) y borrar `/root/cifrados` y `/root/restauracion`.

## 7. Configurar la subida a Drive

La hace [`scripts/subir-backups.sh`](../scripts/subir-backups.sh). Necesita dos conexiones de rclone, creadas con `sudo rclone config`:

- `agroconnect-drive`, de tipo `drive`, con el ID y el secreto de cliente propios y el permiso `drive.file`.
- `agroconnect-cifrado`, de tipo `crypt`, sobre `agroconnect-drive:backups`, con `filename_encryption` en `off`, `directory_name_encryption` en `false` y las claves 1 y 2.

En Google Cloud, la aplicación tiene que estar **En producción**. En modo de prueba, el permiso vence a los 7 días y la subida deja de funcionar.

Para instalar el script y programarlo:

```bash
sudo install -m 755 scripts/subir-backups.sh /usr/local/bin/agroconnect-subir-backups
echo '45 3 * * * root /usr/local/bin/agroconnect-subir-backups >> /var/log/agroconnect-subir-backups.log 2>&1' | sudo tee /etc/cron.d/agroconnect-subir-backups
```

El deploy **no** actualiza esa copia: si cambia el script, hay que repetir el `install`.

## 8. Si algo falla

| Mensaje | Qué significa | Qué hacer |
|---|---|---|
| `No hay backup de 'db'` (o `'fotos'`) `de las últimas 26 horas` | El backup de las 3:30 no salió | Correr `sudo /usr/local/bin/agroconnect-backup` y ver el error |
| `El backup ... está dañado` | El archivo quedó incompleto, por ejemplo por falta de espacio | Mirar el espacio con `df -h` y generar otro |
| `bad password?` al leer desde Drive | Las claves del cifrado no son las correctas | Revisar las claves 1 y 2, y que no estén invertidas |
| Error de `token` o `invalid_grant` | Google retiró el permiso | Volver a autorizar con `sudo rclone config reconnect agroconnect-drive:` |

Cuando falla uno de los dos primeros chequeos, el script **no sube ni borra nada**: las copias que ya están en Drive se conservan.

## 9. Entrega al Consorcio

- [ ] Entregar los datos de la sección 2 por un medio seguro, no por mail ni WhatsApp.
- [ ] Cambiar la contraseña de la cuenta de Google y sus datos de recuperación, y activar la verificación en dos pasos.
- [ ] Cambiar las contraseñas de acceso al servidor y quitar las llaves SSH del equipo de desarrollo.
- [ ] Al día siguiente, comprobar que la subida a Drive siga funcionando (sección 3).
- [ ] Hacer juntos una prueba de restauración (sección 4).

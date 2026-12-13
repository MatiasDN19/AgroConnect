# Contrato de la API REST — AgroConnect

Documentación técnica del contrato de la API REST expuesta en [`routes/api.php`](../routes/api.php) para la aplicación móvil en Flutter ([`mobile/`](../mobile/)).

---

## 1. Convenciones generales

- **Prefijo base:** `/api` (ej. `http://localhost/api` o `http://10.0.2.2/api` desde el emulador Android).
- **Cabeceras requeridas en todas las peticiones:**
  - `Accept: application/json`
  - `Content-Type: application/json` (o `multipart/form-data` al subir fotos de publicaciones).
  - `Authorization: Bearer <token>` en todas las rutas protegidas por `auth:sanctum`.
- **Autenticación:** tokens personales de **Laravel Sanctum** (`token_name = "mobile"`).
  - Expiración por defecto (`config/sanctum.php`): **30 días** (`43200` minutos, configurable con `SANCTUM_EXPIRATION`).
- **Middleware global en rutas `/api/*`:**
  - `CabecerasSeguridad` (cabeceras HTTP de seguridad).
  - `AsegurarCuentaHabilitada`: si el usuario autenticado fue inhabilitado por un administrador (`inhabilitado = true`), revoca su token actual y responde `403 Forbidden` con `code: "cuenta_inhabilitada"`.

---

## 2. Códigos de error y respuestas uniformes

| HTTP | `code` | Cuándo ocurre | Ejemplo de cuerpo |
|---|---|---|---|
| `401` | `no_autenticado` | Falta el header `Authorization: Bearer`, el token no existe, fue revocado o expiró. | `{"message": "Tu sesión venció o no iniciaste sesión.", "code": "no_autenticado"}` |
| `401` | `token_social_invalido` | El token nativo de Google/Facebook es inválido, expiró, no tiene email verificado o la audiencia (`aud`) no coincide. | `{"message": "El token de Google es inválido o venció.", "code": "token_social_invalido"}` |
| `403` | `cuenta_inhabilitada` | El usuario autenticado (o que intenta ingresar por red social) tiene la cuenta inhabilitada. | `{"message": "Tu cuenta fue inhabilitada.", "code": "cuenta_inhabilitada"}` |
| `403` | `rol_ya_asignado` | El usuario intenta llamar a `POST /api/auth/rol` cuando `rol_pendiente` ya es `false`. | `{"message": "Tu cuenta ya tiene un rol asignado.", "code": "rol_ya_asignado"}` |
| `403` | `ultimo_administrador` | El usuario intenta eliminar su cuenta por `DELETE /api/user` pero es el único administrador activo. | `{"message": "No podés eliminar tu cuenta porque sos el único administrador activo de la plataforma.", "code": "ultimo_administrador"}` |
| `403` | *(sin `code`)* | Falla una Policy o Gate (ej. un comprador intenta crear una publicación o editar una ajena). | `{"message": "This action is unauthorized."}` |
| `404` | *(sin `code`)* | Recurso inexistente, publicación bloqueada vista por un tercero, o perfil público de un usuario que no es productor activo. | `{"message": "No query results for model ..."}` |
| `409` | `email_no_verificado` | El usuario autenticado no verificó su correo (`email_verified_at == null`) e intenta acceder a una ruta con middleware `verified`. | `{"message": "Tu correo electrónico no está verificado.", "code": "email_no_verificado"}` |
| `422` | *(validación)* | Error de validación en Form Request o regla de negocio. | `{"message": "...", "errors": {"campo": ["Mensaje en español."]}}` |
| `429` | `demasiados_intentos` | Se superó el límite del rate limiter de la ruta. Incluye header `Retry-After`. | `{"message": "Demasiados intentos. Probá de nuevo en 60 segundos.", "code": "demasiados_intentos"}` |

### Rate Limiters configurados (`AppServiceProvider`)

| Nombre | Límite | Clave | Rutas donde aplica |
|---|---|---|---|
| `api-login` | 5 req / min | `lower(email)\|ip` | `POST /api/login` |
| `api-register` | 5 req / min | `ip` | `POST /api/register` |
| `api-social` | 10 req / min | `ip` | `POST /api/auth/{proveedor}` |
| `api-recuperar-contrasena` | 5 req / min | `lower(email)\|ip` | `POST /api/contrasena/olvide` |
| `envios` | 10 req / min | `user:{id}` o `ip` | Crear reseña, denuncia o solicitud de compra |
| `throttle:5,1` | 5 req / min | usuario / IP | `DELETE /api/user` |
| `throttle:1,1` | 1 req / min | usuario / IP | `POST /api/email/reenviar-verificacion` |
| `throttle:6,1` | 6 req / min | usuario / IP | `POST /api/email/verification-notification` |

---

## 3. Esquemas de Recursos JSON (`app/Http/Resources/`)

### 3.1 `UsuarioResource`
```json
{
  "id": 1,
  "name": "Juan Pérez",
  "email": "juan@agroconnect.test",
  "rol": "productor",
  "telefono": "3718123456",
  "lat": -25.2458,
  "lng": -57.7345,
  "localidad": "Laguna Naineck",
  "notificar_por_mail": true,
  "numero_socio": "SOC-104",
  "socio_validado": true,
  "email_verified_at": "2026-11-10T14:20:00.000000Z"
}
```
- `rol`: `"productor"` | `"comprador"` | `"admin"`.

### 3.2 `CategoriaResource`
```json
{
  "id": 2,
  "nombre": "Frutas",
  "descripcion": "Frutas frescas de estación",
  "publicaciones_count": 8,
  "created_at": "2026-11-01T12:00:00.000000Z",
  "updated_at": "2026-11-01T12:00:00.000000Z"
}
```
- `publicaciones_count` se incluye cuando la consulta cuenta las publicaciones activas (`GET /api/categorias`, `GET /api/publicaciones`).

### 3.3 `PublicacionResource`
```json
{
  "id": 15,
  "usuario_id": 1,
  "categoria_id": 2,
  "titulo": "Banana de primera",
  "descripcion": "Cacho seleccionado de Laguna Naineck",
  "precio": "1200.00",
  "unidad": "kg",
  "stock": 50,
  "estado": "activa",
  "motivo_bloqueo": "Solo presente cuando estado == 'bloqueada' y consulta el dueño",
  "distancia": 4.25,
  "distancia_km": 4.3,
  "es_favorito": true,
  "mi_solicitud": {
    "estado": "pendiente",
    "created_at": "2026-11-19T11:00:00.000000Z"
  },
  "mi_denuncia": null,
  "puntuacion_promedio": 4.5,
  "usuario": {
    "id": 1,
    "name": "Juan Pérez",
    "telefono": "3718123456",
    "localidad": "Laguna Naineck",
    "socio_validado": true
  },
  "categoria": {
    "id": 2,
    "nombre": "Frutas",
    "descripcion": null,
    "created_at": null,
    "updated_at": null
  },
  "fotos": [
    {
      "id": 10,
      "ruta": "publicaciones/15/abc.jpg",
      "url": "http://localhost/storage/publicaciones/15/abc.jpg",
      "orden": 0
    }
  ],
  "resenas": [],
  "created_at": "2026-11-15T10:00:00.000000Z",
  "updated_at": "2026-11-15T10:00:00.000000Z"
}
```
- `estado`: `"activa"` | `"pausada"` | `"vendida"` | `"bloqueada"`.
- Campos condicionales:
  - `motivo_bloqueo`: solo aparece si `estado === "bloqueada"` y el usuario autenticado es el dueño.
  - `distancia`: aparece en `GET /api/publicaciones` cuando se envían `?lat=&lng=`.
  - `distancia_km`: aparece en `GET /api/publicaciones/{publicacion}` cuando tanto el usuario autenticado como el productor tienen `lat` y `lng` cargados.
  - `es_favorito`: aparece en el detalle `GET /api/publicaciones/{publicacion}` y en `GET /api/favoritos`.
  - `mi_solicitud`: solo aparece en el detalle `GET /api/publicaciones/{publicacion}`; devuelve `{ "estado", "created_at" }` de la última solicitud de compra (`latest()->latest('id')`) del usuario autenticado sobre esa publicación, o `null` si no realizó ninguna.
  - `mi_denuncia`: solo aparece en el detalle `GET /api/publicaciones/{publicacion}`; devuelve `{ "estado", "created_at" }` de la denuncia del usuario autenticado sobre esa publicación, o `null` si no la denunció.
  - `resenas`: se carga en el detalle `GET /api/publicaciones/{publicacion}`.

### 3.4 `ResenaResource`
```json
{
  "id": 7,
  "usuario_id": 4,
  "publicacion_id": 15,
  "puntuacion": 5,
  "comentario": "Excelente calidad y entrega puntual.",
  "compra_verificada": true,
  "usuario": {
    "id": 4,
    "name": "María Gómez"
  },
  "created_at": "2026-11-18T15:30:00.000000Z",
  "updated_at": "2026-11-18T15:30:00.000000Z"
}
```

### 3.5 `DenunciaResource`
```json
{
  "id": 3,
  "usuario_id": 4,
  "publicacion_id": 15,
  "motivo": "Precio engañoso",
  "descripcion": "El precio publicado no coincide con el real.",
  "estado": "pendiente",
  "created_at": "2026-11-18T16:00:00.000000Z",
  "updated_at": "2026-11-18T16:00:00.000000Z"
}
```

### 3.6 `SolicitudCompraResource`
```json
{
  "id": 9,
  "publicacion_id": 15,
  "usuario_id": 4,
  "cantidad": 3,
  "mensaje": "Paso a retirar mañana por la mañana.",
  "estado": "aceptada",
  "created_at": "2026-11-19T11:00:00.000000Z",
  "updated_at": "2026-11-19T12:00:00.000000Z",
  "publicacion": {
    "id": 15,
    "titulo": "Banana de primera",
    "precio": "1200.00",
    "unidad": "kg",
    "portada": "http://localhost/storage/publicaciones/15/abc.jpg",
    "fotos": []
  },
  "comprador": {
    "id": 4,
    "name": "María Gómez",
    "email": "maria@example.com",
    "telefono": "3704111222"
  },
  "productor": {
    "id": 1,
    "name": "Juan Pérez",
    "socio_validado": true,
    "telefono": "3718123456"
  }
}
```
- `estado`: `"pendiente"` | `"aceptada"` | `"rechazada"` | `"cancelada"`.
- **Regla de privacidad de datos de contacto:**
  - En `comprador`: `email` y `telefono` **solo se incluyen cuando `estado === "aceptada"`**.
  - En `productor` (solo incluido cuando consulta el comprador dueño de la solicitud): `telefono` **solo se incluye cuando `estado === "aceptada"`**.

### 3.7 `AlertaResource`
```json
{
  "id": 22,
  "usuario_id": 1,
  "publicacion_id": 15,
  "tipo": "nueva_solicitud_compra",
  "mensaje": "Recibiste una solicitud de compra por 'Banana de primera'.",
  "leida": false,
  "created_at": "2026-11-19T11:00:00.000000Z",
  "updated_at": "2026-11-19T11:00:00.000000Z"
}
```
- Valores de `tipo`: `"nueva_resena"`, `"nueva_solicitud_compra"`, `"solicitud_compra_aceptada"`, `"solicitud_compra_rechazada"`, `"solicitud_compra_cancelada"`, `"nuevo_stock"`, `"publicacion_bloqueada"`, etc.

---

## 4. Resumen de los 43 Endpoints

| # | Método | Ruta | Auth | Extra Middleware | Descripción |
|---|---|---|---|---|---|
| 1 | `POST` | `/api/register` | Público | `throttle:api-register` | Registrar cuenta nueva |
| 2 | `POST` | `/api/login` | Público | `throttle:api-login` | Iniciar sesión con email y contraseña |
| 3 | `POST` | `/api/auth/{proveedor}` | Público | `throttle:api-social` | Ingresar/registrarse con `google` o `facebook` |
| 4 | `POST` | `/api/contrasena/olvide` | Público | `throttle:api-recuperar-contrasena` | Enviar mail de restablecimiento de contraseña |
| 5 | `GET` | `/api/categorias` | Público | — | Listar categorías con conteo de publicaciones activas |
| 6 | `GET` | `/api/plan-nutrir/demanda` | Público | — | Demanda mensual vigente del Plan Nutrir |
| 7 | `POST` | `/api/logout` | `auth:sanctum` | — | Cerrar sesión (revoca el token actual) |
| 8 | `POST` | `/api/auth/rol` | `auth:sanctum` | — | Elegir rol tras primer ingreso con red social |
| 9 | `POST` | `/api/email/reenviar-verificacion` | `auth:sanctum` | `throttle:1,1` | Reenviar correo de verificación de email |
| 10 | `POST` | `/api/email/verification-notification` | `auth:sanctum` | `throttle:6,1` | Reenviar correo de verificación (alias Breeze) |
| 11 | `PUT` | `/api/contrasena` | `auth:sanctum` | — | Cambiar contraseña (revoca otros tokens) |
| 12 | `GET` | `/api/user` | `auth:sanctum` | — | Obtener usuario autenticado (objeto plano) |
| 13 | `DELETE` | `/api/user` | `auth:sanctum` | `throttle:5,1` | Eliminar cuenta definitivamente y revocar tokens |
| 14 | `GET` | `/api/perfil` | `auth:sanctum` | — | Obtener perfil del usuario autenticado (`data`) |
| 15 | `PATCH` | `/api/perfil` | `auth:sanctum` | — | Actualizar perfil, ubicación y preferencias |
| 16 | `PATCH` | `/api/perfil/socio` | `auth:sanctum` | — | Solicitar validación de número de socio |
| 17 | `GET` | `/api/publicaciones` | `auth:sanctum` | — | Listar publicaciones activas (filtros, cercanía, paginación) |
| 18 | `GET` | `/api/publicaciones/sugeridas` | `auth:sanctum` | — | Listar publicaciones sugeridas para el usuario |
| 19 | `GET` | `/api/publicaciones/mapa` | `auth:sanctum` | — | Listar publicaciones activas georreferenciadas |
| 20 | `GET` | `/api/publicaciones/{publicacion}` | `auth:sanctum` | — | Detalle completo de una publicación |
| 21 | `GET` | `/api/mis-publicaciones` | `auth:sanctum` | `can:create,Publicacion` | Publicaciones del productor autenticado + resumen |
| 22 | `GET` | `/api/categorias/{categoria}/precio-sugerido` | `auth:sanctum` | — | Estadísticas de precio y referencias del Consorcio |
| 23 | `GET` | `/api/productores/{usuario}` | `auth:sanctum` | — | Perfil público de un productor y sus publicaciones |
| 24 | `POST` | `/api/publicaciones` | `auth:sanctum` | `verified` | Crear una publicación (soporta fotos multipart) |
| 25 | `PUT` | `/api/publicaciones/{publicacion}` | `auth:sanctum` | `verified` | Editar publicación y gestionar sus fotos |
| 26 | `PATCH` | `/api/publicaciones/{publicacion}/estado` | `auth:sanctum` | `verified` | Cambiar estado (`activa`, `pausada`, `vendida`) |
| 27 | `GET` | `/api/favoritos` | `auth:sanctum` | — | Listar publicaciones favoritas del usuario |
| 28 | `POST` | `/api/publicaciones/{publicacion}/favorito` | `auth:sanctum` | — | Marcar publicación como favorita (idempotente) |
| 29 | `DELETE` | `/api/publicaciones/{publicacion}/favorito` | `auth:sanctum` | — | Quitar publicación de favoritos (idempotente) |
| 30 | `GET` | `/api/publicaciones/{publicacion}/resenas` | `auth:sanctum` | — | Listar reseñas de una publicación |
| 31 | `POST` | `/api/publicaciones/{publicacion}/resenas` | `auth:sanctum` | `verified`, `throttle:envios` | Crear reseña en una publicación |
| 32 | `POST` | `/api/denuncias` | `auth:sanctum` | `verified`, `throttle:envios` | Denunciar una publicación enviando `publicacion_id` |
| 33 | `POST` | `/api/publicaciones/{publicacion}/denuncias` | `auth:sanctum` | `verified`, `throttle:envios` | Denunciar la publicación indicada en la URL |
| 34 | `POST` | `/api/publicaciones/{publicacion}/solicitudes-compra` | `auth:sanctum` | `verified`, `throttle:envios` | Crear solicitud de compra directa |
| 35 | `GET` | `/api/solicitudes-compra/recibidas` | `auth:sanctum` | — | Solicitudes de compra recibidas por el productor |
| 36 | `GET` | `/api/solicitudes-compra/enviadas` | `auth:sanctum` | — | Solicitudes de compra enviadas por el comprador |
| 37 | `GET` | `/api/solicitudes-compra/pendientes/cantidad` | `auth:sanctum` | — | Contador de solicitudes pendientes del productor |
| 38 | `PATCH` | `/api/solicitudes-compra/{solicitud}` | `auth:sanctum` | — | Aceptar o rechazar solicitud recibida |
| 39 | `PATCH` | `/api/solicitudes-compra/{solicitud}/cancelar` | `auth:sanctum` | — | Cancelar solicitud pendiente enviada |
| 40 | `GET` | `/api/alertas` | `auth:sanctum` | — | Listar notificaciones/alertas del usuario |
| 41 | `PATCH` | `/api/alertas/leidas` | `auth:sanctum` | — | Marcar todas las alertas como leídas |
| 42 | `PATCH` | `/api/alertas/{alerta}/leida` | `auth:sanctum` | — | Marcar una alerta específica como leída |
| 43 | `POST` | `/api/push-token` | `auth:sanctum` | — | Registrar o actualizar el `fcm_token` del dispositivo |

---

## 5. Detalle de Endpoints por Módulo

### 5.1 Autenticación y Sesión

#### `POST /api/register`
Registra un nuevo usuario, dispara el envío del correo de verificación y devuelve un token Sanctum.
- **Body (`RegisterRequest`):**
  - `name` (`string`, obligatorio, máx. 255)
  - `email` (`string`, obligatorio, minúsculas, email único en `users`, máx. 255)
  - `password` (`string`, obligatorio, mín. 8 caracteres con letras y números, y no comprometida en producción)
  - `password_confirmation` (`string`, obligatorio, igual a `password`)
  - `rol` (`string`, obligatorio: `"productor"` o `"comprador"`)
  - `telefono` (`string|null`, opcional, máx. 50)
- **Respuesta `201 Created`:**
  ```json
  {
    "token": "1|plainTextSanctumToken...",
    "user": { "...UsuarioResource..." }
  }
  ```

#### `POST /api/login`
Autentica por email y contraseña.
- **Body:**
  - `email` (`string`, obligatorio, email)
  - `password` (`string`, obligatorio)
- **Respuesta `200 OK`:**
  ```json
  {
    "token": "2|plainTextSanctumToken...",
    "user": { "...UsuarioResource..." }
  }
  ```
- **Errores:** `422` si las credenciales son inválidas o la cuenta está inhabilitada (`errors.email`).

#### `POST /api/auth/{proveedor}`
Autentica o registra con cuenta nativa de **`google`** o **`facebook`** (cualquier otro proveedor devuelve `404`).
- **Body:**
  - `token` (`string`, obligatorio): para Google acepta tanto `id_token` JWT nativo (3 segmentos separados por `.`, validado contra `oauth2.googleapis.com/tokeninfo` y `GOOGLE_CLIENT_ID` / `GOOGLE_ANDROID_CLIENT_ID` / `GOOGLE_IOS_CLIENT_ID`) como `access_token` OAuth2; para Facebook acepta `access_token` OAuth2.
- **Comportamiento:**
  - Si la cuenta social o el email ya existen, vincula/reutiliza el usuario, marca su email como verificado si no lo estaba y devuelve `necesita_rol: false` (salvo que aún tenga `rol_pendiente = true`).
  - Si es un usuario nuevo, lo crea con `email_verified_at = now()`, `rol = "productor"` provisorio y `rol_pendiente = true`, devolviendo `necesita_rol: true`.
- **Respuesta `200 OK`:**
  ```json
  {
    "token": "3|plainTextSanctumToken...",
    "user": { "...UsuarioResource..." },
    "necesita_rol": true
  }
  ```
- **Errores:**
  - `401` con `code: "token_social_invalido"` si el token es inválido/vencido o la cuenta social no provee email.
  - `403` con `code: "cuenta_inhabilitada"` si el usuario está inhabilitado.

#### `POST /api/auth/rol` (`auth:sanctum`)
Permite elegir el rol definitivo (`productor` o `comprador`) por única vez tras registrarse con red social (`rol_pendiente == true`).
- **Body:**
  - `rol` (`string`, obligatorio: `"productor"` o `"comprador"`)
- **Respuesta `200 OK`:**
  ```json
  {
    "message": "Rol guardado correctamente.",
    "user": { "...UsuarioResource..." }
  }
  ```
- **Errores:** `403` con `code: "rol_ya_asignado"` si `rol_pendiente` ya es `false`; `422` si el rol no es `"productor"` ni `"comprador"`.

#### `POST /api/logout` (`auth:sanctum`)
Revoca únicamente el token actual utilizado en la petición.
- **Respuesta `200 OK`:**
  ```json
  {
    "message": "Sesión cerrada correctamente."
  }
  ```

---

### 5.2 Cuenta, Verificación de Email y Contraseña

#### `POST /api/email/reenviar-verificacion` y `POST /api/email/verification-notification` (`auth:sanctum`)
Reenvían el correo con el enlace firmado de verificación.
- **Respuesta `200 OK` (cuando aún no estaba verificado):**
  ```json
  {
    "message": "Se envió un nuevo enlace de verificación a tu correo."
  }
  ```
- **Respuesta `200 OK` (cuando ya estaba verificado):**
  ```json
  {
    "message": "El correo electrónico ya está verificado."
  }
  ```

#### `POST /api/contrasena/olvide`
Envía el correo de restablecimiento de contraseña.
- **Body:** `{"email": "usuario@example.com"}`
- **Respuesta `200 OK`:** `{"message": "..."}`
- **Errores:** `422` (`errors.email`) si el correo no corresponde a un usuario o hay throttling de broker.

#### `PUT /api/contrasena` (`auth:sanctum`)
Actualiza la contraseña del usuario autenticado y **revoca todos los demás tokens Sanctum** del usuario excepto el token actual.
- **Body:**
  - `current_password` (`string`, obligatorio, debe coincidir con la contraseña actual)
  - `password` (`string`, obligatorio, mín. 8 caracteres con letras y números)
  - `password_confirmation` (`string`, obligatorio)
- **Respuesta `200 OK`:**
  ```json
  {
    "message": "Contraseña actualizada correctamente."
  }
  ```

#### `DELETE /api/user` (`auth:sanctum`, `throttle:5,1`)
Elimina definitivamente la cuenta del usuario autenticado (`EliminarCuentaRequest` + `CuentaService::eliminarCuenta`).
- **Body:**
  - `password` (`string`, obligatorio, debe coincidir con la contraseña actual del usuario)
- **Política de borrado de datos:**
  - Revoca **todos** los tokens de Sanctum del usuario (dispositivo actual y otros) y limpia sus sesiones web y `password_reset_tokens`.
  - Elimina definitivamente el usuario y, por cascada, sus `publicaciones` (junto con sus `publicacion_fotos` en BD y los archivos/carpetas físicos en `storage/app/public/publicaciones/{id}`), sus `favoritos`, `alertas`, `denuncias`, `cuentas_sociales` y `codigos_verificacion`.
  - **Reseñas y solicitudes ya hechas:** se eliminan definitivamente tanto las escritas/enviadas por el usuario como las recibidas en sus publicaciones (evitando datos personales residuales o referencias rotas; en alertas de terceros vinculadas a publicaciones borradas, `publicacion_id` pasa a `null`).
- **Respuesta `200 OK`:**
  ```json
  {
    "message": "Tu cuenta y todos tus datos fueron eliminados correctamente."
  }
  ```
- **Errores:**
  - `401` (`no_autenticado`) si no está autenticado.
  - `403` (`ultimo_administrador`) si el usuario es el único administrador habilitado en la plataforma.
  - `422` (`errors.password`) si falta la contraseña o es incorrecta.
  - `429` (`demasiados_intentos`) si supera los 5 intentos por minuto.

---

### 5.3 Perfil y Socios del Consorcio

#### `GET /api/user` (`auth:sanctum`)
Devuelve los campos de `UsuarioResource` directamente en la raíz del JSON (sin envoltorio `data`).

#### `GET /api/perfil` (`auth:sanctum`)
Devuelve el perfil del usuario autenticado envuelto en `{"data": { ...UsuarioResource... }}`.

#### `PATCH /api/perfil` (`auth:sanctum`)
Actualiza los datos del perfil (`ProfileUpdateRequest`). Si el `email` cambia, `email_verified_at` se resetea a `null`.
- **Body:**
  - `name` (`string`, obligatorio, máx. 255)
  - `email` (`string`, obligatorio, minúsculas, email único ignorando al usuario actual)
  - `telefono` (`string|null`, opcional, máx. 50)
  - `localidad` (`string|null`, opcional, máx. 100)
  - `lat` (`numeric|null`, opcional, entre `-90` y `90`)
  - `lng` (`numeric|null`, opcional, entre `-180` y `180`)
  - `notificar_por_mail` (`boolean`, opcional)
- **Respuesta `200 OK`:** `{"data": { ...UsuarioResource... }}`

#### `PATCH /api/perfil/socio` (`auth:sanctum`)
Envía o actualiza el número de socio del Consorcio (`UpdateNumeroSocioRequest`), dejando `socio_validado = false` hasta que un administrador lo apruebe.
- **Body:** `{"numero_socio": "SOC-123"}` (`required`, `string`, máx. 50)
- **Respuesta `200 OK`:**
  ```json
  {
    "data": { "...UsuarioResource..." },
    "message": "Número de socio enviado. Pendiente de validación por el Consorcio."
  }
  ```

#### `GET /api/productores/{usuario}` (`auth:sanctum`)
Perfil público de un productor con sus publicaciones activas paginadas (12 por página). Devuelve `404` si el usuario no tiene rol `productor` o está inhabilitado.
- **Respuesta `200 OK`:**
  ```json
  {
    "data": [ { "...PublicacionResource..." } ],
    "links": { "...paginación..." },
    "meta": { "...paginación..." },
    "productor": {
      "id": 1,
      "name": "Juan Pérez",
      "socio_validado": true,
      "localidad": "Laguna Naineck",
      "created_at": "2026-11-01T10:00:00.000000Z"
    },
    "puntuacion_promedio": 4.75,
    "promedio_resenas": 4.75,
    "cantidad_resenas": 12
  }
  ```

---

### 5.4 Categorías y Plan Nutrir

#### `GET /api/categorias` (Público)
Lista todas las categorías ordenadas alfabéticamente con su cantidad de publicaciones activas (`publicaciones_count`).
- **Respuesta `200 OK`:** `{"data": [ { "...CategoriaResource..." } ]}`

#### `GET /api/plan-nutrir/demanda` (Público)
Devuelve las referencias mensuales vigentes que tienen demanda activa del Plan Nutrir (`cantidad_plan_nutrir > 0`).
- **Respuesta `200 OK`:**
  ```json
  {
    "data": [
      {
        "id": 1,
        "producto": "Banana",
        "unidad": "kg",
        "cantidad": 500.0,
        "categoria_id": 2,
        "categoria": {
          "id": 2,
          "nombre": "Frutas"
        }
      }
    ]
  }
  ```

---

### 5.5 Publicaciones

#### `GET /api/publicaciones` (`auth:sanctum`)
Lista publicaciones con `estado = "activa"`, paginadas de a **12 por página**, priorizando productores con `socio_validado = true`.
- **Query params opcionales:**
  - `q` (`string`): busca coincidencias en `titulo` o `descripcion`.
  - `categoria_id` (`int`): filtra por categoría.
  - `lat` y `lng` (`float`): calcula la distancia Haversine en km (`distancia`) a la chacra del productor y ordena por socio validado -> productores con ubicación -> menor distancia -> más recientes.
  - `page` (`int`): número de página.
- **Respuesta `200 OK`:**
  ```json
  {
    "data": [ { "...PublicacionResource..." } ],
    "links": { "..." },
    "meta": { "..." },
    "categorias": [ { "...CategoriaResource con publicaciones_count..." } ]
  }
  ```

#### `GET /api/publicaciones/sugeridas` (`auth:sanctum`)
Devuelve hasta 10 publicaciones activas sugeridas (paginadas) según las categorías de los favoritos y reseñas del usuario autenticado (excluyendo publicaciones propias y priorizando socios validados, con fallback a las más recientes).
- **Respuesta `200 OK`:** colección paginada de `PublicacionResource`.

#### `GET /api/publicaciones/mapa` (`auth:sanctum`)
Lista todas las publicaciones activas cuyo productor tiene `lat` y `lng` configurados.
- **Respuesta `200 OK`:** arreglo JSON plano (sin envoltorio `data`):
  ```json
  [
    {
      "id": 15,
      "titulo": "Banana de primera",
      "precio": "1200.00",
      "unidad": "kg",
      "lat": -25.2458,
      "lng": -57.7345
    }
  ]
  ```

#### `GET /api/publicaciones/{publicacion}` (`auth:sanctum`)
Devuelve el detalle completo de una publicación (incluyendo todas sus `fotos`, `resenas` con `usuario`, `categoria`, `es_favorito`, `mi_solicitud`, `mi_denuncia` y `distancia_km`). Si la publicación está `bloqueada` y quien consulta no es su dueño ni admin, responde `404`.
- **Respuesta `200 OK`:** `{"data": { ...PublicacionResource... }}`

#### `GET /api/mis-publicaciones` (`auth:sanctum`, solo `productor` o `admin`)
Lista las publicaciones del productor autenticado en todos los estados (12 por página) junto con los contadores de resumen.
- **Query params opcionales:**
  - `estado`: `"activa"` | `"pausada"` | `"vendida"` | `"bloqueada"`.
- **Respuesta `200 OK`:**
  ```json
  {
    "data": [ { "...PublicacionResource..." } ],
    "links": { "..." },
    "meta": { "..." },
    "resumen": {
      "activas": 4,
      "pausadas": 1,
      "vendidas": 2,
      "bloqueadas": 0,
      "solicitudes_pendientes": 3
    },
    "filtros": {
      "estado": null
    }
  }
  ```

#### `GET /api/categorias/{categoria}/precio-sugerido` (`auth:sanctum`)
Calcula estadísticas de precios entre las publicaciones activas de la categoría y devuelve además las referencias oficiales vigentes del Consorcio.
- **Query params opcionales:**
  - `unidad` (`string`): filtra estadísticas y referencias por unidad (ej. `kg`, `cajón`).
  - `titulo` (`string`): marca `coincide: true` en las referencias oficiales cuyo nombre de producto coincida con el título ingresado.
- **Respuesta `200 OK`:**
  ```json
  {
    "precio_promedio": 1350.5,
    "precio_mediana": 1300.0,
    "precio_minimo": 1000.0,
    "precio_maximo": 1800.0,
    "cantidad": 5,
    "referencias": [
      {
        "id": 2,
        "producto": "Tomate perita",
        "unidad": "kg",
        "precio": 1350.0,
        "coincide": true
      }
    ]
  }
  ```

#### `POST /api/publicaciones` (`auth:sanctum`, `verified`)
Crea una nueva publicación (`StorePublicacionRequest`). Requiere que el usuario tenga permiso `create` en `PublicacionPolicy` (`productor` o `admin`).
- **Body (`application/json` o `multipart/form-data`):**
  - `categoria_id` (`int`, obligatorio, debe existir en `categorias`)
  - `titulo` (`string`, obligatorio, máx. 255)
  - `descripcion` (`string`, obligatorio, máx. 5000)
  - `precio` (`numeric`, obligatorio, `0` a `9999999.99`)
  - `unidad` (`string`, obligatorio, máx. 50)
  - `stock` (`int`, obligatorio, mín. `0`; si se crea con `0`, `PublicacionObserver` pasa el estado a `"pausada"`)
  - `estado` (`string`, opcional: `"activa"`, `"pausada"`, `"vendida"`)
  - `fotos[]` (`array` de archivos de imagen `jpg,jpeg,png,webp`, opcional; cantidad máxima y peso máximo en KB según `Configuracion::limitesFotos()`, por defecto 6 fotos de hasta 2 MB cada una)
- **Respuesta `201 Created`:** `{"data": { ...PublicacionResource... }}`

#### `PUT /api/publicaciones/{publicacion}` (`auth:sanctum`, `verified`)
Actualiza una publicación existente (`UpdatePublicacionRequest`). Solo permitido al dueño (o admin) y **rechazado con `403` si la publicación está `bloqueada`**.
> **Nota para `multipart/form-data` en Flutter/PHP:** al enviar archivos por `multipart/form-data`, enviar `POST /api/publicaciones/{publicacion}` con el campo `_method: "PUT"`.
- **Body (todos los campos son `sometimes`):**
  - `categoria_id`, `titulo`, `descripcion`, `precio`, `unidad`, `stock`, `estado` (`"activa"`, `"pausada"`, `"vendida"`)
  - `fotos[]`: nuevas imágenes a adjuntar
  - `fotos_eliminar[]`: arreglo de IDs (`publicacion_fotos.id`) a borrar
  - `fotos_orden[]`: arreglo ordenado de IDs (`publicacion_fotos.id`) para reordenar las fotos existentes
  - El total resultante `(actuales - eliminadas + nuevas)` no puede superar el máximo configurado.
- **Respuesta `200 OK`:** `{"data": { ...PublicacionResource... }}`

#### `PATCH /api/publicaciones/{publicacion}/estado` (`auth:sanctum`, `verified`)
Cambia el estado de la publicación (`CambiarEstadoPublicacionRequest`). Rechazado con `403` si no es dueño/admin o si la publicación está `bloqueada`.
- **Body:** `{"estado": "activa" | "pausada" | "vendida"}`
- **Respuesta `200 OK`:** `{"data": { ...PublicacionResource... }}`

---

### 5.6 Favoritos

#### `GET /api/favoritos` (`auth:sanctum`)
Lista las publicaciones favoritas del usuario autenticado (paginadas de a 12), todas con `es_favorito: true`.
- **Respuesta `200 OK`:** colección paginada de `PublicacionResource`.

#### `POST /api/publicaciones/{publicacion}/favorito` (`auth:sanctum`)
Agrega la publicación a favoritos del usuario (operación idempotente).
- **Respuesta `200 OK`:**
  ```json
  {
    "message": "Publicación agregada a favoritos.",
    "es_favorito": true
  }
  ```

#### `DELETE /api/publicaciones/{publicacion}/favorito` (`auth:sanctum`)
Quita la publicación de favoritos del usuario (operación idempotente).
- **Respuesta `200 OK`:**
  ```json
  {
    "message": "Publicación eliminada de favoritos.",
    "es_favorito": false
  }
  ```

---

### 5.7 Reseñas y Denuncias

#### `GET /api/publicaciones/{publicacion}/resenas` (`auth:sanctum`)
Lista todas las reseñas de la publicación de más reciente a más antigua, calculando `compra_verificada: true` cuando el autor de la reseña tiene al menos una solicitud de compra `aceptada` en esa publicación.
- **Respuesta `200 OK`:** `{"data": [ { "...ResenaResource..." } ]}`

#### `POST /api/publicaciones/{publicacion}/resenas` (`auth:sanctum`, `verified`, `throttle:envios`)
Crea una reseña (`StoreResenaRequest`) y notifica al productor (alerta in-app, email y push FCM).
- **Reglas de autorización y negocio:**
  - Cualquier usuario autenticado con correo verificado (`comprador`, `productor` o `admin`) puede reseñar publicaciones ajenas (`ResenaPolicy::create`).
  - No se puede reseñar una publicación propia (`422` en `errors.publicacion`).
  - Solo se permite una reseña por usuario y publicación (`422` en `errors.publicacion`).
- **Body:**
  - `puntuacion` (`int`, obligatorio, entre `1` y `5`)
  - `comentario` (`string|null`, opcional, máx. 2000)
- **Respuesta `201 Created`:** `{"data": { ...ResenaResource... }}`

#### `POST /api/publicaciones/{publicacion}/denuncias` y `POST /api/denuncias` (`auth:sanctum`, `verified`, `throttle:envios`)
Crea una denuncia en estado `pendiente` (`StoreDenunciaRequest`).
- **Reglas de negocio:**
  - No se puede denunciar una publicación propia (`422` en `errors.publicacion`).
  - No se puede denunciar dos veces la misma publicación (`422` en `errors.publicacion`).
- **Body:**
  - `publicacion_id` (`int`, obligatorio solo en `POST /api/denuncias`; opcional en la ruta anidada)
  - `motivo` (`string`, obligatorio, máx. 255)
  - `descripcion` (`string|null`, opcional, máx. 2000)
- **Respuesta `201 Created`:** `{"data": { ...DenunciaResource... }}`

---

### 5.8 Solicitudes de Compra Directa

#### `POST /api/publicaciones/{publicacion}/solicitudes-compra` (`auth:sanctum`, `verified`, `throttle:envios`)
Crea una solicitud de compra en estado `pendiente` (`StoreSolicitudCompraRequest`) y genera alerta/email/push para el productor.
- **Reglas de negocio:**
  - No podés solicitar la compra de tu propia publicación (`422` en `errors.publicacion`).
  - No podés tener más de una solicitud `pendiente` simultánea para la misma publicación (`422` en `errors.publicacion`).
  - `cantidad` no puede superar el `stock` disponible de la publicación (`422` en `errors.cantidad`).
- **Body:**
  - `cantidad` (`int`, opcional — por defecto `1`, mín. `1`, máx. `publicacion.stock`)
  - `mensaje` (`string|null`, opcional, máx. 2000)
- **Respuesta `201 Created`:** `{"data": { ...SolicitudCompraResource... }}`

#### `GET /api/solicitudes-compra/recibidas` (`auth:sanctum`)
Lista paginada (15 por página) de solicitudes recibidas sobre publicaciones del productor autenticado.
- **Query params opcionales:** `estado` (`"pendiente"`, `"aceptada"`, `"rechazada"`, `"cancelada"`).
- **Respuesta `200 OK`:** colección paginada de `SolicitudCompraResource` (incluye `comprador`, cuyos `email` y `telefono` solo se exponen si `estado === "aceptada"`).

#### `GET /api/solicitudes-compra/enviadas` (`auth:sanctum`)
Lista paginada (15 por página) de solicitudes enviadas por el comprador autenticado.
- **Query params opcionales:** `estado` (`"pendiente"`, `"aceptada"`, `"rechazada"`, `"cancelada"`).
- **Respuesta `200 OK`:** colección paginada de `SolicitudCompraResource` (incluye `productor` y `publicacion.portada`; `productor.telefono` solo se expone si `estado === "aceptada"`).

#### `GET /api/solicitudes-compra/pendientes/cantidad` (`auth:sanctum`)
Devuelve la cantidad de solicitudes en estado `pendiente` recibidas por el productor autenticado (para badges en el menú de la app).
- **Respuesta `200 OK`:**
  ```json
  {
    "pendientes": 3
  }
  ```

#### `PATCH /api/solicitudes-compra/{solicitud}` (`auth:sanctum`)
Permite al productor dueño de la publicación aceptar o rechazar una solicitud pendiente (`ResolveSolicitudCompraRequest` + `SolicitudCompraPolicy@resolve`).
- **Body:** `{"estado": "aceptada" | "rechazada"}`
- **Comportamiento al aceptar:** descuenta `solicitud.cantidad` del `publicacion.stock` dentro de una transacción con `lockForUpdate` (si el stock llega a `0`, `PublicacionObserver` pausa automáticamente la publicación) y notifica al comprador.
- **Respuesta `200 OK`:**
  ```json
  {
    "data": { "...SolicitudCompraResource..." },
    "message": "Solicitud de compra aceptada exitosamente."
  }
  ```
- **Errores:** `403` si no es el productor dueño de la publicación; `422` (`errors.estado`) si la solicitud ya no está `pendiente` o si no alcanza el stock actual.

#### `PATCH /api/solicitudes-compra/{solicitud}/cancelar` (`auth:sanctum`)
Permite al comprador que creó la solicitud cancelarla mientras siga en estado `pendiente` (`SolicitudCompraPolicy@cancelar`), pasando a `estado = "cancelada"` y notificando al productor.
- **Respuesta `200 OK`:**
  ```json
  {
    "data": { "...SolicitudCompraResource..." },
    "message": "Solicitud de compra cancelada exitosamente."
  }
  ```
- **Errores:** `403` si no es el comprador dueño de la solicitud; `422` (`errors.estado`) si la solicitud ya no está `pendiente`.

---

### 5.9 Alertas y Notificaciones Push

#### `GET /api/alertas` (`auth:sanctum`)
Lista todas las alertas del usuario autenticado ordenadas de más reciente a más antigua.
- **Respuesta `200 OK`:** `{"data": [ { "...AlertaResource..." } ]}`

#### `PATCH /api/alertas/leidas` (`auth:sanctum`)
Marca como leídas todas las alertas no leídas del usuario autenticado.
- **Respuesta `200 OK`:**
  ```json
  {
    "marcadas": 5
  }
  ```

#### `PATCH /api/alertas/{alerta}/leida` (`auth:sanctum`)
Marca una alerta individual como leída (`403` si pertenece a otro usuario).
- **Respuesta `200 OK`:** `{"data": { ...AlertaResource... }}`

#### `POST /api/push-token` (`auth:sanctum`)
Guarda o actualiza el token de Firebase Cloud Messaging (`fcm_token`) en el usuario autenticado.
- **Body:** `{"fcm_token": "string (required, max:255)"}`
- **Respuesta `200 OK`:**
  ```json
  {
    "message": "Token FCM registrado exitosamente.",
    "fcm_token": "..."
  }
  ```

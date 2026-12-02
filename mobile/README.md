# AgroConnect — App móvil (Flutter)

App para Android (y iOS) del marketplace del Consorcio de Laguna Naineck. Habla con la misma API de Laravel que usa la web (`routes/api.php`), autenticada con tokens de Sanctum.

## Requisitos

- **Flutter** (canal estable, 3.50 o más nuevo). En Windows conviene instalarlo en una carpeta sin espacios, por ejemplo `C:\src\flutter`, y sumar `C:\src\flutter\bin` al PATH.
- **Android Studio**: trae el SDK de Android y el Java que usa la compilación. En el primer arranque elegí la instalación "Standard", y después en *SDK Manager → SDK Tools* tildá **Android SDK Command-line Tools** y **NDK (Side by side)**.
- Las extensiones **Dart** y **Flutter** de VS Code.
- Un celular Android con la **depuración USB** activa (Ajustes → Acerca del teléfono → tocar 7 veces "Número de compilación" → Opciones de desarrollador → Depuración USB), o un emulador.

Para revisar que esté todo: `flutter doctor`. Lo de "Visual Studio" se puede ignorar: es para compilar apps de escritorio de Windows.

## Correr la app con el Laravel local

1. Levantar el backend como siempre (`docker compose up -d` en la raíz del repo).
2. Con el celular conectado por USB, hacer que su `localhost:8000` llegue al Laravel de la PC:

   ```powershell
   adb reverse tcp:8000 tcp:80
   ```

   Hay que repetirlo cada vez que se desconecta el celular. `adb` está en `%LOCALAPPDATA%\Android\Sdk\platform-tools`.

3. Desde esta carpeta:

   ```powershell
   flutter run
   ```

   O en VS Code: abrir `mobile/lib/main.dart`, elegir el celular abajo a la derecha y apretar **F5**.

Con la app abierta, al guardar un cambio en el código se ve al instante en el celular (*hot reload*), sin perder lo que había en pantalla. Si se cambia algo de la estructura (`main()`, estados nuevos), usar *hot restart* (Ctrl+Shift+F5 en VS Code o `R` en la terminal).

### Otra dirección de la API

La URL se pasa al compilar, sin tocar el código (`lib/config/env.dart`):

```powershell
flutter run --dart-define=API_URL=http://192.168.0.10/api
```

Por ejemplo, para usar la IP de la PC en la red wifi en vez de `adb reverse`, o la URL de producción.

## Estructura

```
lib/
  main.dart            Punto de entrada: tema y primera pantalla.
  config/env.dart      URL de la API por entorno.
  theme/app_theme.dart Colores (mismos tokens que tailwind.config.js) y tipografías.
  models/usuario.dart  Usuario y roles, como los devuelve la API.
  utils/validaciones.dart  Mismas reglas y mensajes que la web (KAN-313).
  services/
    api_client.dart    Cliente base: URL, token de Sanctum y errores.
    auth_service.dart  Ingresar, registrarse y cerrar sesión.
    sesion_service.dart  Al abrir la app: ¿hay una sesión que siga sirviendo?
    api_exception.dart Errores de la API con mensajes en castellano.
    token_storage.dart Token guardado cifrado (Keystore / Keychain).
  screens/             Una pantalla por archivo (bienvenida, auth/login, auth/register...).
  widgets/             Piezas reutilizables entre pantallas (auth/: campos, selector de rol...).
assets/
  images/              Logo.
  fonts/               Manrope y Bricolage Grotesque (licencia OFL incluida).
test/                  Tests (flutter test).
```

Los servicios de cada sección (publicaciones, alertas, perfil...) usan `ApiClient` en lugar de llamar a `http` directo, así todos mandan el token y manejan los errores igual.

## Comandos

```powershell
flutter pub get        # instalar dependencias (como npm install)
dart format lib test   # formatear (como Prettier)
flutter analyze        # revisar el código (como ESLint + tsc)
flutter test           # correr los tests
```

## Dependencias

- `http`: pedidos a la API.
- `url_launcher`: abrir links en el navegador (por ahora, "¿Olvidaste tu contraseña?" abre la web hasta que la API tenga ese endpoint).
- `flutter_secure_storage`: guardar el token de forma cifrada.
- `material_ui`: componentes de Material (desde Flutter 3.50 es un paquete aparte).

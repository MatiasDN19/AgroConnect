import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../services/sesion_service.dart';
import '../theme/app_theme.dart';
import 'inicio_screen.dart';

/// Primera pantalla de la app (KAN-352): el degradé de la web con el logo,
/// el nombre y el lema, que entran escalonados. Mientras se ve, revisa si hay
/// una sesión guardada y, al terminar, sale con un fundido hacia el login o
/// hacia la app.
class BienvenidaScreen extends StatefulWidget {
  const BienvenidaScreen({
    super.key,
    this.sesion,
    this.pantallaPara = _pantallaProvisoria,
    this.tiempoDeLectura = const Duration(milliseconds: 1600),
  });

  /// Se puede pasar uno falso en los tests.
  final SesionService? sesion;

  /// Qué pantalla abrir según el destino.
  final Widget Function(DestinoInicial destino) pantallaPara;

  /// Cuánto queda todo quieto y completo DESPUÉS de la entrada, para que se
  /// alcance a leer el lema. La sesión se revisa en paralelo: si tarda más,
  /// se espera a eso, pero no se suma una demora extra.
  final Duration tiempoDeLectura;

  // Todavía no existen el login (KAN-232) ni el inicio (KAN-233): los dos
  // destinos van a la pantalla provisoria de KAN-351.
  static Widget _pantallaProvisoria(DestinoInicial _) => const InicioScreen();

  @override
  State<BienvenidaScreen> createState() => _BienvenidaScreenState();
}

class _BienvenidaScreenState extends State<BienvenidaScreen>
    with TickerProviderStateMixin {
  late final AnimationController _entrada = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 700),
  );
  late final AnimationController _salida = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 350),
  );

  /// "Reducir animaciones" del celular: sin zoom ni desplazamientos, solo
  /// fundidos.
  bool _reducir = false;
  bool _arranco = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // MediaQuery recién se puede leer acá, no en initState.
    _reducir = MediaQuery.disableAnimationsOf(context);
    if (!_arranco) {
      _arranco = true;
      _arrancar();
    }
  }

  Future<void> _arrancar() async {
    // La sesión se empieza a revisar ya, mientras corre la animación.
    // Ante cualquier problema inesperado, al login: nunca se queda trabada.
    final sesion = widget.sesion ?? SesionService();
    final destinoFuturo = sesion.destinoAlAbrir().catchError(
      (_) => DestinoInicial.login,
    );

    // La entrada arranca cuando ya se dibujó el primer cuadro: los primeros
    // cuadros de la app pueden salir trabados y se "comerían" la animación.
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return;
    await _entrada.forward();

    final resultados = await Future.wait<Object?>([
      destinoFuturo,
      Future<void>.delayed(widget.tiempoDeLectura),
    ]);
    final destino = resultados.first! as DestinoInicial;

    if (!mounted) return;
    await _salida.forward();
    if (!mounted) return;

    Navigator.of(context).pushReplacement(
      PageRouteBuilder<void>(
        transitionDuration: const Duration(milliseconds: 300),
        pageBuilder: (_, _, _) => widget.pantallaPara(destino),
        transitionsBuilder: (_, animacion, _, hijo) => FadeTransition(
          opacity: CurvedAnimation(parent: animacion, curve: Curves.easeOut),
          child: hijo,
        ),
      ),
    );
  }

  @override
  void dispose() {
    _entrada.dispose();
    _salida.dispose();
    super.dispose();
  }

  /// Una pieza que entra en su tramo de la animación: fundido, más un
  /// desplazamiento hacia arriba o un leve zoom (salvo "reducir animaciones").
  Widget _entra({
    required double desde,
    required double hasta,
    double subir = 0,
    double escalaInicial = 1,
    required Widget child,
  }) {
    final avance = CurvedAnimation(
      parent: _entrada,
      curve: Interval(desde, hasta, curve: Curves.easeOutCubic),
    );
    return AnimatedBuilder(
      animation: avance,
      child: child,
      builder: (context, child) {
        final t = avance.value;
        return Opacity(
          opacity: t,
          child: Transform.translate(
            offset: Offset(0, _reducir ? 0 : subir * (1 - t)),
            child: Transform.scale(
              scale: _reducir ? 1 : escalaInicial + (1 - escalaInicial) * t,
              child: child,
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final salida = CurvedAnimation(parent: _salida, curve: Curves.easeIn);

    // Íconos de las barras del sistema (hora, batería, ◁ ○ |||) en blanco.
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: AppTheme.barrasSistemaClaras,
      child: Scaffold(
        body: DecoratedBox(
          // El mismo degradé que el login de la web (GuestLayout).
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                AppColors.azulClaro,
                AppColors.azul,
                AppColors.azulProfundo,
              ],
            ),
          ),
          child: SizedBox.expand(
            child: SafeArea(
              child: Center(
                child: AnimatedBuilder(
                  animation: salida,
                  builder: (context, child) => Opacity(
                    opacity: 1 - salida.value,
                    child: Transform.scale(
                      scale: _reducir ? 1 : 1 + 0.04 * salida.value,
                      child: child,
                    ),
                  ),
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(horizontal: 32),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _entra(
                          desde: 0,
                          hasta: 0.6,
                          escalaInicial: 0.9,
                          child: const _Logo(),
                        ),
                        const SizedBox(height: 28),
                        _entra(
                          desde: 0.25,
                          hasta: 0.8,
                          subir: 12,
                          child: Text(
                            'AgroConnect',
                            style: Theme.of(context).textTheme.headlineLarge
                                ?.copyWith(color: Colors.white, fontSize: 40),
                          ),
                        ),
                        const SizedBox(height: 14),
                        _entra(
                          desde: 0.5,
                          hasta: 1,
                          subir: 12,
                          child: const _Lema(),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// El logo sobre un círculo blanco, como en la pantalla de arranque de
/// Android 12: así el paso de una a otra se siente continuo.
class _Logo extends StatelessWidget {
  const _Logo();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 176,
      height: 176,
      padding: const EdgeInsets.all(12),
      decoration: const BoxDecoration(
        color: Colors.white,
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(
            color: Color(0x400F2540), // tinta al 25 %
            blurRadius: 32,
            offset: Offset(0, 12),
          ),
        ],
      ),
      // Decorativo para lectores de pantalla: el nombre ya está escrito
      // debajo y si no, se escucharía "AgroConnect" dos veces.
      child: Image.asset('assets/images/logo.webp', excludeFromSemantics: true),
    );
  }
}

/// El lema de la landing. "conecta" va subrayado en ámbar (como el trazo de
/// la web): el ámbar como color de texto no se lee sobre este azul.
class _Lema extends StatelessWidget {
  const _Lema();

  @override
  Widget build(BuildContext context) {
    // 20 px en negrita cuenta como "texto grande" para accesibilidad: el
    // blanco sobre el azul alcanza el contraste mínimo (3:1).
    const estilo = TextStyle(
      color: Colors.white,
      fontSize: 20,
      fontWeight: FontWeight.w700,
      height: 1.35,
    );

    return Text.rich(
      const TextSpan(
        style: estilo,
        children: [
          TextSpan(text: 'El campo se '),
          TextSpan(
            text: 'conecta',
            style: TextStyle(
              fontWeight: FontWeight.w800,
              decoration: TextDecoration.underline,
              decorationColor: AppColors.ambar,
              decorationThickness: 3,
            ),
          ),
          TextSpan(text: ' directo con quien lo necesita'),
        ],
      ),
      textAlign: TextAlign.center,
    );
  }
}

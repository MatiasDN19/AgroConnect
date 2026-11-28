import 'package:material_ui/material_ui.dart';

import '../../theme/app_theme.dart';

/// Marco de las pantallas de cuenta (KAN-232): arriba el degradé de la
/// bienvenida con el logo, abajo una hoja blanca con el título y el
/// formulario. Así el paso desde la bienvenida se siente continuo.
class LayoutAuth extends StatelessWidget {
  const LayoutAuth({
    super.key,
    required this.titulo,
    required this.bajada,
    required this.child,
  });

  final String titulo;
  final String bajada;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final textos = Theme.of(context).textTheme;

    return AnnotatedRegion(
      // Arriba el azul (íconos blancos); abajo la hoja blanca (oscuros).
      value: AppTheme.barrasSistemaClaras.copyWith(
        systemNavigationBarIconBrightness: Brightness.dark,
      ),
      child: Scaffold(
        // Con el teclado abierto, la hoja se achica y se puede desplazar.
        resizeToAvoidBottomInset: true,
        body: DecoratedBox(
          decoration: const BoxDecoration(gradient: AppTheme.degradeMarca),
          child: SafeArea(
            bottom: false,
            child: Column(
              children: [
                const Padding(
                  padding: EdgeInsets.fromLTRB(24, 20, 24, 24),
                  child: _Encabezado(),
                ),
                Expanded(
                  child: DecoratedBox(
                    decoration: const BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.vertical(
                        top: Radius.circular(28),
                      ),
                    ),
                    child: SingleChildScrollView(
                      padding: EdgeInsets.fromLTRB(
                        24,
                        28,
                        24,
                        24 + MediaQuery.paddingOf(context).bottom,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(titulo, style: textos.headlineMedium),
                          const SizedBox(height: 4),
                          Text(
                            bajada,
                            style: textos.bodyMedium?.copyWith(
                              color: AppColors.texto2,
                            ),
                          ),
                          const SizedBox(height: 24),
                          child,
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Encabezado extends StatelessWidget {
  const _Encabezado();

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 56,
          height: 56,
          padding: const EdgeInsets.all(5),
          decoration: const BoxDecoration(
            color: Colors.white,
            shape: BoxShape.circle,
          ),
          child: Image.asset(
            'assets/images/logo.webp',
            excludeFromSemantics: true,
          ),
        ),
        const SizedBox(width: 12),
        // Con letra grande o pantallas angostas, se achica con "…" en vez de
        // desbordarse.
        Flexible(
          child: Text(
            'AgroConnect',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.headlineMedium
                ?.copyWith(color: Colors.white),
          ),
        ),
      ],
    );
  }
}

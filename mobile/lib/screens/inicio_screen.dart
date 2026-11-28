import 'package:material_ui/material_ui.dart';

import '../config/env.dart';
import '../services/api_client.dart';
import '../services/api_exception.dart';
import '../theme/app_theme.dart';

/// Pantalla provisoria (KAN-351): muestra el tema de la marca y prueba que la
/// app llega a la API pidiendo las categorías (ruta pública, sin login).
/// La reemplazan el login (KAN-232) y el inicio del marketplace (KAN-233).
class InicioScreen extends StatefulWidget {
  const InicioScreen({super.key, this.api});

  /// Se puede pasar un cliente falso en los tests.
  final ApiClient? api;

  @override
  State<InicioScreen> createState() => _InicioScreenState();
}

class _InicioScreenState extends State<InicioScreen> {
  late final ApiClient _api = widget.api ?? ApiClient();

  bool _cargando = true;
  int? _categorias;
  String? _error;

  @override
  void initState() {
    super.initState();
    _probarConexion();
  }

  Future<void> _probarConexion() async {
    setState(() {
      _cargando = true;
      _error = null;
    });
    try {
      final respuesta = await _api.get('/categorias') as Map<String, dynamic>;
      final lista = respuesta['data'] as List<dynamic>;
      setState(() => _categorias = lista.length);
    } on ApiException catch (e) {
      setState(() => _error = e.mensaje);
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final textos = Theme.of(context).textTheme;

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Image.asset(
                  'assets/images/logo.webp',
                  width: 120,
                  semanticLabel: 'AgroConnect',
                ),
                const SizedBox(height: 20),
                Text('AgroConnect', style: textos.headlineLarge),
                const SizedBox(height: 6),
                Text(
                  'Marketplace del Consorcio de Laguna Naineck',
                  textAlign: TextAlign.center,
                  style: textos.bodyMedium?.copyWith(color: AppColors.texto2),
                ),
                const SizedBox(height: 32),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: _EstadoConexion(
                      cargando: _cargando,
                      categorias: _categorias,
                      error: _error,
                      alReintentar: _probarConexion,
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

class _EstadoConexion extends StatelessWidget {
  const _EstadoConexion({
    required this.cargando,
    required this.categorias,
    required this.error,
    required this.alReintentar,
  });

  final bool cargando;
  final int? categorias;
  final String? error;
  final VoidCallback alReintentar;

  @override
  Widget build(BuildContext context) {
    final textos = Theme.of(context).textTheme;

    if (cargando) {
      return const Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox.square(
            dimension: 20,
            child: CircularProgressIndicator(strokeWidth: 2.5),
          ),
          SizedBox(width: 12),
          Text('Conectando con el servidor…'),
        ],
      );
    }

    if (error != null) {
      return Column(
        children: [
          const Icon(Icons.wifi_off_rounded, color: AppColors.error, size: 32),
          const SizedBox(height: 8),
          Text(error!, textAlign: TextAlign.center),
          const SizedBox(height: 4),
          Text(Env.apiUrl, style: textos.bodySmall),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: alReintentar,
            child: const Text('Reintentar'),
          ),
        ],
      );
    }

    return Column(
      children: [
        const Icon(
          Icons.check_circle_rounded,
          color: AppColors.exito,
          size: 32,
        ),
        const SizedBox(height: 8),
        Text('Conectado con la API', style: textos.titleMedium),
        const SizedBox(height: 4),
        Text(
          categorias == 1
              ? 'Hay 1 categoría cargada.'
              : 'Hay $categorias categorías cargadas.',
          style: textos.bodySmall,
        ),
      ],
    );
  }
}

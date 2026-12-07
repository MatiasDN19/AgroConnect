import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../models/alerta.dart';
import '../../services/alertas_service.dart';
import '../../services/api_exception.dart';
import '../../services/auth_service.dart';
import '../../theme/app_theme.dart';
import '../../utils/formato.dart';
import '../../widgets/auth/partes_auth.dart';
import '../auth/login_screen.dart';

/// Las notificaciones, de la más nueva a la más vieja: a donde lleva la
/// campanita (KAN-138). Por ahora solo la lista; marcar como leídas y el
/// estilo de las no leídas llegan con el historial completo (KAN-147).
class AlertasScreen extends StatefulWidget {
  const AlertasScreen({super.key, this.servicio, this.auth});

  final AlertasService? servicio;

  /// Para volver al login si se venció la sesión.
  final AuthService? auth;

  @override
  State<AlertasScreen> createState() => _AlertasScreenState();
}

class _AlertasScreenState extends State<AlertasScreen> {
  late final AlertasService _servicio = widget.servicio ?? AlertasService();

  List<Alerta> _alertas = [];
  bool _cargando = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    setState(() => _error = null);
    try {
      final alertas = await _servicio.listar();
      if (mounted) setState(() => _alertas = alertas);
    } on SesionVencida {
      if (mounted) {
        Navigator.of(context).pushAndRemoveUntil(
          rutaAuth(LoginScreen(auth: widget.auth)),
          (_) => false,
        );
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.mensaje);
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Notificaciones')),
      body: RefreshIndicator(
        onRefresh: _cargar,
        child: CustomScrollView(
          // Para poder tirar hacia abajo aunque la lista sea corta.
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: _contenido(),
        ),
      ),
    );
  }

  List<Widget> _contenido() {
    if (_cargando) {
      return const [
        SliverFillRemaining(
          hasScrollBody: false,
          child: Center(child: CircularProgressIndicator()),
        ),
      ];
    }
    if (_error != null && _alertas.isEmpty) {
      return [
        SliverPadding(
          padding: const EdgeInsets.all(16),
          sliver: SliverList.list(
            children: [
              AvisoError(_error!),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  onPressed: () {
                    setState(() => _cargando = true);
                    _cargar();
                  },
                  child: const Text('Reintentar'),
                ),
              ),
            ],
          ),
        ),
      ];
    }
    if (_alertas.isEmpty) {
      return const [
        SliverFillRemaining(hasScrollBody: false, child: _SinAlertas()),
      ];
    }

    return [
      if (_error != null)
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
          sliver: SliverToBoxAdapter(child: AvisoError(_error!)),
        ),
      SliverPadding(
        padding: EdgeInsets.fromLTRB(
          16,
          16,
          16,
          24 + MediaQuery.paddingOf(context).bottom,
        ),
        sliver: SliverList.separated(
          itemCount: _alertas.length,
          separatorBuilder: (_, _) => const SizedBox(height: 10),
          itemBuilder: (_, i) => _ItemAlerta(alerta: _alertas[i]),
        ),
      ),
    ];
  }
}

class _ItemAlerta extends StatelessWidget {
  const _ItemAlerta({required this.alerta});

  final Alerta alerta;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Padding(
              padding: EdgeInsets.only(top: 2),
              child: Icon(
                LucideIcons.bell,
                size: 20,
                color: AppColors.azulProfundo,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    alerta.mensaje,
                    style: const TextStyle(color: AppColors.tinta),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    formatearFecha(alerta.fecha),
                    style: const TextStyle(
                      color: AppColors.texto2,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SinAlertas extends StatelessWidget {
  const _SinAlertas();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: const BoxDecoration(
              color: Color(0xFFE0F2FE), // sky-100
              shape: BoxShape.circle,
            ),
            child: const Icon(
              LucideIcons.bellOff,
              color: AppColors.azulProfundo,
              size: 28,
            ),
          ),
          const SizedBox(height: 14),
          const Text(
            'No tenés notificaciones.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontWeight: FontWeight.w700,
              color: AppColors.tinta,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'Te avisamos acá cuando te pidan una compra, respondan las tuyas '
            'o dejen una reseña.',
            textAlign: TextAlign.center,
            style: TextStyle(color: AppColors.texto2),
          ),
        ],
      ),
    );
  }
}

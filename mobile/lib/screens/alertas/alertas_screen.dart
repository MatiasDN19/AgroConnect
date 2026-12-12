import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../models/alerta.dart';
import '../../models/usuario.dart';
import '../../services/alertas_service.dart';
import '../../services/api_exception.dart';
import '../../services/auth_service.dart';
import '../../theme/app_theme.dart';
import '../../utils/formato.dart';
import '../../widgets/auth/partes_auth.dart';
import '../auth/login_screen.dart';
import '../publicaciones/publicacion_detail_screen.dart';
import '../solicitudes/mis_solicitudes_screen.dart';
import '../solicitudes/solicitudes_recibidas_screen.dart';

/// Las notificaciones (KAN-147), como la página /alertas de la web: de la
/// más nueva a la más vieja, las no leídas resaltadas, un ícono según qué
/// pasó y "Marcar todas como leídas". Tocar una la marca como leída y lleva a
/// lo que cuenta (KAN-345); el globito de la campanita se recuenta al volver
/// al inicio (KAN-138).
class AlertasScreen extends StatefulWidget {
  const AlertasScreen({super.key, this.servicio, this.usuario, this.auth});

  final AlertasService? servicio;
  final Usuario? usuario;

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
  bool _marcandoTodas = false;

  int get _noLeidas => _alertas.where((a) => !a.leida).length;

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
      if (mounted) _irAlLogin();
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.mensaje);
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  /// Pone [ids] como leídas (o no) en pantalla.
  void _marcarLocal(Set<int> ids, {required bool leida}) {
    setState(() {
      _alertas = [
        for (final a in _alertas) ids.contains(a.id) ? a.conLeida(leida) : a,
      ];
    });
  }

  void _tocar(Alerta alerta) {
    _marcarLeida(alerta);
    final destino = _destino(alerta);
    if (destino == null) return;
    Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => destino));
  }

  /// A dónde lleva cada una, como destinoAlerta() de la web. null si no hay a
  /// dónde ir (un tipo nuevo, o la publicación ya no existe): solo se marca.
  Widget? _destino(Alerta alerta) {
    final publicacionId = alerta.publicacionId;
    return switch (alerta.tipo) {
      'nueva_solicitud_compra' || 'solicitud_compra_cancelada' =>
        SolicitudesRecibidasScreen(usuario: widget.usuario, auth: widget.auth),
      'solicitud_compra_aceptada' || 'solicitud_compra_rechazada' =>
        MisSolicitudesScreen(usuario: widget.usuario, auth: widget.auth),
      'nueva_resena' ||
      'denuncia_resuelta' when publicacionId != null => PublicacionDetailScreen(
        id: publicacionId,
        usuario: widget.usuario,
        auth: widget.auth,
      ),
      _ => null,
    };
  }

  /// Como en la web: se ve leída al instante y después se avisa al
  /// servidor; si falla, vuelve a quedar sin leer y se avisa.
  Future<void> _marcarLeida(Alerta alerta) async {
    if (alerta.leida) return;
    final avisos = ScaffoldMessenger.of(context);
    _marcarLocal({alerta.id}, leida: true);
    try {
      await _servicio.marcarLeida(alerta.id);
    } on SesionVencida {
      if (mounted) _irAlLogin();
    } on ApiException {
      if (!mounted) return;
      _marcarLocal({alerta.id}, leida: false);
      avisos
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text('No pudimos marcarla como leída. Probá de nuevo.'),
          ),
        );
    }
  }

  Future<void> _marcarTodas() async {
    final ids = {
      for (final a in _alertas)
        if (!a.leida) a.id,
    };
    if (ids.isEmpty || _marcandoTodas) return;
    final avisos = ScaffoldMessenger.of(context)..hideCurrentSnackBar();
    setState(() => _marcandoTodas = true);
    _marcarLocal(ids, leida: true);
    try {
      final marcadas = await _servicio.marcarTodasLeidas();
      // El servidor marca todas las del usuario, aunque no estén en pantalla.
      final total = marcadas > ids.length ? marcadas : ids.length;
      avisos.showSnackBar(
        SnackBar(
          content: Text(
            total == 1
                ? 'Marcamos 1 notificación como leída.'
                : 'Marcamos $total notificaciones como leídas.',
          ),
        ),
      );
    } on SesionVencida {
      if (mounted) _irAlLogin();
    } on ApiException {
      if (mounted) _marcarLocal(ids, leida: false);
      avisos.showSnackBar(
        const SnackBar(
          content: Text(
            'No pudimos marcar las notificaciones. Probá de nuevo.',
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _marcandoTodas = false);
    }
  }

  void _irAlLogin() {
    Navigator.of(context).pushAndRemoveUntil(
      rutaAuth(LoginScreen(auth: widget.auth)),
      (_) => false,
    );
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

    final noLeidas = _noLeidas;
    return [
      SliverPadding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
        sliver: SliverList.list(
          children: [
            // Falló una recarga: la lista de antes sigue, con el aviso.
            if (_error != null) ...[
              AvisoError(_error!),
              const SizedBox(height: 8),
            ],
            Text(switch (noLeidas) {
              0 => 'Estás al día.',
              1 => 'Tenés 1 sin leer.',
              _ => 'Tenés $noLeidas sin leer.',
            }, style: const TextStyle(color: AppColors.texto2)),
            if (noLeidas > 0) ...[
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: _marcandoTodas ? null : _marcarTodas,
                icon: const Icon(LucideIcons.checkCheck, size: 18),
                label: const Text('Marcar todas como leídas'),
              ),
            ],
          ],
        ),
      ),
      SliverPadding(
        padding: EdgeInsets.fromLTRB(
          16,
          8,
          16,
          24 + MediaQuery.paddingOf(context).bottom,
        ),
        sliver: SliverList.separated(
          itemCount: _alertas.length,
          separatorBuilder: (_, _) => const SizedBox(height: 10),
          itemBuilder: (_, i) {
            final alerta = _alertas[i];
            return _ItemAlerta(
              key: ValueKey(alerta.id),
              alerta: alerta,
              alTocar: () => _tocar(alerta),
            );
          },
        ),
      ),
    ];
  }
}

/// Ícono y colores según el tipo, los mismos que la web (ItemAlerta.tsx).
/// Un tipo que no esté acá (si el backend suma uno) usa la campana.
const _estilos = {
  'nueva_solicitud_compra': (
    icono: LucideIcons.shoppingBag,
    fondo: Color(0xFFF0F9FF), // sky-50
    color: AppColors.azulProfundo,
  ),
  'solicitud_compra_aceptada': (
    icono: LucideIcons.circleCheck,
    fondo: Color(0xFFF0FDF4), // green-50
    color: Color(0xFF16A34A), // green-600
  ),
  'solicitud_compra_rechazada': (
    icono: LucideIcons.circleX,
    fondo: Color(0xFFFEF2F2), // red-50
    color: Color(0xFFDC2626), // red-600
  ),
  'solicitud_compra_cancelada': (
    icono: LucideIcons.ban,
    fondo: Color(0xFFF1F5F9), // slate-100
    color: Color(0xFF475569), // slate-600
  ),
  'nueva_resena': (
    icono: LucideIcons.star,
    fondo: Color(0xFFFFFBEB), // amber-50
    color: Color(0xFFD97706), // amber-600
  ),
  'denuncia_resuelta': (
    icono: LucideIcons.flag,
    fondo: Color(0xFFF1F5F9), // slate-100
    color: Color(0xFF475569), // slate-600
  ),
};

const _estiloGenerico = (
  icono: LucideIcons.bell,
  fondo: Color(0xFFF0F9FF), // sky-50
  color: AppColors.azulProfundo,
);

/// Una notificación. Sin leer: fondo celeste, texto en negrita y un punto
/// azul (que el lector de pantalla dice "Sin leer").
class _ItemAlerta extends StatelessWidget {
  const _ItemAlerta({super.key, required this.alerta, required this.alTocar});

  final Alerta alerta;
  final VoidCallback alTocar;

  static const _celeste = Color(0xFFF0F9FF); // sky-50

  @override
  Widget build(BuildContext context) {
    final estilo = _estilos[alerta.tipo] ?? _estiloGenerico;
    final leida = alerta.leida;

    return Card(
      color: leida ? Colors.white : _celeste,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: alTocar,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: leida ? estilo.fondo : Colors.white,
                  shape: BoxShape.circle,
                ),
                child: Icon(estilo.icono, size: 19, color: estilo.color),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      alerta.mensaje,
                      style: TextStyle(
                        color: leida ? AppColors.texto2 : AppColors.tinta,
                        fontWeight: leida ? FontWeight.w400 : FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      haceCuanto(alerta.fecha),
                      style: const TextStyle(
                        color: AppColors.texto2,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              if (!leida) ...[
                const SizedBox(width: 8),
                Semantics(
                  label: 'Sin leer',
                  child: Container(
                    margin: const EdgeInsets.only(top: 6),
                    width: 9,
                    height: 9,
                    decoration: const BoxDecoration(
                      color: AppColors.azul,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
              ],
            ],
          ),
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

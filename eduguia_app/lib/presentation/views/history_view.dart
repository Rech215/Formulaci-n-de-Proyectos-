import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/errors/domain_exception.dart';
import '../../core/errors/network_exceptions.dart';
import '../../core/theme/app_colors.dart';
import '../../domain/entities/tarea.dart';
import '../../domain/repositories/historial_repository.dart';
import '../../domain/usecases/edu_guia_use_cases.dart';
import '../../injection.dart';
import '../state/analysis_provider.dart';
import '../state/session_provider.dart';

class HistoryView extends StatefulWidget {
  const HistoryView({super.key});

  @override
  State<HistoryView> createState() => _HistoryViewState();
}

class _HistoryViewState extends State<HistoryView> {
  List<Tarea> _tareas = const <Tarea>[];
  bool _cargando = true;
  bool _desdeCache = false;
  String? _padreId;
  bool? _eraPremium;
  String? _error;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final session = context.watch<SessionProvider>();
    final padreId = session.padre?.id;
    final premium = session.esPremium;

    // Los gratuitos no tienen historial: no se le pide nada al servidor.
    if (!premium) {
      _padreId = padreId;
      _eraPremium = false;
      _tareas = const <Tarea>[];
      _error = null;
      _cargando = false;
      return;
    }

    if (padreId != null && (padreId != _padreId || _eraPremium != true)) {
      _padreId = padreId;
      _eraPremium = true;
      _cargar(padreId);
    }
  }

  /// El historial se lee del servidor (fuente de verdad). Si no hay conexión
  /// se muestra la última copia guardada en el teléfono.
  Future<void> _cargar(String padreId) async {
    setState(() {
      _cargando = true;
      _error = null;
    });

    final session = context.read<SessionProvider>();
    try {
      final tareas =
          await getIt<EduGuiaUseCases>().obtenerTareasPorPadre(padreId);
      try {
        await getIt<HistorialRepository>().reemplazar(padreId, tareas);
      } catch (_) {
        // La copia local es opcional.
      }
      if (!mounted || _padreId != padreId) return;
      setState(() {
        _tareas = tareas;
        _desdeCache = false;
        _cargando = false;
      });
    } on ServerException catch (error) {
      if (await session.manejarSesionExpirada(error)) return;
      if (error.esPremiumRequerido) {
        // El servidor dice que el plan ya no es Premium: se sincroniza.
        await session.recargar();
      }
      if (!mounted || _padreId != padreId) return;
      setState(() {
        _cargando = false;
        _error = error.message;
      });
    } on DomainException catch (error) {
      final copia = await _leerCopiaLocal(padreId);
      if (!mounted || _padreId != padreId) return;
      setState(() {
        _cargando = false;
        _tareas = copia;
        _desdeCache = copia.isNotEmpty;
        _error = copia.isEmpty ? error.message : null;
      });
    }
  }

  Future<List<Tarea>> _leerCopiaLocal(String padreId) async {
    try {
      return await getIt<HistorialRepository>().obtener(padreId);
    } catch (_) {
      return const <Tarea>[];
    }
  }

  Future<void> _eliminar(Tarea tarea) async {
    final padreId = _padreId;
    if (padreId == null) return;
    final confirmado = await _confirmar(
      titulo: 'Eliminar esta guía',
      mensaje: 'Se borrará de tu cuenta. Esta acción no se puede deshacer.',
      accion: 'Eliminar',
    );
    if (confirmado != true || !mounted) return;

    await _borrar(
      padreId,
      () => getIt<EduGuiaUseCases>().eliminarTarea(tarea.id),
      _tareas.where((item) => item.id != tarea.id).toList(growable: false),
      'Guía eliminada.',
    );
  }

  Future<void> _limpiar() async {
    final padreId = _padreId;
    if (padreId == null) return;
    final confirmado = await _confirmar(
      titulo: 'Borrar historial',
      mensaje: 'Se borrarán todas tus guías guardadas en tu cuenta. '
          'Esta acción no se puede deshacer.',
      accion: 'Borrar todo',
    );
    if (confirmado != true || !mounted) return;

    await _borrar(
      padreId,
      () => getIt<EduGuiaUseCases>().eliminarHistorial(padreId),
      const <Tarea>[],
      'Historial borrado.',
    );
  }

  /// Borra en el servidor y, si funcionó, actualiza la lista y la copia local.
  Future<void> _borrar(
    String padreId,
    Future<int> Function() accion,
    List<Tarea> restantes,
    String mensajeExito,
  ) async {
    final session = context.read<SessionProvider>();
    final messenger = ScaffoldMessenger.of(context);
    try {
      await accion();
      try {
        await getIt<HistorialRepository>().reemplazar(padreId, restantes);
      } catch (_) {
        // La copia local es opcional.
      }
      if (!mounted) return;
      setState(() => _tareas = restantes);
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(mensajeExito)));
      await session.recargar();
    } on DomainException catch (error) {
      if (await session.manejarSesionExpirada(error)) return;
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(error.message)));
    }
  }

  Future<bool?> _confirmar({
    required String titulo,
    required String mensaje,
    required String accion,
  }) {
    return showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(titulo),
        content: Text(mensaje),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: FilledButton.styleFrom(backgroundColor: AppColors.red600),
            child: Text(accion),
          ),
        ],
      ),
    );
  }

  void _abrir(Tarea tarea) {
    context.read<AnalysisProvider>().mostrarTarea(tarea);
    context.go('/result');
  }

  @override
  Widget build(BuildContext context) {
    final session = context.watch<SessionProvider>();
    if (!session.esPremium) return _buildPaywall();

    return RefreshIndicator(
      color: AppColors.brand600,
      onRefresh: () async {
        final padreId = _padreId;
        if (padreId != null) await _cargar(padreId);
      },
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
        children: <Widget>[
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  _buildEncabezado(),
                  if (_tareas.isNotEmpty && !_desdeCache && !_cargando)
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton.icon(
                        onPressed: _limpiar,
                        icon: const Icon(Icons.delete_sweep_outlined, size: 18),
                        label: const Text('Limpiar historial'),
                        style: TextButton.styleFrom(
                          foregroundColor: AppColors.red600,
                        ),
                      ),
                    ),
                  const SizedBox(height: 20),
                  if (_desdeCache && !_cargando)
                    const Padding(
                      padding: EdgeInsets.only(bottom: 12),
                      child: Text(
                        'Sin conexión: mostramos la última copia guardada.',
                        style: TextStyle(
                          color: AppColors.orange600,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  if (_cargando)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 48),
                      child: Center(
                        child: CircularProgressIndicator(
                          color: AppColors.brand600,
                        ),
                      ),
                    )
                  else if (_error != null)
                    _buildError()
                  else if (_tareas.isEmpty)
                    _buildVacio()
                  else
                    for (final tarea in _tareas)
                      _TarjetaHistorial(
                        tarea: tarea,
                        onTap: () => _abrir(tarea),
                        onEliminar: _desdeCache ? null : () => _eliminar(tarea),
                      ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPaywall() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
      children: <Widget>[
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 40),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(26),
                border: Border.all(color: AppColors.brand200),
              ),
              child: Column(
                children: <Widget>[
                  Container(
                    padding: const EdgeInsets.all(18),
                    decoration: const BoxDecoration(
                      color: AppColors.brand50,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.lock_outline,
                      size: 40,
                      color: AppColors.brand700,
                    ),
                  ),
                  const SizedBox(height: 18),
                  const Text(
                    'Historial exclusivo de Premium',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                      color: AppColors.slate900,
                      height: 1.2,
                    ),
                  ),
                  const SizedBox(height: 10),
                  const Text(
                    'Guardar y repasar las guías de tus tareas es un beneficio '
                    'del Plan Premium. Actualiza para conservar el método SEP y '
                    'las preguntas guía de cada escaneo.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: AppColors.slate500,
                      fontSize: 14,
                      height: 1.5,
                    ),
                  ),
                  const SizedBox(height: 20),
                  const _BeneficioPaywall(
                    icono: Icons.history_edu_outlined,
                    texto: 'Tus guías guardadas en tu cuenta',
                  ),
                  const _BeneficioPaywall(
                    icono: Icons.bolt_outlined,
                    texto: '10 escaneos al día sin anuncios',
                  ),
                  const _BeneficioPaywall(
                    icono: Icons.menu_book_outlined,
                    texto: 'Repasa el método SEP y las preguntas guía',
                  ),
                  const SizedBox(height: 24),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: () => context.go('/premium'),
                      icon: const Icon(
                        Icons.workspace_premium_outlined,
                        size: 20,
                      ),
                      label: const Text('Conocer Premium · \$69/mes'),
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextButton(
                    onPressed: () => context.go('/home'),
                    child: const Text('Volver al inicio'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildEncabezado() {
    return const Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          'HISTORIAL',
          style: TextStyle(
            color: AppColors.brand600,
            fontWeight: FontWeight.w700,
            letterSpacing: 1.2,
            fontSize: 12,
          ),
        ),
        SizedBox(height: 8),
        Text(
          'Tareas que ya acompañaste',
          style: TextStyle(
            color: AppColors.slate900,
            fontSize: 24,
            fontWeight: FontWeight.w800,
            height: 1.15,
          ),
        ),
        SizedBox(height: 6),
        Text(
          'Abre cualquier tarea para repasar el método SEP y las preguntas '
          'guía. Tus guías se guardan en tu cuenta Premium.',
          style: TextStyle(
            color: AppColors.slate500,
            fontSize: 14,
            height: 1.5,
          ),
        ),
      ],
    );
  }

  Widget _buildError() {
    return Row(
      children: <Widget>[
        const Icon(Icons.error_outline, color: AppColors.red600),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            _error ?? 'No se pudo cargar el historial.',
            style: const TextStyle(color: AppColors.red600),
          ),
        ),
        TextButton(
          onPressed: () {
            final padreId = _padreId;
            if (padreId != null) _cargar(padreId);
          },
          child: const Text('Reintentar'),
        ),
      ],
    );
  }

  Widget _buildVacio() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 44),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: AppColors.slate200),
      ),
      child: Column(
        children: <Widget>[
          Container(
            padding: const EdgeInsets.all(16),
            decoration: const BoxDecoration(
              color: AppColors.brand50,
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.history_edu_outlined,
              size: 40,
              color: AppColors.brand600,
            ),
          ),
          const SizedBox(height: 16),
          const Text(
            'Aún no hay tareas guardadas',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: AppColors.slate900,
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'Cuando analices una tarea aparecerá aquí para que puedas '
            'repasar las preguntas guía con tu hijo.',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: AppColors.slate500,
              fontSize: 14,
              height: 1.5,
            ),
          ),
          const SizedBox(height: 22),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: () => context.go('/escanear'),
              icon: const Icon(Icons.photo_camera_outlined, size: 20),
              label: const Text('Escanear una tarea'),
            ),
          ),
        ],
      ),
    );
  }
}

class _BeneficioPaywall extends StatelessWidget {
  const _BeneficioPaywall({required this.icono, required this.texto});

  final IconData icono;
  final String texto;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: <Widget>[
          Icon(icono, size: 18, color: AppColors.brand600),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              texto,
              style: const TextStyle(
                color: AppColors.slate700,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TarjetaHistorial extends StatelessWidget {
  const _TarjetaHistorial({
    required this.tarea,
    required this.onTap,
    this.onEliminar,
  });

  final Tarea tarea;
  final VoidCallback onTap;

  /// Null cuando no hay conexión (no se puede borrar en el servidor).
  final VoidCallback? onEliminar;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: AppColors.slate200),
            ),
            child: Row(
              children: <Widget>[
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: AppColors.brand50,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: const Icon(
                    Icons.menu_book_outlined,
                    color: AppColors.brand600,
                    size: 23,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        tarea.materia.isEmpty
                            ? 'Tarea analizada'
                            : tarea.materia,
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          color: AppColors.slate900,
                          fontSize: 14,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        <String>[
                          if (tarea.gradoTexto != null) tarea.gradoTexto!,
                          if (tarea.temaDetectado.isNotEmpty) tarea.temaDetectado,
                        ].join(' · '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: AppColors.slate500,
                          fontSize: 12,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        _formatearFecha(tarea.fechaCreacion),
                        style: const TextStyle(
                          color: AppColors.slate400,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ),
                if (onEliminar != null)
                  IconButton(
                    tooltip: 'Eliminar del historial',
                    onPressed: onEliminar,
                    icon: const Icon(Icons.delete_outline, size: 20),
                    color: AppColors.slate400,
                  )
                else
                  const Icon(Icons.chevron_right, color: AppColors.slate400),
              ],
            ),
          ),
        ),
      ),
    );
  }

  String _formatearFecha(DateTime fecha) {
    const meses = <String>[
      'ene',
      'feb',
      'mar',
      'abr',
      'may',
      'jun',
      'jul',
      'ago',
      'sep',
      'oct',
      'nov',
      'dic',
    ];
    final hora = fecha.hour.toString().padLeft(2, '0');
    final minuto = fecha.minute.toString().padLeft(2, '0');
    return '${fecha.day} ${meses[fecha.month - 1]} ${fecha.year} · '
        '$hora:$minuto';
  }
}

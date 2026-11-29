import 'dart:io';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../../core/errors/domain_exception.dart';
import '../../core/errors/network_exceptions.dart';
import '../../core/theme/app_colors.dart';
import '../../data/services/fotos_temporales_service.dart';
import '../../domain/services/image_editor_service.dart';
import '../../injection.dart';
import '../state/analysis_provider.dart';
import '../state/session_provider.dart';
import '../widgets/ad_interstitial.dart';
import '../widgets/error_info.dart';
import '../widgets/shimmer_loading.dart';

class ScanView extends StatefulWidget {
  const ScanView({super.key, this.tomarFoto});

  /// Solo para pruebas: reemplaza la cámara o la galería y devuelve la ruta
  /// de la foto. En la app se usa `image_picker`.
  final Future<String?> Function(ImageSource source)? tomarFoto;

  @override
  State<ScanView> createState() => _ScanViewState();
}

class _ScanViewState extends State<ScanView> {
  final ImagePicker _picker = ImagePicker();
  XFile? _imagen;
  String? _errorPicker;
  bool _isLoading = false;

  /// Grado de la tarea ("1" a "6"); null = "No sé" (opcional).
  String? _grado;

  /// Archivos que la cámara y el recorte dejan en la caché del teléfono.
  /// Se conservan solo mientras el papá está en esta pantalla, para poder
  /// reintentar un análisis fallido sin tomar la foto de nuevo. Se borran
  /// cuando el análisis sale bien, cuando el error no se arregla reintentando,
  /// al cambiar de foto, al salir de la pantalla y al cerrar la app.
  late final FotosTemporales _fotos = getIt<FotosTemporales>();

  @override
  void dispose() {
    _fotos.borrarTodas();
    super.dispose();
  }

  Future<void> _borrarFotos() => _fotos.borrarTodas();

  /// Un error se puede reintentar con la misma foto si su acción sugerida es
  /// "reintentar" (sin conexión, la IA tardó o falló, error del servidor…).
  /// Con un límite, una foto inválida o la sesión vencida no tiene sentido.
  static bool _sePuedeReintentar(DomainException? error) =>
      infoDeError(error).acciones.contains(AccionError.reintentar);

  Future<void> _descartarFoto() async {
    await _borrarFotos();
    if (!mounted) return;
    setState(() => _imagen = null);
  }

  Future<XFile?> _capturarYRecortar(ImageSource source) async {
    final String? ruta;
    if (widget.tomarFoto != null) {
      ruta = await widget.tomarFoto!(source);
    } else {
      final foto = await _picker.pickImage(
        source: source,
        maxWidth: 1200,
        maxHeight: 1200,
        imageQuality: 75,
      );
      ruta = foto?.path;
    }
    if (ruta == null) return null;
    await _fotos.registrar(ruta);

    final recortada = await getIt<ImageEditorService>().recortar(
      sourcePath: ruta,
    );
    if (recortada != null) await _fotos.registrar(recortada);
    return XFile(recortada ?? ruta);
  }

  Future<void> _seleccionar(ImageSource source) async {
    if (!context.read<SessionProvider>().puedeEscanearHoy) {
      _mostrarLimiteAlcanzado();
      return;
    }

    try {
      await _borrarFotos();
      final foto = await _capturarYRecortar(source);
      if (foto == null || !mounted) return;
      setState(() {
        _imagen = foto;
        _errorPicker = null;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _errorPicker = source == ImageSource.camera
            ? 'No se pudo acceder a la cámara. Verifica los permisos.'
            : 'No se pudo acceder a la galería. Verifica los permisos.';
      });
    }
  }

  /// Analiza la foto actual. En un [esReintento] no se vuelve a mostrar el
  /// anuncio: el papá ya lo vio para esta foto y el intento fallido no gastó
  /// cupo.
  Future<void> _analizar({bool esReintento = false}) async {
    if (_isLoading) return;

    final session = context.read<SessionProvider>();
    final analysis = context.read<AnalysisProvider>();
    final padre = session.padre;
    if (padre == null || _imagen == null) return;

    if (!session.puedeEscanearHoy) {
      _mostrarLimiteAlcanzado();
      return;
    }

    if (!session.esPremium && !esReintento) {
      final quierePremium = await showAdInterstitial(context);
      if (!mounted) return;
      if (quierePremium) {
        context.go('/premium');
        return;
      }
    }

    setState(() => _isLoading = true);
    var conservarFoto = false;

    try {
      await analysis.analizarTarea(
        padreId: padre.id,
        imagenPath: _imagen!.path,
        gradoEscolar: _grado,
      );

      if (analysis.estado == EstadoAnalisis.error) {
        final error = analysis.errorExcepcion;
        // Se conserva solo si reintentar con la misma foto puede funcionar.
        conservarFoto = _sePuedeReintentar(error);
        if (!conservarFoto) await _borrarFotos();

        if (await session.manejarSesionExpirada(error ?? Object())) return;
        if (error is ServerException &&
            (error.esLimiteDiario || error.code == 'LIMITE_FUERA_DE_ALCANCE')) {
          // El servidor es la fuente de verdad del cupo: se sincroniza.
          await session.recargar();
        }
        return;
      }

      // El análisis salió bien: la foto ya no se necesita.
      await _borrarFotos();
      if (!mounted) return;
      setState(() => _imagen = null);

      if (analysis.tareaActual == null) return;

      // Actualiza el cupo (y el historial si es Premium) desde el servidor.
      await session.recargar();
      if (!mounted) return;
      context.go('/result');
    } finally {
      if (!conservarFoto) await _borrarFotos();
      if (mounted) {
        setState(() {
          _isLoading = false;
          if (!conservarFoto) _imagen = null;
        });
      }
    }
  }

  void _mostrarLimiteAlcanzado() {
    final session = context.read<SessionProvider>();
    final mensaje = session.esPremium
        ? 'Ya usaste tus 10 escaneos Premium de hoy. Vuelve mañana.'
        : 'Ya usaste tus 2 escaneos gratis de hoy. '
            'Premium te da 10 escaneos al día.';

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(mensaje),
          action: session.esPremium
              ? null
              : SnackBarAction(
                  label: 'Ver Premium',
                  onPressed: () => context.go('/premium'),
                ),
        ),
      );
  }

  void _reiniciar() {
    context.read<AnalysisProvider>().reiniciar();
    _borrarFotos();
    setState(() {
      _imagen = null;
      _errorPicker = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Consumer2<AnalysisProvider, SessionProvider>(
      builder: (context, analysis, session, _) {
        return ListView(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
          children: <Widget>[
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 680),
                child: Column(
                  children: <Widget>[
                    _buildEncabezado(session),
                    const SizedBox(height: 20),
                    if (analysis.estado == EstadoAnalisis.analizando)
                      _buildAnalizando()
                    else if (analysis.estado == EstadoAnalisis.error)
                      _buildError(analysis, session)
                    else if (!session.puedeEscanearHoy && _imagen == null)
                      _buildLimiteAlcanzado(session)
                    else if (_imagen == null)
                      _buildEstadoVacio()
                    else
                      _buildPreview(session),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildEncabezado(SessionProvider session) {
    return Column(
      children: <Widget>[
        const Text(
          'ESCANEAR TAREA',
          style: TextStyle(
            color: AppColors.brand600,
            fontWeight: FontWeight.w700,
            letterSpacing: 1.2,
            fontSize: 12,
          ),
        ),
        const SizedBox(height: 8),
        const Text(
          'Enfoca la tarea completa',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: AppColors.slate900,
            fontSize: 24,
            fontWeight: FontWeight.w800,
            height: 1.15,
          ),
        ),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          decoration: BoxDecoration(
            color: session.puedeEscanearHoy
                ? session.esPremium
                    ? AppColors.brand50
                    : AppColors.yellow100
                : AppColors.red100,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(
                session.puedeEscanearHoy
                    ? session.esPremium
                        ? Icons.bolt_outlined
                        : Icons.campaign_outlined
                    : Icons.lock_clock_outlined,
                size: 16,
                color: !session.puedeEscanearHoy
                    ? AppColors.red600
                    : session.esPremium
                        ? AppColors.brand600
                        : AppColors.yellow600,
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  !session.puedeEscanearHoy
                      ? 'Límite de hoy alcanzado'
                      : session.esPremium
                          ? '10 escaneos al día · quedan '
                              '${session.escaneosRestantesHoy}'
                          : '2 escaneos al día · quedan '
                              '${session.escaneosRestantesHoy}',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: !session.puedeEscanearHoy
                        ? AppColors.red600
                        : session.esPremium
                            ? AppColors.brand700
                            : AppColors.yellow600,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildLimiteAlcanzado(SessionProvider session) {
    final premium = session.esPremium;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 40),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(26),
        border: Border.all(color: AppColors.slate200),
      ),
      child: Column(
        children: <Widget>[
          Container(
            padding: const EdgeInsets.all(18),
            decoration: const BoxDecoration(
              color: AppColors.red100,
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.lock_clock_outlined,
              size: 40,
              color: AppColors.red600,
            ),
          ),
          const SizedBox(height: 18),
          Text(
            premium
                ? 'Ya usaste tus 10 escaneos de hoy'
                : 'Ya usaste tus 2 escaneos gratis de hoy',
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              color: AppColors.slate900,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            premium
                ? 'Tu cuota Premium se renueva mañana. Mientras tanto, puedes '
                    'repasar tus guías guardadas en el historial.'
                : 'Tu cuota gratuita se reinicia mañana. Con Premium obtienes '
                    '10 escaneos al día, sin anuncios y con historial de guías '
                    'exclusivo.',
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: AppColors.slate500,
              fontSize: 14,
              height: 1.5,
            ),
          ),
          const SizedBox(height: 24),
          if (!premium)
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: () => context.go('/premium'),
                icon: const Icon(Icons.workspace_premium_outlined, size: 20),
                label: const Text('Conocer Premium · 10 al día'),
              ),
            )
          else
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: () => context.go('/history'),
                icon: const Icon(Icons.history_edu_outlined, size: 20),
                label: const Text('Ver mi historial'),
              ),
            ),
          if (!premium) ...<Widget>[
            const SizedBox(height: 8),
            TextButton(
              onPressed: () => context.go('/home'),
              child: const Text('Volver al inicio'),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildEstadoVacio() {
    return Column(
      children: <Widget>[
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 44),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(26),
            border: Border.all(color: AppColors.slate200),
          ),
          child: Column(
            children: <Widget>[
              Container(
                width: 92,
                height: 92,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: <Color>[AppColors.brand600, AppColors.brand400],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(28),
                  boxShadow: <BoxShadow>[
                    BoxShadow(
                      color: AppColors.brand500.withAlpha(77),
                      blurRadius: 24,
                      offset: const Offset(0, 10),
                    ),
                  ],
                ),
                child: const Icon(
                  Icons.document_scanner_outlined,
                  size: 44,
                  color: Colors.white,
                ),
              ),
              const SizedBox(height: 22),
              const Text(
                'Toma una foto de la tarea',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: AppColors.slate900,
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'Procura buena luz, captura toda la instrucción y evita '
                'sombras. Después podrás recortar la imagen.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: AppColors.slate500,
                  fontSize: 14,
                  height: 1.5,
                ),
              ),
              const SizedBox(height: 24),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: () => _seleccionar(ImageSource.camera),
                  icon: const Icon(Icons.photo_camera_outlined),
                  label: const Text('Abrir cámara'),
                ),
              ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () => _seleccionar(ImageSource.gallery),
                  icon: const Icon(Icons.photo_library_outlined),
                  label: const Text('Elegir de la galería'),
                ),
              ),
            ],
          ),
        ),
        if (_errorPicker != null) ...<Widget>[
          const SizedBox(height: 12),
          _MensajeError(texto: _errorPicker!),
        ],
      ],
    );
  }

  Widget _buildPreview(SessionProvider session) {
    return Column(
      children: <Widget>[
        ClipRRect(
          borderRadius: BorderRadius.circular(22),
          child: Container(
            width: double.infinity,
            constraints: const BoxConstraints(maxHeight: 420),
            color: AppColors.slate100,
            child: Image.file(
              File(_imagen!.path),
              fit: BoxFit.contain,
              errorBuilder: (context, error, stack) => const SizedBox(
                height: 220,
                child: Center(
                  child: Icon(
                    Icons.broken_image_outlined,
                    size: 48,
                    color: AppColors.slate400,
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 14),
        _SelectorGrado(
          seleccionado: _grado,
          habilitado: !_isLoading,
          onCambio: (grado) => setState(() => _grado = grado),
        ),
        const SizedBox(height: 16),
        Row(
          children: <Widget>[
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _isLoading ? null : _descartarFoto,
                icon: const Icon(Icons.refresh, size: 18),
                label: const Text('Cambiar'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              flex: 2,
              child: FilledButton.icon(
                onPressed: _isLoading ? null : _analizar,
                icon: _isLoading
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.auto_awesome, size: 20),
                label: Text(_isLoading ? 'Analizando...' : 'Analizar tarea'),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildAnalizando() {
    return Column(
      children: <Widget>[
        if (_imagen != null)
          Opacity(
            opacity: 0.35,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(20),
              child: Container(
                width: double.infinity,
                constraints: const BoxConstraints(maxHeight: 220),
                color: AppColors.slate100,
                child: Image.file(
                  File(_imagen!.path),
                  fit: BoxFit.contain,
                  errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                ),
              ),
            ),
          ),
        const SizedBox(height: 24),
        const Text(
          'Analizando la tarea...',
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w800,
            color: AppColors.slate900,
          ),
        ),
        const SizedBox(height: 8),
        const Text(
          'Preparando la guía: qué está aprendiendo, un ejemplo\n'
          'parecido y preguntas para tu hijo. Puede tardar hasta un minuto.',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: AppColors.slate500,
            fontSize: 14,
            height: 1.5,
          ),
        ),
        const SizedBox(height: 20),
        const AnalysisLoadingSkeleton(),
      ],
    );
  }

  Widget _buildError(AnalysisProvider analysis, SessionProvider session) {
    final info = infoDeError(
      analysis.errorExcepcion,
      esPremium: session.esPremium,
    );
    final conFoto = _imagen != null;
    final acciones = <AccionError>[
      ...info.acciones,
      if (conFoto && !info.acciones.contains(AccionError.nuevaFoto))
        AccionError.nuevaFoto,
    ];

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: info.color.withAlpha(77)),
      ),
      child: Column(
        children: <Widget>[
          if (conFoto) ...<Widget>[
            ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: Container(
                width: double.infinity,
                constraints: const BoxConstraints(maxHeight: 160),
                color: AppColors.slate100,
                child: Image.file(
                  File(_imagen!.path),
                  fit: BoxFit.contain,
                  errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                ),
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Guardamos la foto solo mientras estás aquí, para que puedas '
              'reintentar sin tomarla de nuevo.',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.slate500, fontSize: 12),
            ),
            const SizedBox(height: 16),
          ],
          Icon(info.icono, color: info.color, size: 42),
          const SizedBox(height: 14),
          Text(
            info.titulo,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: AppColors.slate900,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            info.mensaje,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: AppColors.slate600,
              fontSize: 14,
              height: 1.5,
            ),
          ),
          const SizedBox(height: 20),
          for (var i = 0; i < acciones.length; i++) ...<Widget>[
            if (i > 0) const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: i == 0
                  ? FilledButton.icon(
                      onPressed: () => _ejecutarAccion(acciones[i]),
                      icon: Icon(
                        iconoDeAccion(acciones[i], conFotoGuardada: conFoto),
                        size: 18,
                      ),
                      label: Text(
                        textoDeAccion(acciones[i], conFotoGuardada: conFoto),
                      ),
                    )
                  : OutlinedButton.icon(
                      onPressed: () => _ejecutarAccion(acciones[i]),
                      icon: Icon(
                        iconoDeAccion(acciones[i], conFotoGuardada: conFoto),
                        size: 18,
                      ),
                      label: Text(
                        textoDeAccion(acciones[i], conFotoGuardada: conFoto),
                      ),
                    ),
            ),
          ],
        ],
      ),
    );
  }

  void _ejecutarAccion(AccionError accion) {
    if (accion == AccionError.reintentar && _imagen != null) {
      // Reintenta con la misma foto, sin volver a tomarla.
      context.read<AnalysisProvider>().reiniciar();
      _analizar(esReintento: true);
      return;
    }

    // Cualquier otra acción sale del flujo de esta foto: se borra.
    _reiniciar();
    switch (accion) {
      case AccionError.reintentar:
      case AccionError.nuevaFoto:
        break; // Vuelve a la pantalla para tomar o elegir otra foto.
      case AccionError.premium:
        context.go('/premium');
      case AccionError.inicio:
        context.go('/home');
      case AccionError.historial:
        context.go('/history');
      case AccionError.iniciarSesion:
        context.go('/login');
    }
  }
}

/// "¿De qué grado es la tarea?" (opcional, 1° a 6°).
class _SelectorGrado extends StatelessWidget {
  const _SelectorGrado({
    required this.seleccionado,
    required this.habilitado,
    required this.onCambio,
  });

  final String? seleccionado;
  final bool habilitado;
  final ValueChanged<String?> onCambio;

  static const List<String> _grados = <String>['1', '2', '3', '4', '5', '6'];

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.slate200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const Text(
            '¿De qué grado es la tarea?',
            style: TextStyle(
              fontWeight: FontWeight.w700,
              fontSize: 14,
              color: AppColors.slate900,
            ),
          ),
          const SizedBox(height: 2),
          const Text(
            'Opcional: ayuda a que la guía sea más precisa.',
            style: TextStyle(color: AppColors.slate500, fontSize: 12),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: <Widget>[
              ChoiceChip(
                label: const Text('No sé'),
                selected: seleccionado == null,
                onSelected: habilitado ? (_) => onCambio(null) : null,
              ),
              for (final grado in _grados)
                ChoiceChip(
                  label: Text('$grado°'),
                  tooltip: '$grado° de primaria',
                  selected: seleccionado == grado,
                  onSelected: habilitado
                      ? (activo) => onCambio(activo ? grado : null)
                      : null,
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MensajeError extends StatelessWidget {
  const _MensajeError({required this.texto});

  final String texto;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.red100,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: <Widget>[
          const Icon(Icons.warning_amber, color: AppColors.red600, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              texto,
              style: const TextStyle(color: AppColors.red600, fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }
}

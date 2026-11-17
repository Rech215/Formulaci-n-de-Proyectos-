import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_colors.dart';
import '../../domain/entities/tarea.dart';
import '../state/analysis_provider.dart';
import '../state/session_provider.dart';

/// Guía de la tarea como un mini documento para leer en el celular:
/// una tarjeta por sección, títulos claros y listas cortas.
class ResultView extends StatelessWidget {
  const ResultView({super.key});

  @override
  Widget build(BuildContext context) {
    return Consumer2<AnalysisProvider, SessionProvider>(
      builder: (context, analysis, session, _) {
        final tarea = analysis.tareaActual;

        if (tarea == null) return const _SinResultado();
        if (tarea.fueraDeAlcance) return _FueraDeAlcance(mensaje: tarea.mensaje);

        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
          children: <Widget>[
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 700),
                child: _Guia(tarea: tarea, esPremium: session.esPremium),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _Guia extends StatelessWidget {
  const _Guia({required this.tarea, required this.esPremium});

  final Tarea tarea;
  final bool esPremium;

  @override
  Widget build(BuildContext context) {
    final papa = tarea.paraElPapa;
    final ejemplo = tarea.ejemploParecido;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        _Encabezado(tarea: tarea),
        const SizedBox(height: 12),
        const _ReglaDeOro(),
        if (papa.queEstaAprendiendo.isNotEmpty)
          _Seccion(
            icono: Icons.lightbulb_outline,
            titulo: 'Lo que está aprendiendo',
            color: AppColors.brand600,
            child: _Parrafo(papa.queEstaAprendiendo),
          ),
        if (papa.comoLoEnsenaLaEscuela.isNotEmpty)
          _Seccion(
            icono: Icons.school_outlined,
            titulo: 'Cómo lo enseñan en la escuela',
            color: AppColors.green600,
            child: _Parrafo(papa.comoLoEnsenaLaEscuela),
          ),
        if (papa.erroresComunes.isNotEmpty)
          _Seccion(
            icono: Icons.report_gmailerrorred_outlined,
            titulo: 'Errores comunes',
            color: AppColors.orange600,
            child: _Vinetas(papa.erroresComunes, color: AppColors.orange600),
          ),
        if (ejemplo.planteamiento.isNotEmpty)
          _Seccion(
            icono: Icons.calculate_outlined,
            titulo: 'Ejemplo parecido resuelto',
            subtitulo: 'Con otros números, para que vea el camino sin copiar.',
            color: AppColors.brand700,
            child: _EjemploResuelto(ejemplo: ejemplo),
          ),
        if (tarea.ejercicios.isNotEmpty)
          _Seccion(
            icono: Icons.assignment_outlined,
            titulo: 'Ejercicios de la foto',
            subtitulo: 'Pistas y preguntas para que tu hijo llegue solo a la '
                'respuesta.',
            color: AppColors.brand600,
            child: Column(
              children: <Widget>[
                for (var i = 0; i < tarea.ejercicios.length; i++)
                  _Ejercicio(
                    numero: i + 1,
                    ejercicio: tarea.ejercicios[i],
                    abierto: i == 0,
                  ),
              ],
            ),
          ),
        if (tarea.paraElNino.isNotEmpty) _ParaTuHijo(texto: tarea.paraElNino),
        if (!esPremium) ...<Widget>[
          const SizedBox(height: 12),
          const _InvitacionPremium(),
        ],
        const SizedBox(height: 20),
        FilledButton.icon(
          onPressed: () {
            context.read<AnalysisProvider>().reiniciar();
            context.go('/escanear');
          },
          icon: const Icon(Icons.document_scanner_outlined),
          label: const Text('Escanear otra tarea'),
        ),
        const SizedBox(height: 8),
        Row(
          children: <Widget>[
            if (esPremium) ...<Widget>[
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => context.go('/history'),
                  icon: const Icon(Icons.history_edu_outlined),
                  label: const Text('Historial'),
                ),
              ),
              const SizedBox(width: 10),
            ],
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => context.go('/home'),
                icon: const Icon(Icons.home_outlined),
                label: const Text('Inicio'),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _Encabezado extends StatelessWidget {
  const _Encabezado({required this.tarea});

  final Tarea tarea;

  @override
  Widget build(BuildContext context) {
    final grado = tarea.gradoTexto ??
        (tarea.gradoEstimado.isEmpty ? null : tarea.gradoEstimado);

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppColors.slate200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: <Widget>[
              const _Etiqueta(
                texto: 'Guía lista',
                icono: Icons.check_circle,
                fondo: AppColors.green100,
                color: AppColors.green600,
              ),
              if (tarea.materia.isNotEmpty)
                _Etiqueta(
                  texto: tarea.materia,
                  fondo: AppColors.brand50,
                  color: AppColors.brand700,
                ),
              if (grado != null)
                _Etiqueta(
                  texto: grado,
                  fondo: AppColors.slate100,
                  color: AppColors.slate700,
                ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            tarea.tema.isEmpty ? 'Guía de la tarea' : tarea.tema,
            style: const TextStyle(
              fontSize: 21,
              fontWeight: FontWeight.w800,
              color: AppColors.slate900,
              height: 1.2,
            ),
          ),
          if (tarea.mensaje.isNotEmpty) ...<Widget>[
            const SizedBox(height: 8),
            Text(
              tarea.mensaje,
              style: const TextStyle(
                color: AppColors.slate600,
                fontSize: 14,
                height: 1.5,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _ReglaDeOro extends StatelessWidget {
  const _ReglaDeOro();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.yellow100,
        borderRadius: BorderRadius.circular(16),
      ),
      child: const Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Icon(Icons.shield_outlined, color: AppColors.yellow600, size: 20),
          SizedBox(width: 10),
          Expanded(
            child: Text(
              'Regla de oro: no le des la respuesta. Valida su intento y '
              'pregúntale "¿cómo podrías comprobarlo?".',
              style: TextStyle(color: AppColors.slate700, fontSize: 13, height: 1.45),
            ),
          ),
        ],
      ),
    );
  }
}

/// Tarjeta de una sección del documento.
class _Seccion extends StatelessWidget {
  const _Seccion({
    required this.icono,
    required this.titulo,
    required this.color,
    required this.child,
    this.subtitulo,
  });

  final IconData icono;
  final String titulo;
  final String? subtitulo;
  final Color color;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: AppColors.slate200),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: color.withAlpha(26),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(icono, color: color, size: 20),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(
                      titulo,
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 16,
                        color: AppColors.slate900,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            if (subtitulo != null) ...<Widget>[
              const SizedBox(height: 6),
              Text(
                subtitulo!,
                style: const TextStyle(color: AppColors.slate500, fontSize: 12, height: 1.4),
              ),
            ],
            const SizedBox(height: 12),
            child,
          ],
        ),
      ),
    );
  }
}

class _Parrafo extends StatelessWidget {
  const _Parrafo(this.texto);

  final String texto;

  @override
  Widget build(BuildContext context) {
    return Text(
      texto,
      style: const TextStyle(color: AppColors.slate700, fontSize: 15, height: 1.55),
    );
  }
}

class _Vinetas extends StatelessWidget {
  const _Vinetas(this.items, {this.color = AppColors.brand600});

  final List<String> items;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        for (final item in items)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Padding(
                  padding: const EdgeInsets.only(top: 7),
                  child: Container(
                    width: 7,
                    height: 7,
                    decoration: BoxDecoration(color: color, shape: BoxShape.circle),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(child: _Parrafo(item)),
              ],
            ),
          ),
      ],
    );
  }
}

class _ListaNumerada extends StatelessWidget {
  const _ListaNumerada(this.items, {this.color = AppColors.brand700});

  final List<String> items;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        for (var i = 0; i < items.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Container(
                  width: 26,
                  height: 26,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: color.withAlpha(26),
                    shape: BoxShape.circle,
                  ),
                  child: Text(
                    '${i + 1}',
                    style: TextStyle(
                      color: color,
                      fontWeight: FontWeight.w800,
                      fontSize: 13,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 3),
                    child: _Parrafo(items[i]),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _EjemploResuelto extends StatelessWidget {
  const _EjemploResuelto({required this.ejemplo});

  final EjemploParecido ejemplo;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppColors.brand50,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Text(
            ejemplo.planteamiento,
            style: const TextStyle(
              color: AppColors.brand800,
              fontSize: 15,
              fontWeight: FontWeight.w700,
              height: 1.45,
            ),
          ),
        ),
        if (ejemplo.pasos.isNotEmpty) ...<Widget>[
          const SizedBox(height: 12),
          _ListaNumerada(ejemplo.pasos),
        ],
      ],
    );
  }
}

class _Ejercicio extends StatelessWidget {
  const _Ejercicio({
    required this.numero,
    required this.ejercicio,
    required this.abierto,
  });

  final int numero;
  final EjercicioGuia ejercicio;
  final bool abierto;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: AppColors.slate50,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: AppColors.slate200),
        ),
        child: Theme(
          data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
          child: ExpansionTile(
            initiallyExpanded: abierto,
            tilePadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
            childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
            expandedCrossAxisAlignment: CrossAxisAlignment.start,
            title: Text(
              'Ejercicio $numero',
              style: const TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 15,
                color: AppColors.slate900,
              ),
            ),
            subtitle: ejercicio.queSePide.isEmpty
                ? null
                : Text(
                    ejercicio.queSePide,
                    maxLines: abierto ? null : 2,
                    style: const TextStyle(color: AppColors.slate600, fontSize: 13, height: 1.4),
                  ),
            children: <Widget>[
              if (ejercicio.pistas.isNotEmpty) ...<Widget>[
                const _Subtitulo(icono: Icons.tips_and_updates_outlined, texto: 'Pistas'),
                _Vinetas(ejercicio.pistas, color: AppColors.green600),
              ],
              if (ejercicio.preguntasGuia.isNotEmpty) ...<Widget>[
                const SizedBox(height: 4),
                const _Subtitulo(
                  icono: Icons.chat_bubble_outline,
                  texto: 'Pregúntale a tu hijo',
                ),
                _ListaNumerada(ejercicio.preguntasGuia, color: AppColors.brand600),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _Subtitulo extends StatelessWidget {
  const _Subtitulo({required this.icono, required this.texto});

  final IconData icono;
  final String texto;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: <Widget>[
          Icon(icono, size: 16, color: AppColors.slate500),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              texto,
              style: const TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 13,
                color: AppColors.slate600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ParaTuHijo extends StatelessWidget {
  const _ParaTuHijo({required this.texto});

  final String texto;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: <Color>[AppColors.brand600, AppColors.brand400],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            const Row(
              children: <Widget>[
                Icon(Icons.favorite_outline, color: Colors.white, size: 20),
                SizedBox(width: 8),
                Text(
                  'Para tu hijo',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                    fontSize: 16,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              texto,
              style: const TextStyle(color: Colors.white, fontSize: 15, height: 1.5),
            ),
          ],
        ),
      ),
    );
  }
}

class _InvitacionPremium extends StatelessWidget {
  const _InvitacionPremium();

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: () => context.go('/premium'),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppColors.brand50,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.brand200),
        ),
        child: const Row(
          children: <Widget>[
            Icon(Icons.workspace_premium_outlined, color: AppColors.brand700),
            SizedBox(width: 10),
            Expanded(
              child: Text(
                'Con Premium guardas tus guías, tienes 10 análisis al día y '
                'sin anuncios por \$69 al mes.',
                style: TextStyle(
                  color: AppColors.brand700,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            Icon(Icons.chevron_right, color: AppColors.brand700),
          ],
        ),
      ),
    );
  }
}

class _Etiqueta extends StatelessWidget {
  const _Etiqueta({
    required this.texto,
    required this.fondo,
    required this.color,
    this.icono,
  });

  final String texto;
  final Color fondo;
  final Color color;
  final IconData? icono;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: fondo,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (icono != null) ...<Widget>[
            Icon(icono, color: color, size: 14),
            const SizedBox(width: 4),
          ],
          Text(
            texto,
            style: TextStyle(color: color, fontWeight: FontWeight.w700, fontSize: 12),
          ),
        ],
      ),
    );
  }
}

class _SinResultado extends StatelessWidget {
  const _SinResultado();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            const Icon(Icons.menu_book_outlined, size: 52, color: AppColors.brand600),
            const SizedBox(height: 16),
            const Text(
              'No hay un resultado para mostrar',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: AppColors.slate900,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Escanea una tarea o elige una del historial.',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.slate500),
            ),
            const SizedBox(height: 20),
            FilledButton(
              onPressed: () => context.go('/escanear'),
              child: const Text('Escanear tarea'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Aviso amable cuando la foto no es de Matemáticas o Razonamiento lógico de
/// primaria. Este intento no gastó ninguno de los análisis del día.
class _FueraDeAlcance extends StatelessWidget {
  const _FueraDeAlcance({required this.mensaje});

  final String mensaje;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
      children: <Widget>[
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 36),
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
                      Icons.lightbulb_outline,
                      size: 40,
                      color: AppColors.brand700,
                    ),
                  ),
                  const SizedBox(height: 18),
                  const Text(
                    'Esta foto no es de nuestra especialidad',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      color: AppColors.slate900,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    mensaje.isEmpty
                        ? 'Por ahora EduGuía ayuda con Matemáticas y '
                            'Razonamiento lógico de 1° a 6° de primaria.'
                        : mensaje,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: AppColors.slate600,
                      fontSize: 14,
                      height: 1.5,
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Este intento no se descontó de tus análisis de hoy.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: AppColors.green600,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 22),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: () {
                        context.read<AnalysisProvider>().reiniciar();
                        context.go('/escanear');
                      },
                      icon: const Icon(Icons.document_scanner_outlined),
                      label: const Text('Escanear otra foto'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

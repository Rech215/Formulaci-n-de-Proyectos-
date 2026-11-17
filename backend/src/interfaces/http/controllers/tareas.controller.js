import {
  serializarConsulta,
  serializarFueraDeAlcance,
} from '../../../application/serializers.js';
import { AppError, NoEncontradoError } from '../../../domain/errors.js';

export function crearTareasController({
  tareaService,
  suscripcionService,
  consultaRepository,
}) {
  return {
    async analizar(req, res) {
      const imagen = req.file?.buffer;

      try {
        if (!imagen) {
          throw new AppError('Necesitamos la foto de la tarea para analizarla.', {
            status: 422,
            code: 'IMAGEN_REQUERIDA',
          });
        }

        const gradoEscolar = req.body?.gradoEscolar ?? null;
        const resultado = await tareaService.analizar({
          padre: req.padre,
          gradoEscolar,
          imagen,
          mimeType: req.file.mimetype,
        });

        const suscripcion = await suscripcionService.obtener(req.padre._id);

        if (resultado.fueraDeAlcance) {
          // 200: no se creó ninguna guía, no se guardó y no gastó cupo.
          return res.status(200).json({
            tarea: serializarFueraDeAlcance(resultado.guia, { gradoEscolar }),
            suscripcion,
          });
        }

        return res.status(201).json({
          tarea: serializarConsulta(resultado.consulta),
          suscripcion,
        });
      } finally {
        if (Buffer.isBuffer(imagen)) {
          imagen.fill(0);
        }
      }
    },

    /** Historial (solo Premium; la ruta exige el plan antes de llegar aquí). */
    async listar(req, res) {
      const limite = Math.min(Math.max(Number(req.query.limite) || 50, 1), 100);
      const salto = Math.max(Number(req.query.salto) || 0, 0);

      const consultas = await consultaRepository.listarPorPadre(
        req.padre._id,
        { limite, salto },
      );

      return res.json({ tareas: consultas.map(serializarConsulta) });
    },

    async obtener(req, res) {
      const consulta = await consultaRepository.buscarPorIdYPadre(
        req.params.tareaId,
        req.padre._id,
      );

      if (!consulta) {
        throw new NoEncontradoError('No encontramos esa guía en tu historial.');
      }

      return res.json({ tarea: serializarConsulta(consulta) });
    },

    /** Borra una guía del historial (solo su dueño). */
    async eliminar(req, res) {
      const eliminadas = await consultaRepository.eliminarPorIdYPadre(
        req.params.tareaId,
        req.padre._id,
      );
      if (eliminadas === 0) {
        throw new NoEncontradoError('No encontramos esa guía en tu historial.');
      }
      return res.json({ eliminadas });
    },

    /** Borra todo el historial del papá autenticado. */
    async eliminarTodas(req, res) {
      const eliminadas = await consultaRepository.eliminarPorPadre(req.padre._id);
      return res.json({ eliminadas });
    },

    async resumen(req, res) {
      const totalGuias = await consultaRepository.contarPorPadre(req.padre._id);
      const resumen = await suscripcionService.resumen(req.padre, { totalGuias });
      return res.json({ resumen });
    },
  };
}

import '../entities/padre.dart';
import '../entities/resumen_uso.dart';
import '../entities/suscripcion.dart';
import '../entities/tarea.dart';
import '../repositories/edu_guia_repository.dart';

class RegistrarPadre {
  const RegistrarPadre(this._repository);

  final BaseEduGuiaRepository _repository;

  Future<Padre> call({
    required String nombre,
    required String correo,
    required String password,
  }) {
    return _repository.registrarPadre(
      nombre: nombre,
      correo: correo,
      password: password,
    );
  }
}

class IniciarSesion {
  const IniciarSesion(this._repository);

  final BaseEduGuiaRepository _repository;

  Future<Padre> call({required String correo, required String password}) {
    return _repository.iniciarSesion(correo: correo, password: password);
  }
}

class RestaurarSesion {
  const RestaurarSesion(this._repository);

  final BaseEduGuiaRepository _repository;

  Future<Padre?> call() => _repository.restaurarSesion();
}

class CerrarSesion {
  const CerrarSesion(this._repository);

  final BaseEduGuiaRepository _repository;

  Future<void> call() => _repository.cerrarSesion();
}

class ObtenerPadre {
  const ObtenerPadre(this._repository);

  final BaseEduGuiaRepository _repository;

  Future<Padre> call(String padreId) => _repository.obtenerPadre(padreId);
}

class AnalizarTarea {
  const AnalizarTarea(this._repository);

  final BaseEduGuiaRepository _repository;

  Future<Tarea> call({
    required String padreId,
    required String imagenPath,
    String? gradoEscolar,
  }) {
    return _repository.analizarTarea(
      padreId: padreId,
      imagenPath: imagenPath,
      gradoEscolar: gradoEscolar,
    );
  }
}

class ObtenerTareasPorPadre {
  const ObtenerTareasPorPadre(this._repository);

  final BaseEduGuiaRepository _repository;

  Future<List<Tarea>> call(String padreId) {
    return _repository.obtenerTareasPorPadre(padreId);
  }
}

class ObtenerTarea {
  const ObtenerTarea(this._repository);

  final BaseEduGuiaRepository _repository;

  Future<Tarea> call(String tareaId) => _repository.obtenerTarea(tareaId);
}

class EliminarTarea {
  const EliminarTarea(this._repository);

  final BaseEduGuiaRepository _repository;

  Future<int> call(String tareaId) => _repository.eliminarTarea(tareaId);
}

class EliminarHistorial {
  const EliminarHistorial(this._repository);

  final BaseEduGuiaRepository _repository;

  Future<int> call(String padreId) => _repository.eliminarHistorial(padreId);
}

class ObtenerSuscripcion {
  const ObtenerSuscripcion(this._repository);

  final BaseEduGuiaRepository _repository;

  Future<Suscripcion> call(String padreId) {
    return _repository.obtenerSuscripcion(padreId);
  }
}

class ValidarSuscripcion {
  const ValidarSuscripcion(this._repository);

  final BaseEduGuiaRepository _repository;

  Future<Suscripcion> call() => _repository.validarSuscripcion();
}

class ActualizarPlan {
  const ActualizarPlan(this._repository);

  final BaseEduGuiaRepository _repository;

  Future<Suscripcion> call(String padreId, TipoPlan nuevoPlan) {
    return _repository.actualizarPlan(padreId, nuevoPlan);
  }
}

class CancelarSuscripcion {
  const CancelarSuscripcion(this._repository);

  final BaseEduGuiaRepository _repository;

  Future<Suscripcion> call(String padreId) {
    return _repository.cancelarSuscripcion(padreId);
  }
}

class ObtenerResumenUso {
  const ObtenerResumenUso(this._repository);

  final BaseEduGuiaRepository _repository;

  Future<ResumenUso> call(String padreId) {
    return _repository.obtenerResumenUso(padreId);
  }
}

class EduGuiaUseCases {
  EduGuiaUseCases(BaseEduGuiaRepository repository)
      : registrarPadre = RegistrarPadre(repository),
        iniciarSesion = IniciarSesion(repository),
        restaurarSesion = RestaurarSesion(repository),
        cerrarSesion = CerrarSesion(repository),
        obtenerPadre = ObtenerPadre(repository),
        analizarTarea = AnalizarTarea(repository),
        obtenerTareasPorPadre = ObtenerTareasPorPadre(repository),
        obtenerTarea = ObtenerTarea(repository),
        eliminarTarea = EliminarTarea(repository),
        eliminarHistorial = EliminarHistorial(repository),
        obtenerSuscripcion = ObtenerSuscripcion(repository),
        validarSuscripcion = ValidarSuscripcion(repository),
        actualizarPlan = ActualizarPlan(repository),
        cancelarSuscripcion = CancelarSuscripcion(repository),
        obtenerResumenUso = ObtenerResumenUso(repository);

  final RegistrarPadre registrarPadre;
  final IniciarSesion iniciarSesion;
  final RestaurarSesion restaurarSesion;
  final CerrarSesion cerrarSesion;
  final ObtenerPadre obtenerPadre;
  final AnalizarTarea analizarTarea;
  final ObtenerTareasPorPadre obtenerTareasPorPadre;
  final ObtenerTarea obtenerTarea;
  final EliminarTarea eliminarTarea;
  final EliminarHistorial eliminarHistorial;
  final ObtenerSuscripcion obtenerSuscripcion;
  final ValidarSuscripcion validarSuscripcion;
  final ActualizarPlan actualizarPlan;
  final CancelarSuscripcion cancelarSuscripcion;
  final ObtenerResumenUso obtenerResumenUso;
}

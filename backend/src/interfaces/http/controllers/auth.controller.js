import { serializarPadre } from '../../../application/serializers.js';

export function crearAuthController({ authService, suscripcionService }) {
  async function responderConSesion(res, status, { token, padre }) {
    const plan = await suscripcionService.planDe(padre._id);
    return res.status(status).json({ token, padre: serializarPadre(padre, plan) });
  }

  return {
    async registrar(req, res) {
      const { nombre, correo, password } = req.body;
      const sesion = await authService.registrar({ nombre, correo, password });
      return responderConSesion(res, 201, sesion);
    },

    async iniciarSesion(req, res) {
      const { correo, password } = req.body;
      const sesion = await authService.iniciarSesion({ correo, password });
      return responderConSesion(res, 200, sesion);
    },

    async perfil(req, res) {
      const plan = await suscripcionService.planDe(req.padre._id);
      return res.json({ padre: serializarPadre(req.padre, plan) });
    },
  };
}

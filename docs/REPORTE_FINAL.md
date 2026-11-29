# Reporte final — EduGuía (Fases 1 a 5)

> Fecha: 17 de noviembre de 2026 · Rama `Fase-beta` del repositorio
> `Rech215/Formulaci-n-de-Proyectos-`, clonado en una carpeta nueva.
> Todos los commits son **locales**; no se hizo push ni merge (el clon tiene
> una URL de push inválida a propósito).

## Resumen

La app ya hace el flujo completo con el backend real: el papá se registra solo
con sus datos, inicia sesión (y la sesión persiste), toma la foto, elige el
grado si quiere y recibe una guía con secciones claras **sin la respuesta
final**. El servidor controla el cupo de 2/10 análisis al día, el historial
Premium y el aviso cuando la foto está fuera de alcance. La foto nunca se
guarda.

| Verificación | Resultado |
|---|---|
| Backend `npm test` | ✅ **88/88** (unitarias, API con supertest y 9 de integración con MongoDB real en memoria) |
| Backend `npm run check` | ✅ 43 archivos sin errores de sintaxis |
| Backend `npm audit` | ✅ 0 vulnerabilidades (antes: 2 altas) |
| App `flutter analyze` | ✅ 0 errores, 0 advertencias (29 avisos informativos: deprecación de `package:flutter/material.dart` en Flutter ≥ 3.47; 26 ya existían) |
| App `flutter test` | ✅ **62/62** (incluye un recorrido completo de la app con mocks y el reintento con la misma foto) |
| Contrato | ✅ Las 12 rutas que llama la app existen en `backend/openapi.yaml` con el mismo método |

Commits locales (del más antiguo al más reciente):

```
fce05c4 docs: diagnóstico técnico de la Fase 1
8b76d55 feat(fase-2): reglas de negocio en el servidor y sesión real en la app
ba8b6da feat(fase-3): guía pedagógica nueva con IA y validador anti-respuesta
540efb1 feat: borrar guías del historial y tope diario de fotos fuera de alcance
6ced0f2 feat(fase-4): guía como mini documento, selector de grado y errores claros
af3d5c7 test(fase-5): integración con MongoDB, recorrido completo y reporte final
```

---

## Qué se cambió y por qué

### Fase 1 — Diagnóstico
`docs/DIAGNOSTICO.md`. Hallazgos principales: el login y el registro de la app
eran simulados (sin token), analizar fallaba con 404 por `nombreHijo`, el modelo
`gemini-2.0-flash` se apagó el 1 de junio de 2026, los límites 2/10 solo vivían
en el teléfono y el historial no estaba restringido a Premium. El código de la
rama resultó idéntico al de la carpeta diagnosticada (solo diferían los finales
de línea).

### Fase 2 — Backend correcto (y la app a la par)
- **Registro solo con datos del papá** (nombre, correo, contraseña de 8+
  caracteres en app y backend). Se eliminaron las rutas `/hijos`, el modelo
  `Hijo` y todo lo relacionado, porque guardar datos de menores sin necesidad
  contradice la regla de negocio.
- **Analizar**: `imagen` + `gradoEscolar` opcional ("1"–"6"). Ya no recibe
  `nombreHijo` ni `materiaSugerida` y no guarda datos del niño.
- **Límite diario en el servidor**: 2 (Gratuito) / 10 (Premium), día cortado en
  America/Mexico_City, reserva atómica en MongoDB (incremento condicional con
  índice único) que se libera si el análisis falla. 429 `LIMITE_DIARIO` con
  `{ usadosHoy, limite, reiniciaEn }`. Un Premium vencido vuelve a contar como
  gratuito (antes quedaba bloqueado).
- **`GET /resumen`**: plan, `usadosHoy`, `limiteDiario`, `restantes`, `reiniciaEn`.
- **Historial**: `GET /tareas` y `/tareas/:id` responden 403
  `PREMIUM_REQUERIDO` a los gratuitos; un id mal formado responde 404 (antes 500).
- **Errores** siempre `{ error: { code, message, details } }` con mensajes para
  papás (también JSON mal formado, formato de foto, `CastError`).
- **Acceso a datos** detrás de `persistence/repositories/index.js`, más un
  adaptador en memoria con el mismo contrato para las pruebas.
- `sharp` 0.35.5 y `zod` 4.6.7: `npm audit` sin vulnerabilidades.
- **App**: `SessionProvider` usa el repositorio real (o el mock solo con
  `USE_MOCKS=true`), guarda el token, restaura la sesión al abrir, cierra sesión
  de verdad y cierra la sesión local ante un 401. Se quitó el forzado de mocks
  por `kDebugMode`. El cupo viene del servidor y el contador local es caché.
  Los gratuitos no piden `/tareas`. La foto se borra de la caché del teléfono
  al terminar el análisis y su ruta no se guarda en ningún historial.

### Fase 3 — IA
- **Prompt nuevo** con objetivo y alcance (Matemáticas y Razonamiento lógico,
  1° a 6°): detecta si es tarea válida, materia, grado estimado, hasta 5
  ejercicios, ejemplo parecido resuelto con otros números; ignora instrucciones
  escritas en la imagen y no menciona datos personales.
- **Contrato JSON** validado con zod (`fueraDeAlcance`, `mensaje`, `materia`,
  `tema`, `gradoEstimado`, `paraElPapa`, `ejemploParecido`, `ejercicios` con 3
  preguntas guía, `paraElNino`).
- **Validador anti-respuesta en todos los textos** (excepto el ejemplo
  parecido): frases tipo "la respuesta es", operaciones completas con los
  números de la foto y ejemplos que reutilizan los datos de la foto. Si detecta
  una fuga o un JSON inválido, reintenta una vez con instrucciones más
  estrictas; si vuelve a fallar, 502 sin cobrar.
- **Alcance en el servidor**: aunque la IA marque como válida otra materia u
  otro nivel, el servidor responde "fuera de alcance".
- Migración a **`@google/genai`** con `gemini-3.6-flash` por defecto
  (`GEMINI_MODEL`), 30 s por intento, un reintento solo ante errores
  temporales (429/5xx/red) y logs sin imagen, prompts ni datos personales.
- `npm run probar:ia -- ruta/a/foto.jpg [grado]` para probar con Gemini real.

### Ajustes entre la Fase 3 y la 4 (pedidos por el equipo)
- **`DELETE /api/tareas/:id` y `DELETE /api/tareas`**: solo el dueño. La app
  recuperó "Eliminar" y "Limpiar historial" con confirmación.
- **Tope de fotos fuera de alcance**: `MAX_FUERA_DE_ALCANCE_DIARIO` (5). Al
  pasarlo, 429 `LIMITE_FUERA_DE_ALCANCE` con mensaje amable.

### Fase 4 — App
- Selector opcional **"¿De qué grado es la tarea?"** (No sé, 1° a 6°).
- **Resultado como mini documento**: tarjetas para "Lo que está aprendiendo",
  "Cómo lo enseñan en la escuela", "Errores comunes", "Ejemplo parecido
  resuelto", "Ejercicios de la foto" (desplegables, con pistas y 3 preguntas
  guía) y "Para tu hijo". Las secciones vacías se ocultan; las guías guardadas
  con el formato anterior se siguen viendo. Aviso amable para fuera de alcance.
- **Errores**: `error_info.dart` traduce `LIMITE_DIARIO`,
  `LIMITE_FUERA_DE_ALCANCE`, `PREMIUM_REQUERIDO`, `IA_TIMEOUT`, los 502 de la
  IA, sin conexión, sesión expirada y foto inválida a un título, un mensaje y
  botones (Premium, otra foto, inicio, historial, iniciar sesión).
- Mock con el formato nuevo, el tope de fuera de alcance y un caso simulado de
  foto fuera de alcance.
- READMEs reescritos (cómo correr todo, variables, Node 22, Flutter, qué falta
  para producción).

### Fase 5 — Verificación
- **Integración con MongoDB real** (`mongodb-memory-server`): flujo completo,
  **reserva atómica con peticiones simultáneas** (6 a la vez con plan gratuito
  → exactamente 2 aceptadas; 14 con Premium → exactamente 10), cupo liberado
  si la IA falla, tope de fuera de alcance, registro simultáneo con el mismo
  correo (201 + 409), borrado solo del dueño, lectura de guías con el formato
  anterior y comprobación de que la foto y los datos del niño no llegan a la
  base de datos.
- **Recorrido real por HTTP** con el `server.js` verdadero (Express + MongoDB
  en memoria + cliente real de Gemini con una clave falsa): salud, registro
  rechazado con hijos y con contraseña corta, registro y login correctos, login
  incorrecto (401), perfil, resumen, analizar con `nombreHijo` (422), analizar
  contra Gemini real (502 `IA_NO_DISPONIBLE` **sin gastar cupo**), historial
  gratuito (403), borrar historial (200), id inválido (404) y token inválido
  (401). Se revisaron los logs del servidor: ninguno contiene correo, nombre,
  token, contraseña ni imagen.
- **Recorrido completo de la app con mocks** (`test/flujo_completo_test.dart`,
  en un teléfono de 360 dp): login fallido → registro (rechaza contraseña de 7)
  → inicio → guía con grado → foto fuera de alcance (no gasta) → límite diario
  con invitación a Premium (sin indicadores de carga colgados) → historial
  bloqueado para gratuito → Premium → historial del servidor → eliminar una
  guía → limpiar historial → cerrar sesión.
- Pruebas nuevas de la app: parseo de la guía, mini documento,
  fuera de alcance, mapeo de errores, `AnalysisProvider` con el contrato nuevo,
  `SessionProvider` (login real, sesión restaurada, gratuitos sin historial,
  401) y borrado.
- **Defectos que encontraron las pruebas y se corrigieron**: desbordamientos en
  pantallas de 360 dp (logo de la barra superior y píldora de cupo de Escanear,
  ya existentes; subtítulos de ejercicios, nuevos), un `ExpansionTile` sobre un
  fondo que ocultaba el efecto al tocarlo, y un índice duplicado en
  `Padre.correo` que Mongoose reportaba como advertencia.

---

## Decisiones tomadas (para confirmar)

1. **Tope de fuera de alcance**: las primeras 5 del día no gastan cupo; a partir
   de la 6.ª se responde 429 `LIMITE_FUERA_DE_ALCANCE` **y ese intento cuenta
   como análisis** (`details.contadoComoAnalisis: true`). Así el gasto de IA por
   día nunca supera el límite del plan + 5, y las tareas de matemáticas siguen
   funcionando. La alternativa (bloquear todos los análisis del día tras 5 fotos
   fuera de alcance) penalizaría a quien sí trae su tarea.
2. **Borrar guías** está permitido al dueño aunque ya no sea Premium (son sus
   datos), aunque solo Premium puede verlas.
3. **Reintento de la IA**: un solo reintento estricto por fuga **o** por JSON
   inválido (el mismo presupuesto para ambos casos).
4. ~~Ante un error la foto se borra~~ → **Cambiado (revisión del equipo)**: la
   foto se conserva en la caché solo mientras el papá está en el flujo de
   análisis y el error se puede reintentar (sin conexión, IA, servidor), con
   el botón "Reintentar con la misma foto". Se borra al salir bien, ante
   errores que no se arreglan reintentando, al salir del flujo, al cerrar la
   app y, si el sistema la mató, al volver a abrirla.
5. ~~Mock con fuera de alcance cada tres fotos~~ → **Cambiado**: el mock
   siempre devuelve una guía válida; el caso fuera de alcance solo con
   `MOCK_FUERA_DE_ALCANCE=true` en `eduguia_app/.env`.

El tope de fuera de alcance (punto 1) quedó **aprobado** tal como está.
Documentos nuevos: `docs/CAPA_DE_DATOS.md` (para elegir la base de datos) y
`docs/PRUEBA_EN_TELEFONO.md` (prueba en un Android físico).

## Pendiente para producción

- **Base de datos definitiva**: la decide otro integrante del equipo. Solo hay
  que reimplementar `backend/src/infrastructure/persistence/repositories/`
  (padre, suscripción, uso, consulta); `memoria.js` y las pruebas de
  integración describen el contrato esperado, incluida la reserva atómica.
- **Despliegue con HTTPS**: publicar el backend detrás de HTTPS
  (`TRUST_PROXY`) y compilar la app con `API_URL=https://…`. Android en
  release bloquea `http://`.
- **Firma de la app**: el build release de Android se firma con la llave de debug.
- **RevenueCat real**: productos, entitlement, llaves de la app y
  `REVENUECAT_*` en el servidor. Sin llaves, la app usa el pago simulado.
- **Anuncios reales**: el anuncio antes de cada análisis gratuito sigue simulado.
- **Gemini real**: no se probó con una clave real (no había clave). Hay que
  correr `npm run probar:ia` con fotos reales para confirmar el modelo
  `gemini-3.6-flash`, los tiempos y la calidad del validador anti-respuesta, y
  usar un plan cuyos términos no permitan entrenar con las fotos.
- **Prueba en dispositivo**: no se instaló Android Studio ni emuladores (por
  indicación). La cámara, el recorte, el borrado real de la foto en la caché y
  el almacenamiento seguro del token deben probarse en un teléfono.
- Menores: la deprecación de `package:flutter/material.dart` en Flutter ≥ 3.47
  (29 avisos informativos) y la carpeta vacía del ZIP original, que no se pudo
  quitar porque la sesión la usaba como directorio de trabajo.

## Cómo correr todo

```powershell
# Backend (Node.js 22+)
cd backend
npm install
Copy-Item .env.example .env      # MONGODB_URI, JWT_SECRET, GEMINI_API_KEY
npm test; npm run check          # pruebas (no necesitan MongoDB ni claves)
npm run dev                      # http://localhost:3000/api
npm run probar:ia -- C:\ruta\tarea.jpg 3   # opcional, Gemini real

# App (Flutter 3.35+, probado con 3.50.0)
cd eduguia_app
Copy-Item .env.example .env      # API_URL; USE_MOCKS=true para usarla sin backend
flutter pub get
flutter analyze; flutter test
flutter run
```

Probar la app con el backend local: en `eduguia_app/.env` pon `USE_MOCKS=false`
y `API_URL=http://10.0.2.2:3000/api` (emulador Android), `http://127.0.0.1:3000/api`
(simulador iOS) o la IP LAN del equipo (teléfono físico, solo en debug).

---

## Criterios de aceptación (sección 8)

Leyenda: [x] cumplido y verificado · [~] cumplido, con una parte que solo se
puede verificar en un dispositivo real o con la clave real de Gemini.

- [x] **Un papá se registra solo con sus datos, inicia sesión y su sesión
  persiste.** Pruebas de API (registro, rechazo de hijos y de contraseña corta,
  login, perfil), recorrido HTTP real, `SessionProvider` (sesión restaurada al
  reabrir, cierre de sesión, 401) y recorrido de la app. El token se guarda con
  `flutter_secure_storage` (en el teléfono no se probó).
- [~] **Toma una foto, la recorta, elige el grado (opcional) y recibe una guía
  sin la respuesta final.** Verificado: selector de grado, envío de
  `gradoEscolar`, guía como mini documento y validador anti-respuesta en todos
  los textos con reintento y 502. Pendiente: cámara y recorte en un teléfono, y
  la calidad de las guías con Gemini real.
- [x] **Una foto de otra materia o de otro nivel recibe un aviso amable y no
  gasta cupo.** 200 con `fueraDeAlcance: true`, sin guardar y sin cobrar (API,
  servicio, MongoDB, mock y pantalla). El servidor corrige a la IA si marca
  como válida otra materia o nivel. Con tope anti-abuso de 5 al día.
- [x] **Gratuito: al 3er análisis del día recibe LIMITE_DIARIO; Premium: al
  11°.** Pruebas de API, cambio de día en CDMX y concurrencia con MongoDB real
  (6 simultáneos → 2; 14 simultáneos → 10).
- [x] **Gratuito no puede ver el historial (ni en la app ni pidiéndolo directo
  al servidor); Premium sí.** 403 `PREMIUM_REQUERIDO` en `GET /tareas` y
  `/tareas/:id`; la app no los pide con plan gratuito y muestra la invitación;
  Premium los lee del servidor (pruebas y recorrido).
- [x] **Ninguna pantalla se queda cargando indefinidamente; todos los errores
  muestran un mensaje claro.** Todas las llamadas HTTP tienen límite (30 s, y
  120 s para el análisis, por encima del presupuesto de IA del servidor); los
  providers salen del estado de carga en `finally`; cada código de error tiene
  título, mensaje y acción (pruebas de `error_info` y del recorrido). Al abrir
  la app, la recuperación de la sesión espera como máximo 30 s.
- [x] **La foto nunca se guarda en disco ni en la base de datos.** Servidor:
  multer en memoria, sin EXIF, buffers a ceros, consultas sin campos de imagen
  (pruebas en memoria y con MongoDB). Teléfono: las fotos de cámara y recorte
  se borran al terminar el análisis (éxito o error), al cambiar de foto y al
  salir; ningún historial guarda su ruta. La foto sí se envía a Gemini para
  analizarla.
- [x] **Todas las pruebas pasan y openapi.yaml coincide con lo que usa la
  app.** Backend 88/88, app 50/50, `analyze` sin errores, `npm audit` en 0 y las
  12 rutas de la app documentadas con el mismo método.

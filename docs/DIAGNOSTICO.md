# Diagnóstico técnico de EduGuía — Fase 1

> Fecha: 17 de noviembre de 2026 · Alcance: solo lectura (no se modificó código).
> Raíz analizada: `Formulaci-n-de-Proyectos--Fase-beta/` (carpeta anidada dentro de la descarga).

## 0. Resumen ejecutivo

**Hoy la app no puede hacer el flujo principal con el backend real.** Los tres bloqueos más graves:

1. **El login y el registro de la app son falsos.** `SessionProvider.iniciarSesion()` y `registrar()` nunca llaman al repositorio: esperan 2 s y montan una sesión simulada con un id `mock_…`, sin token JWT. Cualquier correo y contraseña "funcionan" y ninguna llamada posterior al backend lleva autenticación (`session_provider.dart:97-151`).
2. **Analizar falla con el backend real.** La app manda `nombreHijo` (`"Mi hijo"` si no hay hijos) y el backend exige que ese hijo exista en la base, pero ya no se registran hijos → **404** (`tareas.controller.js:22-33`).
3. **El modelo de IA configurado ya no existe.** `gemini-2.0-flash` (valor por defecto en `env.js:14` y `.env.example:24`) **se apagó el 1 de junio de 2026**. Además el SDK `@google/generative-ai` está descontinuado.

Otros hallazgos importantes: los límites 2/10 por día solo existen en el teléfono; el historial no está restringido a Premium en el servidor; `backend/.env` contiene en realidad la configuración **de la app** (el backend no arranca) y a la app le falta su `.env`, que `pubspec.yaml` declara como asset obligatorio (la compilación fallaría).

Resultado de los comandos:

| Comando | Resultado |
|---|---|
| `npm install` (backend) | ✅ 160 paquetes. Aviso: `sharp` tiene script de instalación no aprobado por `allowScripts`, pero el binario carga bien (libvips 8.15.3). |
| `npm test` | ✅ 10/10 pruebas (4 de API, 4 del validador, 2 del servicio). Ninguna toca base de datos, límites ni historial. |
| `npm run check` | ✅ Sintaxis verificada en 44 archivos. |
| `npm audit --omit=dev` | ⚠️ 2 vulnerabilidades **altas**: `sharp <=0.35.5-rc.1` (libvips/libheif/librsvg) y `zod <4.6.6` (agotamiento de memoria). Las correcciones son cambios de versión mayor. |
| Arranque del backend con el `.env` actual | ❌ `Configuración inválida: MONGODB_URI, JWT_SECRET, GEMINI_API_KEY requeridos` (ver §4.1). |
| `flutter analyze` / `flutter test` | ❌ **No se pudieron correr: no hay SDK de Flutter instalado** en la máquina (no está en PATH ni en `%USERPROFILE%\develop\flutter`, que menciona el README de la app, ni en otras rutas comunes). Ver pregunta P1. |

> Nota sobre Git: la carpeta **no es un repositorio Git** (no existe `.git`), así que no hay rama `Fase-beta` ni se pueden hacer commits locales. Ver pregunta P2.

---

## a) Mapa de la arquitectura actual

### Backend (Node.js 20+, Express 4, ESM)

```
backend/src/
├─ server.js            → conecta MongoDB, crea contenedor y app, escucha PORT
├─ app.js               → helmet, cors, pino-http, json 1 MB, rate limit global, /api/salud, 404, errorHandler
├─ container.js         → composición de dependencias (repos, servicios, proveedor IA, RevenueCat)
├─ config/              → env.js (zod), logger.js (pino con redacción), database.js (mongoose)
├─ domain/              → errors.js (AppError y subclases), suscripcion.js (planes, periodo, vigencia)
├─ application/
│  ├─ validators.js     → esquemas zod de registro, login, hijo, analizar
│  ├─ serializers.js    → formato JSON que consume Flutter (Padre, Suscripcion, Tarea, Resumen)
│  └─ services/         → auth.service, suscripcion.service, tarea.service
├─ infrastructure/
│  ├─ ai/               → geminiVision.provider (analizarImagen), prompts/asesorPedagogico.prompt, resultadoAnalisis.validator
│  ├─ privacy/          → imagen.privacy (sharp: quita EXIF, rota, redimensiona, re-codifica a JPEG en memoria)
│  ├─ revenuecat/       → cliente REST de RevenueCat
│  └─ persistence/
│     ├─ mongoose/models/   → Padre, Hijo, Suscripcion, UsoMensual, Consulta
│     └─ repositories/      → padre, hijo, suscripcion, uso, consulta  (única capa que toca Mongoose ✅)
└─ interfaces/http/
   ├─ routes/           → auth, hijos, tareas, suscripcion (+ webhook), index (monta /resumen)
   ├─ controllers/      → auth, hijos, tareas, suscripcion, revenuecatWebhook
   └─ middlewares/      → autenticacion (JWT), upload (multer en memoria), validar (zod), rateLimit, errorHandler, asyncHandler
```

La separación por capas es buena: los servicios reciben repositorios por inyección, y todo el acceso a Mongo está detrás de `infrastructure/persistence/repositories/`. Eso facilita cambiar de motor más adelante y probar con repositorios en memoria.

### App (Flutter, Clean Architecture, Provider + get_it + go_router)

```
eduguia_app/lib/
├─ main.dart / app.dart     → configureDependencies(), carga onboarding y sesión, MaterialApp.router
├─ injection.dart           → decide Mock vs Api (hoy: kDebugMode fuerza mocks)
├─ core/                    → errores (Domain/Network/Timeout/Server), router con redirecciones, tema
├─ domain/
│  ├─ entities/             → Padre, Hijo, Tarea(+ResultadoAnalisis), Suscripcion, Plan, ResumenUso
│  ├─ repositories/         → BaseEduGuiaRepository, HistorialRepository, PagosRepository, ScanQuotaRepository
│  └─ usecases/             → un caso de uso por operación (EduGuiaUseCases)
├─ data/
│  ├─ remote/               → ApiClient (http), ApiConfig (.env / --dart-define), TokenStorage (secure storage), HttpExceptionHandler
│  ├─ repositories/         → ApiEduGuiaRepository, InMemory/MockEduGuiaRepository, MockPagosRepository
│  └─ services/             → HistorialService y ScanQuotaService (shared_preferences), ImageCropperService, PagosService (RevenueCat)
└─ presentation/
   ├─ state/                → SessionProvider, AnalysisProvider, OnboardingProvider
   ├─ views/                → onboarding, login, register, home, scan, result, history, premium, legal/*
   └─ widgets/              → shell, drawer, anuncio simulado, ErrorFeedback, skeletons
```

### Flujo foto → backend → IA → pantalla (tal como está hoy)

```
[ScanView] cámara/galería (image_picker 1200px, q75)  ──► recorte (image_cropper → archivo JPG en caché)
     │  verifica cuota LOCAL (shared_preferences)  ✗ el servidor no limita
     │  si es gratuito: anuncio simulado (showAdInterstitial)
     ▼
[AnalysisProvider.analizarTarea(padreId, imagenPath, nombreHijo)]
     ▼
[ApiEduGuiaRepository] POST /api/tareas/analizar  multipart: imagen + nombreHijo + materiaSugerida
     ▼  (Authorization: Bearer <token>  ✗ hoy no hay token: el login es simulado)
[Express] rate limit (10/min) → JWT → multer (memoria, ≤10 MB, jpg/png/webp) → zod (nombreHijo obligatorio)
     ▼
[tareas.controller] busca el hijo por nombre  ✗ 404 si no existe
     ▼
[tarea.service] reservarConsulta (contador MENSUAL, sin límite) → sanearImagen (sharp, sin EXIF, en memoria)
     → construirSystemPrompt(grado/edad del hijo) → Gemini (timeout 60 s, sin reintento)
     → parsearResultadoIA (zod: materia, temaDetectado, metodoSEP, 3 preguntasGuia; anti-fuga solo en preguntas)
     → guarda Consulta (incluye nombreHijo, edadHijo, gradoEscolar, hijoId)  → buffers a ceros
     ▼
201 { tarea, suscripcion }
     ▼
[ScanView] si Premium: guarda en historial LOCAL · registrarEscaneoHoy (local) · session.recargar() → GET /tareas, /resumen…
     ▼
[ResultView] "Método SEP detectado" + "Preguntas guía para tu hijo" (+ la foto local si sigue en caché)
```

---

## b) Contrato: `openapi.yaml` vs. lo que llama `api_edu_guia_repository.dart`

| # | Ruta | Llamada desde la app | Enviado por la app | Esperado por el backend / OpenAPI | Respuesta que lee la app | ¿Coincide? |
|---|---|---|---|---|---|---|
| 1 | `POST /auth/registro` | `registrarPadre` (l.16-34) — **nunca se invoca: el SessionProvider simula el registro** | `nombre, correo, password, hijos[]` | `nombre, correo, password, hijos?` (strict). Password **mín. 8** | `{token, padre}` | ⚠️ Campos sí; **no se usa**. La UI valida mín. **6** caracteres → 422 con 6-7. `hijos` contradice la regla de negocio. |
| 2 | `POST /auth/login` | `iniciarSesion` (l.37-48) — **nunca se invoca** | `correo, password` | igual | `{token, padre}` | ⚠️ Campos sí; **no se usa**. |
| 3 | `GET /auth/perfil` | `restaurarSesion`, `obtenerPadre` | — | Bearer | `{padre}` con `hijos[]` | ✅ (sin token, `restaurarSesion` devuelve null) |
| 4 | `GET /hijos` | — | — | documentado | — | No usado por la app. |
| 5 | `POST /hijos` | `agregarHijo` (l.76-79) | `nombre, edad, gradoEscolar` | igual | `{padre}` | ✅ formato, pero **ninguna pantalla lo usa**. |
| 6 | `DELETE /hijos?nombre=` | `eliminarHijo` (l.82-86) | query `nombre` | igual | `{padre}` | ✅ formato, **sin uso en UI**. |
| 7 | `DELETE /hijos/{hijoId}` | — | — | documentado | — | No usado. |
| 8 | `POST /tareas/analizar` | `analizarTarea` (l.89-105) | multipart `imagen`, `nombreHijo`, `materiaSugerida` (vacío) | `imagen` + `nombreHijo` **obligatorio** + `materiaSugerida?`; **strict** (un campo extra como `gradoEscolar` → 422) | `{tarea, suscripcion}` (la app solo lee `tarea`) | ❌ **Roto en la práctica**: el hijo no existe → 404. No admite `gradoEscolar`. |
| 9 | `GET /tareas?limite=50` | `obtenerTareasPorPadre` (l.144-156), llamado en cada `SessionProvider._refrescar` | — | Implementado en `tareas.routes.js:34`. **En OpenAPI está mal colocado como `get` de `/tareas/analizar`** (`openapi.yaml:255-288`) | `{tareas[]}` | ⚠️ Ruta real OK, **OpenAPI incorrecto**. Sin restricción Premium. |
| 10 | `GET /tareas/{tareaId}` | `obtenerTarea` (l.159-162) — sin uso en UI | — | igual | `{tarea}` | ✅ formato. Id mal formado → probable 500 (ver §d). |
| 11 | `GET /resumen` | `obtenerResumenUso` (l.197-209) | — | igual | `nombrePadre, plan, consultasUsadas, consultasRestantes, totalTareas, tareasCompletadas, cantidadHijos` | ✅ formato, pero **no trae `usadosHoy`, `limiteDiario`, `restantes`** (mensual e ilimitado). |
| 12 | `GET /suscripcion` | `obtenerSuscripcion` | — | igual | `{suscripcion}` (`limiteConsultas: -1`) | ✅ |
| 13 | `POST /suscripcion/validar` | `validarSuscripcion`, `PagosService._validarEnBackend` | — | igual (503 si RevenueCat no está configurado) | `{suscripcion, validado}` | ✅ |
| 14 | `POST /suscripcion/cancelar` | `cancelarSuscripcion` / `actualizarPlan(gratuito)` | — | igual | `{suscripcion}` | ✅ formato; sin uso en UI. |
| 15 | `POST /webhooks/revenuecat` | — (servidor a servidor) | — | secreto en `x-webhook-secret` o Bearer | — | N/A |
| 16 | `GET /salud` | — | — | — | — | N/A |

**Campos de entidades (formato JSON):** `Padre`, `Suscripcion`, `Tarea` y `ResumenUso` de Flutter leen exactamente las claves que producen `serializers.js`. El problema no es de nombres, sino de **reglas** (hijo obligatorio, límites, historial) y de **contenido** (la guía nueva todavía no existe en ningún lado). Ojo: `Tarea.fromJson` exige `nombreHijo` no vacío (`tarea.dart:128-130`); si el backend deja de mandarlo, el parseo lanzará excepción.

---

## c) Lista clasificada

### ROTO

| Archivo:línea | Qué pasa |
|---|---|
| `eduguia_app/lib/presentation/state/session_provider.dart:97-124` | `iniciarSesion` no valida credenciales ni llama al backend: espera 2 s y monta sesión simulada (`_montarSesionSimulada`). No hay token → todas las llamadas reales darían 401. |
| `eduguia_app/lib/presentation/state/session_provider.dart:126-151` | `registrar` igual: no crea la cuenta en el servidor. La sesión **no persiste** (al reabrir la app, `restaurarSesion` no encuentra token). |
| `backend/src/interfaces/http/controllers/tareas.controller.js:22-33` + `backend/src/application/validators.js:29-34` | `nombreHijo` obligatorio y el hijo debe existir → 404 para cualquier padre registrado sin hijos (que son todos, porque la UI no pide hijos). |
| `backend/src/config/env.js:14`, `backend/.env.example:24` | `gemini-2.0-flash` apagado desde el 01-jun-2026 → cada análisis respondería 502 `IA_NO_DISPONIBLE`. |
| `backend/.env` | Contiene `API_URL`, `USE_MOCKS`, `API_TIMEOUT_SECONDS` (variables **de Flutter**). Faltan `MONGODB_URI`, `JWT_SECRET`, `GEMINI_API_KEY` → el backend no arranca. (Solo se revisaron nombres de claves, no valores.) |
| `eduguia_app/pubspec.yaml:35` | Declara `.env` como asset, pero `eduguia_app/.env` **no existe** → `flutter run/build` falla con "unable to find asset". (Además, todo lo que se ponga en ese `.env` queda empaquetado dentro del APK: nunca debe llevar secretos.) |
| `eduguia_app/lib/injection.dart:36` | `kDebugMode \|\| ApiConfig.useMocks` → en debug **siempre** mocks; imposible probar el backend en debug. |

### INCOMPLETO

| Archivo:línea | Qué falta |
|---|---|
| `backend/src/domain/suscripcion.js:20-31` | `limiteDelPlan()` devuelve `null` (ilimitado) y el periodo es **mensual en UTC**; no hay límite diario ni zona America/Mexico_City. |
| `backend/src/infrastructure/persistence/repositories/uso.repository.js:11-18` | `reservar` siempre permite; no recibe ni aplica `limite`. |
| `backend/src/interfaces/http/routes/tareas.routes.js:34-36` | `GET /tareas` y `GET /tareas/:id` sin verificación Premium. `suscripcion.service.validarAccesoPremium` (l.120-129) existe pero **no se usa** y respondería 402 `REQUIERE_PREMIUM`, no 403 `PREMIUM_REQUERIDO`. |
| `backend/src/application/serializers.js:42-59, 82-100` | `limiteConsultas: -1`, `consultasRestantes: null`; resumen sin `usadosHoy/limiteDiario/restantes`. |
| `backend/src/infrastructure/ai/resultadoAnalisis.validator.js:4-11, 21-25` | Contrato viejo (4 campos). Anti-fuga solo revisa `preguntasGuia`, con 5 patrones; `metodoSEP` puede filtrar la respuesta sin ser detectado. |
| `backend/src/infrastructure/ai/prompts/asesorPedagogico.prompt.js:18-49` | No contempla alcance (solo Matemáticas/Razonamiento 1°-6°), ni detección de "fuera de alcance", ni separación de ejercicios, ni ejemplo parecido. Lista como válidas Español, Historia, etc. (l.39). |
| `backend/src/infrastructure/ai/geminiVision.provider.js` | Sin reintento ante errores transitorios; `maxOutputTokens: 1200` (l.22) será insuficiente para la guía nueva con hasta 5 ejercicios; usa SDK descontinuado. |
| `eduguia_app/lib/domain/entities/tarea.dart`, `presentation/views/result_view.dart:186-263` | Solo muestra "Método SEP" y 3 preguntas; no existe el modelo ni la UI de la guía nueva ni de `fueraDeAlcance`. |
| `eduguia_app/lib/presentation/state/analysis_provider.dart:59-72` | Trata todos los errores igual; no distingue `LIMITE_DIARIO`, `PREMIUM_REQUERIDO`, `IA_TIMEOUT`, sin conexión. |
| Sesión expirada (401 a mitad de uso) | Solo `restaurarSesion` maneja 401 (`api_edu_guia_repository.dart:57-62`); en cualquier otra llamada se muestra un error genérico y la app no regresa al login. |
| Pruebas backend | No hay pruebas de registro/login/perfil reales, límites, historial ni liberación de cupo vía API. |

### INCONSISTENTE

| Archivo:línea | Inconsistencia |
|---|---|
| `backend/src/application/validators.js:18`, `auth.service.js:36-75`, `openapi.yaml:506-510`, `api_edu_guia_repository.dart:28` | El registro todavía acepta y envía `hijos`, contra la regla "no se piden datos del niño". |
| `backend/src/application/services/tarea.service.js:49-52, 65-78`, `consulta.model.js:21-44` | Se envían grado/edad del hijo al prompt y se guardan `hijoId`, `nombreHijo`, `gradoEscolar`, `edadHijo` en cada consulta. |
| `backend/openapi.yaml:255-288` | El historial `GET` está documentado bajo `/tareas/analizar` en vez de `/tareas`. |
| `backend/openapi.yaml:209-212, 646-648` | Dice "escaneos ilimitados" y `limiteConsultas` siempre -1; contradice 2/10 por día. |
| Comentarios `tarea.service.js:7`, `rateLimit.js:4`, `uso_mensual.model.js:7`; `eduguia_app/README.md:27-29` | Hablan de "límite de 5 tareas" (regla vieja). |
| `README.md:105-111, 145-146` (raíz) | Describe una sesión demo `demo@eduguia.mx`/`demo12345` con hijo "Mateo" y la bandera `EDUGUIA_DEMO_AUTO_LOGIN`, que **ya no existen en el código**. Lo que sí existe es la sesión simulada de `SessionProvider`. |
| `eduguia_app/lib/presentation/views/auth/register_view.dart:151`, `login_view.dart:151` | Contraseña mínima 6 en la app vs. 8 en el backend (`validators.js:17`). |
| `eduguia_app/lib/presentation/state/session_provider.dart:55-60`, `scan_view.dart:67-70, 97-100, 133-137` | El límite 2/10 se decide y cuenta **solo en el dispositivo** (fecha local del teléfono, no America/Mexico_City). Borrar datos o reinstalar reinicia el cupo. |
| `eduguia_app/lib/presentation/views/history_view.dart:64`, `data/services/historial_service.dart` | El historial de la app es **local** (shared_preferences); el del servidor (`GET /tareas`) solo se usa en "tareas recientes" del inicio. Dos fuentes distintas. El aviso de privacidad (`privacy_view.dart` §4) dice que el historial vive en el dispositivo. |
| `eduguia_app/lib/domain/entities/suscripcion.dart:85` | El constructor ignora el parámetro `limiteConsultas` y siempre guarda `null`. |
| `eduguia_app/lib/domain/entities/plan.dart:87, 104, 77-79` | `limiteConsultas: null` y texto "consultas al mes", mientras los beneficios dicen "2/10 escaneos al día". |
| `eduguia_app/lib/presentation/views/scan_view.dart:114-121, 491-560`; `result_view.dart:100-107`; `home_view.dart:54-55`; `app_drawer.dart:74-79`; `history_view.dart:491-492` | La UI sigue mostrando/eligiendo el nombre del hijo. |

### FUNCIONA (verificado por lectura y/o pruebas)

- Privacidad de la imagen en el servidor: multer en memoria (`upload.js:13`), `sharp` re-codifica sin EXIF y sin tocar disco (`imagen.privacy.js:21-50`), buffers sobrescritos con ceros en `finally` (`tarea.service.js:82-92`, `tareas.controller.js:49-53`). Cubierto por prueba.
- Reserva/liberación del cupo cuando la IA falla (`tarea.service.js:85-89`), cubierto por prueba (aunque hoy el cupo es ilimitado).
- Formato de error uniforme `{ error: { code, message, details } }` en `AppError`, multer, duplicados, validación y 404 (`errorHandler.js`, `app.js:66-74`).
- JWT solo por cabecera Bearer y `req.padre` cargado del servidor (`autenticacion.js`); `passwordHash` con `select: false` y removido en `toJSON`; bcrypt costo 12.
- Logger con redacción de `authorization`, `cookie`, `password`, `token`; serializador de peticiones sin cuerpo (`app.js:34-45`).
- Webhook de RevenueCat con comparación de secreto en tiempo constante (`revenuecatWebhook.controller.js:18-24`).
- Token en `flutter_secure_storage` (`token_storage.dart`).
- `HttpExceptionHandler` impone timeout a todas las llamadas HTTP de la app, así que el análisis **no se queda cargando para siempre** (máx. `API_TIMEOUT_SECONDS`, 60 s).
- Router con redirecciones de onboarding/login; formato de `Padre`, `Suscripcion`, `ResumenUso` y `Tarea` alineado entre backend y app.

---

## d) Bugs y riesgos

### Seguridad
1. **Autenticación simulada en la app** (crítico; ver ROTO). En release, cualquiera "entra" con cualquier dato.
2. **Dependencias vulnerables**: `sharp` (procesa imágenes subidas por usuarios → superficie directa) y `zod`. Recomiendo actualizar `sharp` en Fase 2/3 con pruebas; `zod` 4 implica revisar API (decisión del equipo, P5).
3. **Rate limit por IP sin `trust proxy`** (`app.js`): detrás de un balanceador/proxy en producción todos los usuarios compartirían la IP del proxy (o se podría evadir). Configurar `app.set('trust proxy', …)` al desplegar.
4. **`errorHandler.js:74-82`**: fuera de producción devuelve `error.message` de errores no controlados (puede exponer detalles internos si `NODE_ENV` queda mal configurado).
5. **Firma release con llave de debug** (`android/app/build.gradle.kts:34-37`): no publicable en Play Store tal cual.
6. **`POST /suscripcion/cancelar`** cambia el plan a GRATUITO solo en el servidor, sin pasar por la tienda; no es explotable para obtener Premium, pero puede desincronizar el estado con RevenueCat.

### Privacidad (menores)
7. Se persisten `nombreHijo`, `edadHijo`, `gradoEscolar`, `hijoId` por consulta, y existe la colección `Hijo` (contra la regla de negocio).
8. **En el teléfono la foto sí queda en disco**: `image_picker`/`image_cropper` escriben archivos en la caché de la app y nunca se borran; además el historial local guarda `imagenUrl` = ruta del archivo (`historial_service.dart:57-62`) y `ResultView` vuelve a mostrar esa foto (`result_view.dart:172-184`). El criterio "la foto nunca se guarda en disco" se cumple en el servidor, no en el dispositivo (pregunta P4).
9. `geminiVision.provider.js:62-65` registra `error.message` del SDK; normalmente no incluye la imagen, pero conviene registrar solo código/estado.
10. La foto se envía a Google (Gemini). El aviso de privacidad lo menciona de forma general; conviene revisar los términos de uso de datos del plan de Gemini que se contrate (con el plan gratuito de AI Studio Google puede usar los datos para mejorar productos).

### Manejo de errores
11. `GET /tareas/:tareaId` con un id que no es ObjectId → Mongoose `CastError` → cae en 500 `ERROR_INTERNO` en vez de 404 (`tareas.controller.js:70-81`). Igual con un `sub` de JWT no válido.
12. `http_exception_handler.dart:43-49`: cualquier excepción no prevista (p. ej. un `FormatException` o un error de parseo de entidad) se convierte en "No pudimos conectar con el servidor", lo que confunde al papá y oculta bugs.
13. `ScanView._analizar` muestra el error dos veces (snackbar + tarjeta de error) (`scan_view.dart:125-128` y `_buildError`).
14. Mensajes genéricos en login/registro ("Error al crear la cuenta"); no se muestra el motivo real (correo duplicado, contraseña corta).
15. Tras un análisis exitoso, `session.recargar()` → `_refrescar` llama `GET /tareas` (`session_provider.dart:394-401`). **En cuanto el historial responda 403 a gratuitos (Fase 2), el inicio de sesión y la recarga fallarían para todos los usuarios gratuitos** si no se ajusta la app. Ídem en `initialize()`.

### Estados de carga y timeouts
16. Timeout del cliente (60 s, `api_config.dart:46-55`) = timeout de la IA en el servidor (60 s) + tiempo de saneamiento/red: el cliente puede abandonar justo cuando el servidor iba a responder, y el servidor cobra/guarda una consulta que el papá nunca vio. Con los reintentos de la Fase 3 esto empeora. Propuesta: IA 30-35 s por intento, presupuesto total del servidor ≤ 90 s, cliente 120 s solo para `/tareas/analizar`.
17. `AnalysisProvider` usa latencia simulada de 2,6 s en mocks, más 2 s del `MockEduGuiaRepository` y 2 s del `SessionProvider`: el modo mock es lento pero termina.
18. El `Promise.race` del proveedor deja un listener de `abort` colgado por llamada (fuga menor).

### Red / despliegue
19. Solo `android/app/src/debug/AndroidManifest.xml` tiene `usesCleartextTraffic="true"`; en **release** Android bloquea `http://`. iOS solo tiene `NSAllowsLocalNetworking` (`Info.plist:54-58`). Producción requiere HTTPS.
20. `API_URL` (en el `.env` que hoy está en `backend/`) apunta a `http://` + una IP privada de red local; valores por defecto de `ApiConfig` también son `http://` (`api_config.dart:30-33`).

---

## e) Verificación de los puntos sospechados

| # | Sospecha | Veredicto | Evidencia |
|---|---|---|---|
| 1 | La app manda `nombreHijo`, el backend exige que el hijo exista y el registro ya no crea hijos → analizar falla | ✅ **Confirmado.** Agravante: además el login/registro de la app es simulado, así que ni siquiera llega con token. La UI no crea hijos (no hay pantalla que use `agregarHijo`). Con 0 hijos manda `"Mi hijo"` → 404. | `scan_view.dart:114-121`, `api_edu_guia_repository.dart:97-100`, `validators.js:29-34`, `tareas.controller.js:22-33`, `session_provider.dart:97-151` |
| 2 | `injection.dart` usa `kDebugMode \|\| ApiConfig.useMocks` | ✅ **Confirmado.** También define `latenciaSimulada` y el repositorio de pagos mock. | `injection.dart:36, 55-59, 80-81, 86-91` |
| 3 | Solo el manifest de debug permite HTTP; `API_URL` es IP local | ✅ **Confirmado.** Además el `.env` con `API_URL` está en `backend/` y falta en `eduguia_app/`. | `android/app/src/debug/AndroidManifest.xml`, `.../main/AndroidManifest.xml`, `.env.example:8` |
| 4 | Límites 2/10 solo en shared_preferences; backend mensual y `limiteDelPlan()` null | ✅ **Confirmado.** | `scan_quota_service.dart`, `session_provider.dart:55-60`, `domain/suscripcion.js:20-31`, `uso.repository.js:11-18` |
| 5 | `GET /tareas` sin restricción Premium | ✅ **Confirmado** (también `/tareas/:id`). | `tareas.routes.js:34-36` |
| 6 | El validador solo busca fugas en `preguntasGuia` | ✅ **Confirmado.** | `resultadoAnalisis.validator.js:21-25` |
| 7 | Sesión demo automática `demo@eduguia.mx` y textos de demo | ⚠️ **Parcial.** La sesión demo con `demo@eduguia.mx` **ya no está en el código**; solo sobrevive en el README raíz (texto obsoleto). Lo que existe es peor: una **sesión simulada forzada** en login/registro, en debug y release. El mock inventa también un padre si el correo no existe (`mock_edu_guia_repository.dart:51-58`) y devuelve siempre "Fracciones equivalentes" (`in_memory_edu_guia_repository.dart:110-121`). | `README.md:105-111`, `session_provider.dart:107-114, 137-141, 341-366` |
| 8 | ¿Sigue vigente `GEMINI_MODEL`? | ❌ **No.** Según la página oficial de deprecaciones de Google, `gemini-2.0-flash` y `gemini-2.0-flash-001` tienen apagado desde el **1-jun-2026**, con reemplazo recomendado `gemini-3.6-flash`. `gemini-2.5-flash` también está deprecado (apagado desde el 1-dic-2026). Modelos Flash estables actuales: `gemini-3.6-flash` y `gemini-3.8-flash` (el más reciente). El SDK `@google/generative-ai@0.24.1` está **descontinuado**; Google recomienda `@google/genai`. No probé una llamada real porque no hay `GEMINI_API_KEY` configurada. | [Deprecaciones de Gemini](https://aistudio.google.com/docs/deprecations), [Guía de migración al SDK GenAI](https://ai.google.dev/gemini-api/docs/migrate?lang=node), [npm @google/generative-ai](https://npmjs.com/package/@google/generative-ai) |

---

## f) Plan propuesto para las fases 2–5

### Fase 2 — Backend correcto
**Decisión sobre `/hijos`:** propongo **eliminar** las rutas, el controlador, el validador, el repositorio y el modelo `Hijo`, y el campo `hijos` de `Padre` en las respuestas (o dejarlo como `[]` por una versión para no romper la app vieja). Razón: guardar datos de menores sin necesidad es un riesgo legal y contradice la regla de negocio; dejar rutas "sin uso" pero activas sigue permitiendo guardarlos. (Pregunta P3 por si el equipo prefiere mantener `hijos: []`.)

Cambios:
- `validators.js`: quitar `hijos` de registro; `analizarTareaSchema` = `{ gradoEscolar?: "1".."6" }` (sin `nombreHijo`; aceptar y descartar `materiaSugerida` por compatibilidad, o quitarla).
- `domain/suscripcion.js`: `limiteDiarioDelPlan(plan)` → 2/10; `diaActual()` en `America/Mexico_City` (con `Intl.DateTimeFormat`, sin dependencias nuevas) y `reiniciaEn` (medianoche CDMX en ISO).
- `uso.repository.js`: reserva atómica condicional por `{padreId, dia}` (`findOneAndUpdate` con `contador < limite` + upsert, manejando la carrera del índice único) y `liberar`. Nuevo modelo `UsoDiario` (colección nueva, sin rediseñar las demás); el `UsoMensual` puede quedar como estadística o retirarse.
- `errors.js`: `LimiteDiarioError` (429, `LIMITE_DIARIO`, `details: { usadosHoy, limite, reiniciaEn }`), `PremiumRequeridoError` (403, `PREMIUM_REQUERIDO`).
- `suscripcion.service.js`: `reservarConsulta`/`liberarConsulta` diarios; `resumen` con `plan, usadosHoy, limiteDiario, restantes, reiniciaEn` (conservar campos actuales que la app usa); middleware `requierePremium`.
- `tareas.controller.js` / `tareas.routes.js`: sin búsqueda de hijo; `requierePremium` en `GET /tareas` y `GET /tareas/:id`; validar ObjectId → 404.
- `tarea.service.js`, `consulta.model.js`, `serializers.js`: quitar `hijoId/nombreHijo/edadHijo`; guardar `gradoEscolar` elegido (opcional) y la guía nueva; `serializarConsulta` sin `nombreHijo` (o `""`).
- `auth.service.js`, `auth.controller.js`, `container.js`, `routes/index.js`: quitar hijos.
- `errorHandler.js`: mensajes claros para papás; `CastError` → 404.
- `app.js`: `trust proxy` configurable por env.
- `openapi.yaml`: reescribir rutas/esquemas afectados y corregir el historial colgado de `/tareas/analizar`.
- Persistencia de pruebas: repositorios en memoria con la misma interfaz (`test/helpers/repositoriosEnMemoria.js`), sin base real.

### Fase 3 — IA
- `infrastructure/ai/prompts/asesorPedagogico.prompt.js`: prompt nuevo (alcance Mate/Razonamiento 1°-6°, detección de fuera de alcance, ≤5 ejercicios, ejemplo con otros números, ignorar instrucciones en la imagen, sin datos personales) + versión "estricta" para el reintento.
- `infrastructure/ai/resultadoAnalisis.validator.js`: esquema zod del contrato nuevo; anti-fuga sobre **todos** los textos (excepto `ejemploParecido`, que sí se resuelve, pero verificando que no reutilice los números de los ejercicios cuando sea detectable).
- `infrastructure/ai/geminiVision.provider.js`: migrar a `@google/genai`, `GEMINI_MODEL` por defecto `gemini-3.6-flash` (confirmar con `probar:ia`), timeout por intento, 1 reintento ante 429/5xx/red, `maxOutputTokens` mayor, logs sin datos personales.
- `tarea.service.js`: flujo reservar → IA → validar → (fuga: 1 reintento estricto → 502 sin cobrar) → fuera de alcance: liberar cupo y responder 200 con `fueraDeAlcance: true` sin guardar en historial.
- `scripts/probar-ia.js` + script `probar:ia` en `package.json`.
- `config/env.js`, `.env.example`: nuevos valores por defecto.
- Pruebas: `test/resultadoAnalisis.test.js` (JSON válido, roto, fuga, fuera de alcance), `test/tarea.service.test.js` (proveedor falso: ok, fuga+reintento, fuga doble → 502 y liberación, fuera de alcance libera, error transitorio).

### Fase 4 — App (cambios mínimos)
- `lib/injection.dart`: mocks solo con `USE_MOCKS=true`.
- `lib/presentation/state/session_provider.dart`: login/registro reales vía casos de uso; quitar la sesión simulada; `_refrescar` no pide historial si no es Premium y tolera 403; cuota desde `GET /resumen` (local solo como caché); cerrar sesión ante 401.
- `lib/presentation/state/analysis_provider.dart`, `lib/domain/usecases/edu_guia_use_cases.dart`, `lib/domain/repositories/edu_guia_repository.dart`, `lib/data/repositories/api_edu_guia_repository.dart`, `in_memory_edu_guia_repository.dart`, `mock_edu_guia_repository.dart`: `gradoEscolar?` en vez de `nombreHijo`; mocks con el formato nuevo, límite 2/10 y un caso fuera de alcance.
- `lib/domain/entities/tarea.dart` (+ `guia.dart` nuevo), `resumen_uso.dart`, `suscripcion.dart`: parseo de la guía y de `usadosHoy/limiteDiario/restantes`; `nombreHijo` opcional.
- `lib/data/remote/api_client.dart`, `api_exception.dart`, `http_exception_handler.dart`, `api_config.dart`: conservar `details` del error, timeout largo para el análisis, no disfrazar errores de parseo como "sin conexión".
- `lib/presentation/views/scan_view.dart`: selector opcional "¿De qué grado es la tarea?" (1°-6°), quitar selector de hijo, manejo de `LIMITE_DIARIO`/`IA_TIMEOUT`/sin conexión, borrar los archivos temporales de la foto al terminar.
- `lib/presentation/views/result_view.dart`: mini documento con las 6 secciones; vista amable para `fueraDeAlcance` con botón "Escanear otra foto"; no mostrar la foto.
- `lib/presentation/views/history_view.dart` (+ `home_view.dart` en lo mínimo): historial desde el servidor para Premium, paywall ante `PREMIUM_REQUERIDO`. (Ver P6 sobre el historial local.)
- `register_view.dart` / `login_view.dart`: contraseña mínima 8 y mostrar el mensaje real del servidor.
- `lib/presentation/widgets/error_feedback.dart`: títulos por código.
- `eduguia_app/.env.example`, `README.md` (app y raíz): qué falta para producción (HTTPS, `API_URL` https, firma release), quitar el texto de la sesión demo.

### Fase 5 — Verificación
- Backend: `test/api.test.js` ampliado con supertest y repositorios en memoria (registro, login, perfil, analizar ok/fuera de alcance/límite 2 y 10/error de IA libera cupo, resumen, historial 403/200); `npm test` y `npm run check` en verde.
- App: `test/domain/entities_test.dart`, `test/data/repository_test.dart`, `test/presentation/analysis_provider_test.dart`, `test/widget_test.dart` actualizados + prueba nueva del parseo de la guía. Requiere Flutter instalado (P1).
- `docs/REPORTE_FINAL.md`.

---

## Preguntas abiertas para el equipo

- **P1. Flutter no está instalado** en esta máquina. ¿Lo instalo (descarga grande del SDK estable) para correr `flutter analyze`/`flutter test` en las fases 4-5, o me indican una ruta donde ya exista? Sin eso no puedo verificar la app.
- **P2. No hay repositorio Git** en la carpeta (no existe `.git`, ni rama `Fase-beta`). ¿Hago `git init` local con un commit inicial del estado actual para poder hacer commits por fase, o trabajarán sobre otra copia que sí sea el repo?
- **P3. Rutas `/hijos`**: propongo eliminarlas junto con el modelo `Hijo`. ¿Confirman, o prefieren conservar `hijos: []` en la respuesta de `Padre` por compatibilidad con versiones viejas de la app?
- **P4. Foto en el dispositivo**: ¿el criterio "la foto nunca se guarda en disco" aplica también al teléfono? Propongo borrar los archivos temporales de cámara/recorte al terminar el análisis y dejar de mostrar la foto en el resultado.
- **P5. Actualizaciones mayores**: ¿autorizan subir `sharp` (vulnerabilidad alta en el procesamiento de imágenes) y migrar a `@google/genai`? Para `zod` 4 propongo dejarlo para después salvo que quieran resolver ya el aviso de `npm audit`.
- **P6. Historial local vs. servidor**: el historial Premium ¿debe venir solo del servidor (como dice la regla del 403) y eliminar el historial local en `shared_preferences`, o conservar el local como caché sin conexión? También habría que actualizar el aviso de privacidad, que hoy dice que el historial vive en el dispositivo.
- **P7. Archivos `.env`**: ¿muevo el `backend/.env` actual (que contiene variables de la app) a `eduguia_app/.env`? No lo haré sin su permiso porque no debo copiar ni manipular su contenido; ustedes tendrían que crear el `backend/.env` con `MONGODB_URI`, `JWT_SECRET` y `GEMINI_API_KEY` a partir de `.env.example`.
- **P8. Modelo de Gemini**: ¿prefieren `gemini-3.6-flash` (reemplazo oficial recomendado) o `gemini-3.8-flash` (el más reciente)? Propongo 3.6 por defecto, configurable por `GEMINI_MODEL`, y confirmar con `npm run probar:ia` cuando haya clave.
- **P9. `materiaSugerida`**: hoy la app manda vacío siempre. ¿Se elimina del contrato?
- **P10. Fuera de alcance**: ¿cómo responde el servidor? Propongo **200** con `{ tarea: { fueraDeAlcance: true, mensaje } }`, sin guardarlo en el historial y sin gastar cupo.

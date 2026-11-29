# EduGuía

App móvil para papás de niños de primaria. El papá (o el niño) toma una foto de
la tarea y la IA devuelve una **guía** para entender y resolver los ejercicios:
qué está aprendiendo, cómo lo enseña la escuela (SEP), errores comunes, un
ejemplo parecido resuelto con otros números y preguntas guía para el niño.
**La IA nunca da la respuesta final de los ejercicios de la foto.**

- Alcance: Matemáticas y Razonamiento lógico de 1° a 6° de primaria. Otra
  materia u otro nivel recibe un aviso amable que no gasta cupo.
- Plan Gratuito: 2 análisis al día, con anuncio. Plan Premium ($69 MXN/mes):
  10 al día, sin anuncios e historial de guías. El límite lo controla el
  servidor; el día se corta a medianoche de la Ciudad de México.
- Privacidad: solo se registran los datos del papá (nombre, correo y
  contraseña). La foto nunca se guarda: se procesa en memoria, sin metadatos
  EXIF, y también se borra del teléfono al terminar.

## Estructura

| Carpeta | Qué contiene |
|---|---|
| `backend/` | API Node.js + Express (MongoDB, JWT, Google Gemini, RevenueCat) |
| `backend/openapi.yaml` | Contrato HTTP que usa la app |
| `eduguia_app/` | App Flutter (Clean Architecture, Provider, go_router) |
| `docs/` | Diagnóstico y reporte final del trabajo |

Backend por capas: `domain/` (reglas), `application/` (servicios, validadores,
serializadores), `infrastructure/` (IA, privacidad de imagen, RevenueCat y
persistencia), `interfaces/http/` (rutas, controladores, middlewares).

Todo el acceso a datos está en
`backend/src/infrastructure/persistence/repositories/`. Para cambiar de motor de
base de datos basta con implementar esos repositorios con la misma interfaz;
`memoria.js` es una implementación de referencia sin base de datos (se usa en
las pruebas).

## Requisitos

- **Node.js 22 o superior** (lo exige `@google/genai`; está fijado en
  `engines` de `backend/package.json`).
- MongoDB 6 o superior (local o Atlas) para correr el backend real. Las
  pruebas no lo necesitan.
- **Flutter 3.35 o superior** (probado con Flutter 3.50.0 / Dart 3.14).
- Una clave de Google AI Studio para Gemini.
- Para compras reales: cuenta de RevenueCat con productos en App Store
  Connect y Google Play Console.

## Backend

```powershell
cd backend
npm install
Copy-Item .env.example .env   # y edita los valores
npm run dev                   # http://localhost:3000/api  (GET /api/salud)
```

Variables de `backend/.env`:

| Variable | Obligatoria | Para qué |
|---|---|---|
| `MONGODB_URI` | Sí | Conexión a MongoDB |
| `JWT_SECRET` | Sí | Secreto aleatorio de 32+ caracteres para firmar sesiones |
| `JWT_EXPIRES_IN` | No (`30d`) | Duración de la sesión |
| `GEMINI_API_KEY` | Sí | Clave de Google AI Studio |
| `GEMINI_MODEL` | No (`gemini-3.6-flash`) | Modelo de visión de Gemini |
| `AI_TIMEOUT_MS` | No (`30000`) | Tiempo máximo por intento de IA (hay 1 reintento) |
| `MAX_IMAGE_MB` | No (`10`) | Tamaño máximo de la foto |
| `MAX_FUERA_DE_ALCANCE_DIARIO` | No (`5`) | Fotos fuera de alcance al día que no gastan cupo |
| `CORS_ORIGIN` | No (`*`) | Orígenes permitidos |
| `TRUST_PROXY` | No | Saltos de proxy de confianza (p. ej. `1`) detrás de HTTPS |
| `REVENUECAT_SECRET_KEY` | Para compras | Validar compras desde el servidor |
| `REVENUECAT_ENTITLEMENT_ID` | No (`premium`) | Entitlement Premium |
| `REVENUECAT_WEBHOOK_SECRET` | Para compras | Secreto del webhook de RevenueCat |

Pruebas y verificación (no necesitan MongoDB ni claves):

```powershell
cd backend
npm test           # pruebas unitarias, de API (supertest) y con MongoDB en memoria
npm run check      # verificación de sintaxis
npm audit          # dependencias
```

La primera vez, `npm test` descarga un binario de MongoDB para las pruebas de
integración (`mongodb-memory-server`, varios cientos de MB) y lo guarda en
`backend/node_modules/.cache/`. Las demás pruebas usan repositorios en memoria.

Probar la IA real con una foto (opcional, requiere `GEMINI_API_KEY`; no usa
MongoDB y no guarda la foto):

```powershell
npm run probar:ia -- C:\ruta\a\tarea.jpg 3   # el grado (1-6) es opcional
```

## App Flutter

```powershell
cd eduguia_app
Copy-Item .env.example .env   # y edita los valores
flutter pub get
flutter run
```

Variables de `eduguia_app/.env` (se empaquetan dentro de la app: **nunca
pongas secretos aquí**):

| Variable | Valor por defecto | Para qué |
|---|---|---|
| `API_URL` | `http://10.0.2.2:3000/api` (emulador Android) | URL del backend |
| `USE_MOCKS` | `false` | `true` = repositorio simulado, sin backend |
| `MOCK_FUERA_DE_ALCANCE` | `false` | Solo con `USE_MOCKS=true`: `true` = el mock simula fotos fuera de alcance |
| `API_TIMEOUT_SECONDS` | `30` | Llamadas normales |
| `API_ANALYSIS_TIMEOUT_SECONDS` | `120` | Análisis de la foto (debe superar el tiempo de la IA) |

`API_URL` según el dispositivo: emulador Android `http://10.0.2.2:3000/api`;
simulador iOS `http://127.0.0.1:3000/api`; teléfono físico, la IP LAN de tu
equipo (por ejemplo `http://192.168.1.50:3000/api`). También se puede
sobrescribir sin tocar `.env`:

```powershell
flutter run --dart-define=API_BASE_URL=http://10.0.2.2:3000/api
flutter run --dart-define=EDUGUIA_USAR_MOCK=true
```

Modo simulado (`USE_MOCKS=true`): aplica las mismas reglas que el servidor
(contraseña de 8+ caracteres, 2/10 análisis al día, historial solo Premium,
tope de fotos fuera de alcance). Por defecto **siempre devuelve una guía
válida**. Para ver el aviso de "fuera de alcance" sin backend, agrega a
`eduguia_app/.env`:

```
USE_MOCKS=true
MOCK_FUERA_DE_ALCANCE=true
```

Con eso, la 2.ª foto de cada tres en la sesión simulada (2.ª, 5.ª, 8.ª…) se
trata como "fuera de alcance" (no gasta cupo). También funciona con
`--dart-define=MOCK_FUERA_DE_ALCANCE=true`. Nada se conserva al cerrar la app.

Para probar en un Android físico contra el backend local, sigue
[docs/PRUEBA_EN_TELEFONO.md](docs/PRUEBA_EN_TELEFONO.md).

Compras con RevenueCat (sin estas llaves se usa el pago simulado):

```powershell
flutter run `
  --dart-define=REVENUECAT_GOOGLE_API_KEY=goog_xxx `
  --dart-define=REVENUECAT_APPLE_API_KEY=appl_xxx `
  --dart-define=REVENUECAT_ENTITLEMENT_ID=premium
```

Verificación:

```powershell
cd eduguia_app
flutter analyze
flutter test
```

## Flujo principal

1. `POST /api/auth/registro` o `POST /api/auth/login` devuelve un JWT, que la
   app guarda en almacenamiento seguro; al abrirla se restaura con
   `GET /api/auth/perfil`.
2. `POST /api/tareas/analizar` recibe `imagen` y `gradoEscolar` opcional (1 a 6)
   como `multipart/form-data`. El servidor reserva un análisis del día, limpia
   la foto en memoria, llama a Gemini, valida la guía (con un reintento si
   revela una respuesta) y guarda solo el resultado pedagógico.
3. `GET /api/resumen` es la fuente de verdad del contador que muestra la app.
4. Historial (`GET/DELETE /api/tareas`) solo para Premium; borrar está
   permitido siempre al dueño.
5. RevenueCat activa Premium y el backend lo confirma con
   `POST /api/suscripcion/validar` o con el webhook.

## Qué falta para producción

- **Base de datos definitiva:** la decide otro integrante del equipo. Hoy se
  usa MongoDB; cambiar de motor solo requiere reimplementar
  `backend/src/infrastructure/persistence/repositories/`. Todo lo que hay que
  saber está en [docs/CAPA_DE_DATOS.md](docs/CAPA_DE_DATOS.md).
- **Despliegue con HTTPS:** publicar el backend detrás de HTTPS (y configurar
  `TRUST_PROXY`), y compilar la app con `API_URL=https://…`. Android en
  release bloquea `http://` (solo el manifiesto de debug lo permite) e iOS solo
  permite HTTP en red local.
- **Firma de la app:** el build release de Android aún se firma con la llave
  de debug (`android/app/build.gradle.kts`).
- **RevenueCat real:** productos y entitlement configurados en las tiendas,
  llaves en `--dart-define` y `REVENUECAT_*` en el servidor.
- **Anuncios reales:** el anuncio antes de cada análisis gratuito es una
  pantalla simulada (`ad_interstitial.dart`); falta integrar la red de anuncios.
- **Clave y uso de datos de Gemini:** usar un plan de pago cuyos términos no
  permitan usar las fotos para entrenar modelos, y confirmar el modelo con
  `npm run probar:ia`.

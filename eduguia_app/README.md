# EduGuía (Flutter)

App móvil de EduGuía con **Clean Architecture**. Instrucciones completas,
variables y pendientes para producción: ver el [README principal](../README.md).

## Arquitectura

```
lib/
  domain/        # Entidades (Padre, Tarea/guía, Suscripcion, ResumenUso), contratos y casos de uso
  data/          # ApiEduGuiaRepository (backend), Mock/InMemory (sin backend), cliente HTTP, cachés locales
  presentation/  # SessionProvider, AnalysisProvider, vistas y widgets
  core/          # Tema, go_router, errores
```

- **Sesión real:** `SessionProvider` usa el repositorio (backend, o el mock solo
  con `USE_MOCKS=true`), guarda el token en `flutter_secure_storage`, restaura
  la sesión al abrir y cierra sesión si el servidor responde 401.
- **Cupo diario:** viene de `GET /resumen`; `shared_preferences` solo guarda
  una caché para mostrarlo sin conexión.
- **Escanear:** foto → recorte → grado opcional (1° a 6°) → análisis. La foto
  se conserva en la caché del teléfono **solo mientras el papá está en el
  flujo de análisis**, para poder reintentar sin tomarla de nuevo si falla la
  conexión o la IA (`data/services/fotos_temporales_service.dart`). Se borra
  cuando el análisis sale bien, cuando el error no se arregla reintentando
  (límite, foto inválida, sesión vencida), al cambiar de foto, al salir de la
  pantalla, al cerrar la app y, si el sistema la cerró sin avisar, al volver a
  abrirla (solo se guarda la **ruta** pendiente de borrar, nunca la imagen).
  Un reintento no vuelve a mostrar el anuncio de los gratuitos.
- **Mock:** con `USE_MOCKS=true` siempre devuelve una guía válida. Para ver el
  aviso de fuera de alcance pon también `MOCK_FUERA_DE_ALCANCE=true` en `.env`
  (la 2.ª foto de cada tres se simula fuera de alcance).
- **Resultado:** mini documento con "Lo que está aprendiendo", "Cómo lo
  enseñan en la escuela", "Errores comunes", "Ejemplo parecido resuelto",
  "Ejercicios de la foto" (pistas + 3 preguntas guía) y "Para tu hijo". Si la
  foto está fuera de alcance se muestra un aviso amable.
- **Errores:** `presentation/widgets/error_info.dart` traduce cada código del
  backend (`LIMITE_DIARIO`, `LIMITE_FUERA_DE_ALCANCE`, `PREMIUM_REQUERIDO`,
  `IA_TIMEOUT`, 502 de la IA, sin conexión…) a un título, mensaje y acciones.
- **Historial:** solo Premium, leído del servidor; la copia local es caché.
- **Marca nativa:** icono y splash con `flutter_launcher_icons` y
  `flutter_native_splash` desde `assets/branding/`
  (`tool/generate_branding_assets.ps1`).

## Ejecutar

```bash
# Si Flutter no está en PATH:
#   %USERPROFILE%\develop\flutter\bin\flutter.bat
cp .env.example .env
flutter pub get
flutter test
flutter run
```

# Probar EduGuía en un Android físico

Cómo instalar la app (build **debug**) en un teléfono Android y hacer que hable
con el backend que corre en tu PC con Windows. Tiempo: ~20 minutos la primera vez.

## Qué necesitas

- La PC y el teléfono **en la misma red wifi** (no la red de invitados, que
  suele aislar los equipos entre sí).
- Node.js 22+, Flutter y el SDK de Android (el `flutter doctor` debe salir
  bien para Android).
- MongoDB accesible (local o Atlas) y `backend/.env` con `MONGODB_URI`,
  `JWT_SECRET` y `GEMINI_API_KEY` reales.
- Un cable USB y la **depuración USB** activada en el teléfono (Ajustes →
  Acerca del teléfono → tocar 7 veces "Número de compilación" → Opciones de
  desarrollador → Depuración USB).

## 1. Levantar el backend

```powershell
cd backend
npm install
npm run dev        # escucha en el puerto 3000, en todas las interfaces
```

Comprueba en la PC: <http://localhost:3000/api/salud> debe responder.

## 2. Averiguar la IP de la PC

```powershell
ipconfig
```

Busca el adaptador **Wi-Fi** → "Dirección IPv4", por ejemplo `192.168.1.50`.
(No uses la de adaptadores virtuales como WSL, Hyper-V o VirtualBox.) La IP
puede cambiar al reconectarte a la wifi: si la app deja de conectar, revísala.

## 3. Abrir el puerto 3000 en el firewall de Windows

En una PowerShell **como administrador**:

```powershell
New-NetFirewallRule -DisplayName "EduGuia backend 3000" -Direction Inbound `
  -Protocol TCP -LocalPort 3000 -Action Allow -Profile Private
```

Si tu wifi está marcada como red **Pública**, cámbiala a **Privada** (Ajustes →
Red e Internet → Wi-Fi → la red → Tipo de perfil de red) o usa
`-Profile Private,Public` solo mientras pruebas. Al terminar puedes quitarla:

```powershell
Remove-NetFirewallRule -DisplayName "EduGuia backend 3000"
```

Comprueba desde el **navegador del teléfono**:
`http://192.168.1.50:3000/api/salud` (con tu IP). Si no carga, el problema es
de red o firewall, no de la app.

## 4. Configurar la app

En `eduguia_app/.env`:

```
API_URL=http://192.168.1.50:3000/api
USE_MOCKS=false
```

`USE_MOCKS=false` es obligatorio: con `true` la app usa datos simulados y no
habla con el backend. `MOCK_FUERA_DE_ALCANCE` no se usa con `USE_MOCKS=false`.

## 5. Instalar el build debug

Con el teléfono conectado por USB (acepta el aviso "¿Permitir depuración USB?"):

```powershell
cd eduguia_app
flutter devices          # el teléfono debe aparecer
flutter run              # compila en debug e instala
```

Alternativa sin `flutter run`: `flutter build apk --debug` y luego
`adb install -r build\app\outputs\flutter-apk\app-debug.apk`.

Tiene que ser **debug**: solo el manifiesto de debug permite `http://`. Un
build release bloquea las conexiones sin HTTPS y la app mostrará "Sin
conexión".

## 6. Lista de verificación

Marca cada punto en el teléfono. Si algo falla, anota el paso, el mensaje que
salió y la hora (para buscarlo en los logs del backend).

**Cámara**
- [ ] "Abrir cámara" pide permiso de cámara la primera vez y abre la cámara.
- [ ] Si niegas el permiso, aparece un mensaje claro (no se cierra la app).
- [ ] "Elegir de la galería" también funciona.

**Recorte**
- [ ] Después de la foto se abre el editor de recorte.
- [ ] La vista previa muestra la imagen recortada.
- [ ] Si cancelas el recorte se usa la foto completa.

**Login y registro**
- [ ] El registro pide solo nombre, correo y contraseña (rechaza menos de 8 caracteres).
- [ ] Un correo ya registrado muestra un mensaje claro.
- [ ] Login con contraseña equivocada no entra y lo explica.

**Sesión persistente**
- [ ] Cierra la app por completo (quítala de recientes) y ábrela: sigue con la sesión iniciada.
- [ ] "Cerrar sesión" regresa al login y, al reabrir, sigue cerrada.

**Guía**
- [ ] Con una tarea de matemáticas de primaria llega la guía (puede tardar hasta un minuto).
- [ ] Tiene las secciones (qué aprende, cómo lo enseñan, errores comunes, ejemplo parecido, ejercicios, para tu hijo).
- [ ] **No** aparece la respuesta final de los ejercicios de la foto.
- [ ] Elegir el grado (1°–6°) se refleja en la guía.
- [ ] Una foto de otra materia muestra el aviso amable y no baja el contador.

**Límite diario**
- [ ] Con plan gratuito, el contador baja de 2 a 1 a 0.
- [ ] El 3.er análisis del día muestra "Ya usaste tus análisis gratis de hoy" con invitación a Premium.

**Historial**
- [ ] Con plan gratuito, el historial muestra la invitación a Premium (no las guías).
- [ ] Con Premium (pago simulado), aparecen las guías del servidor, se pueden abrir, eliminar una y limpiar todo.

**Borrado de la foto**
- [ ] Con el modo avión activado al analizar: sale "Sin conexión" y el botón **"Reintentar con la misma foto"**. Desactiva el modo avión, toca reintentar y llega la guía sin tomar otra foto.
- [ ] Después de un análisis correcto, la foto ya no está en la caché.
- [ ] Tras un error, sal de la pantalla (ve a Inicio) y la foto se borra.
- [ ] Cómo revisarlo (teléfono conectado, build debug):

  ```powershell
  adb shell run-as mx.eduguia.eduguia_app ls -laR cache
  ```

  Con una foto en pantalla verás los `.jpg` de la cámara/recorte; tras el
  análisis correcto o al salir del flujo, ya no deben estar
  (`mx.eduguia.eduguia_app` es el `applicationId` de
  `eduguia_app/android/app/build.gradle.kts`).
- [ ] La foto **no** aparece en la galería del teléfono por haber usado la app.

## Problemas comunes

| Síntoma | Causa probable |
|---|---|
| "Sin conexión" en todo | IP equivocada en `API_URL`, firewall, wifi distinta o build release. Prueba primero `/api/salud` en el navegador del teléfono. |
| El login "funciona" con cualquier correo | `USE_MOCKS=true` en `.env`. Cambia a `false` y vuelve a compilar (el `.env` se empaqueta dentro de la app). |
| "No pudimos preparar la guía" | `GEMINI_API_KEY` vacía o inválida en `backend/.env`; revisa los logs del backend. |
| Cambié `.env` y no pasa nada | El `.env` se empaqueta al compilar: detén `flutter run` y vuelve a ejecutarlo (el hot reload no lo recarga). |

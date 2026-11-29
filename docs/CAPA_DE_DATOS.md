# Capa de datos de EduGuía

> Para quien va a elegir la base de datos definitiva. Describe lo que existe
> hoy (MongoDB con Mongoose), lo que el resto del backend espera de la capa de
> datos y qué habría que cambiar para usar otro motor. **No implementa ninguna
> migración.**

## 1. Dónde vive la capa de datos

```
backend/src/
  config/database.js                         ← conexión a MongoDB (se llama desde server.js)
  container.js                               ← elige los repositorios (crearRepositoriosMongo)
  infrastructure/persistence/
    mongoose/models/                         ← esquemas: padre, suscripcion, uso_diario, consulta
    repositories/
      index.js                               ← crearRepositoriosMongo(): los 4 repositorios
      padre.repository.js
      suscripcion.repository.js
      uso.repository.js
      consulta.repository.js
      memoria.js                             ← el mismo contrato sin base de datos (pruebas)
backend/test/mongo.test.js                   ← pruebas de integración con MongoDB real en memoria
```

Los servicios (`application/services/*`), los controladores y el middleware de
autenticación **solo** llaman a los métodos de los cuatro repositorios. Nadie
fuera de `infrastructure/persistence/` importa Mongoose. Cambiar de motor es
escribir otra función como `crearRepositoriosMongo()` que devuelva los mismos
cuatro objetos con los mismos métodos.

## 2. Entidades actuales

Los nombres de colección son los que Mongoose genera a partir del modelo.
Todas las fechas se guardan en UTC. `_id` es un `ObjectId` (24 caracteres hex)
que el resto del código trata como texto (`_id.toString()`).

### 2.1 `padres` (modelo `Padre`)

Cuenta del papá o la mamá. Es el único dato personal que se guarda.

| Campo | Tipo | Reglas |
|---|---|---|
| `_id` | ObjectId | Clave primaria. Va como `sub` dentro del JWT. |
| `nombre` | string | Obligatorio, 2–120 caracteres, recortado. |
| `correo` | string | Obligatorio, **único**, en minúsculas, máx. 254. |
| `passwordHash` | string | Obligatorio. Hash bcrypt. **No se devuelve** en las consultas normales (`select: false`) ni al serializar. |
| `plan` | enum `GRATUITO` \| `PREMIUM` | Por defecto `GRATUITO`. Copia informativa; la fuente de verdad es `suscripciones`. |
| `revenueCatAppUserId` | string \| null | Id del usuario en RevenueCat. |
| `fechaRegistro` | fecha | Por defecto, ahora. |

Índices: `correo` único · `plan` · `revenueCatAppUserId` (disperso).

### 2.2 `suscripcions` (modelo `Suscripcion`)

Una por papá. Decide el plan vigente (Premium vencido = gratuito).

| Campo | Tipo | Reglas |
|---|---|---|
| `_id` | ObjectId | |
| `padreId` | ObjectId → `padres` | Obligatorio, **único** (relación 1 a 1). |
| `plan` | enum `GRATUITO` \| `PREMIUM` | Por defecto `GRATUITO`. |
| `estado` | enum `ACTIVA` \| `CANCELADA` \| `EXPIRADA` | Por defecto `ACTIVA`. |
| `proveedor` | enum `NONE` \| `REVENUECAT` | Por defecto `NONE`. |
| `revenueCatAppUserId` | string \| null | |
| `entitlementId` | string | Por defecto `''`. |
| `fechaInicio` | fecha | Por defecto, ahora. |
| `fechaRenovacion` | fecha \| null | Si ya pasó, el plan efectivo es `GRATUITO` (`domain/suscripcion.js → planEfectivo`). |
| `actualizadoEn` | fecha | Se pone en cada actualización. |

Índices: `padreId` único · `revenueCatAppUserId` (disperso).

### 2.3 `usodiarios` (modelo `UsoDiario`)

Contador de análisis por papá y por día. Es la pieza más delicada (ver §3.3).

| Campo | Tipo | Reglas |
|---|---|---|
| `_id` | ObjectId | |
| `padreId` | ObjectId → `padres` | Obligatorio. |
| `dia` | string `YYYY-MM-DD` | Obligatorio. Día **en hora de la Ciudad de México** (`America/Mexico_City`), calculado en el servidor (`diaActual`). |
| `contador` | entero ≥ 0 | Análisis reservados/gastados ese día. |
| `fueraDeAlcance` | entero ≥ 0 | Fotos fuera de alcance de ese día (tope anti-abuso, por defecto 5). |

Índices: **`(padreId, dia)` único** — de él depende la reserva atómica.

### 2.4 `consultas` (modelo `Consulta`)

Guía pedagógica guardada (historial, que solo ve Premium). **No guarda la
foto ni datos del niño.**

| Campo | Tipo | Reglas |
|---|---|---|
| `_id` | ObjectId | Id que la app usa para ver o borrar una guía. |
| `padreId` | ObjectId → `padres` | Obligatorio. |
| `gradoEscolar` | enum `''`, `'1'`…`'6'` | Grado que eligió el papá (opcional; `''` = no sabe). |
| `mensaje` | string ≤ 700 | |
| `materia` | string ≤ 80 | Obligatorio. |
| `tema` | string ≤ 200 | |
| `gradoEstimado` | string ≤ 60 | Lo que estimó la IA. |
| `paraElPapa` | objeto | `queEstaAprendiendo` (≤ 1500), `comoLoEnsenaLaEscuela` (≤ 1800), `erroresComunes` (lista de textos). |
| `ejemploParecido` | objeto | `planteamiento` (≤ 1000), `pasos` (lista de textos). |
| `ejercicios` | lista (≤ 5) | Cada uno: `queSePide` (≤ 600), `pistas` (lista), `preguntasGuia` (lista, 3). |
| `paraElNino` | string ≤ 700 | |
| `estado` | enum `COMPLETADA` \| `ERROR` | Hoy solo se guardan `COMPLETADA`. |
| `modeloIA` | string | Por ejemplo `gemini-3.6-flash`. |
| `duracionMs` | entero ≥ 0 | Tiempo de la IA. |
| `creadoEn` | fecha | Por defecto, ahora. |

Índices: `padreId` · **`(padreId, creadoEn desc)`** para el historial.

Guías antiguas: pueden traer `temaDetectado`, `metodoSEP` y `preguntasGuia` en
la raíz. `application/serializers.js` las adapta al formato nuevo; si se migra
de motor, o se convierten en la migración o se conserva esa lectura.

Las fotos fuera de alcance **no** crean una consulta: solo suben
`usodiarios.fueraDeAlcance`.

## 3. Operaciones que exige cada repositorio

Todos los métodos son asíncronos. Los documentos devueltos deben tener `_id`
(con `toString()`) y los campos de las tablas anteriores.

### 3.1 `padreRepository`

| Método | Qué hace | Quién lo usa |
|---|---|---|
| `crear(datos)` | Inserta un papá. Si el correo ya existe lanza `AppError` 409 `CORREO_DUPLICADO` (**la unicidad la debe garantizar el motor**, no una búsqueda previa: dos registros simultáneos con el mismo correo deben dar 201 + 409). | Registro |
| `buscarPorId(id)` | Devuelve el papá o `null` (también `null` si el id no tiene formato válido, nunca un error 500). | Middleware de autenticación (en **cada** petición autenticada), webhook |
| `buscarPorCorreo(correo)` | Búsqueda por correo normalizado (minúsculas, sin espacios). | Registro |
| `buscarPorCorreoConPassword(correo)` | Igual, pero incluye `passwordHash`. Es el único método que lo devuelve. | Login |
| `buscarPorRevenueCatAppUserId(id)` | | Webhook de RevenueCat |
| `actualizarPlan(id, plan)` | Actualiza la copia de `plan`. | Webhook / validación de compra |
| `vincularRevenueCat(id, appUserId)` | | Webhook / validación de compra |
| `eliminarPorId(id)` | Borra la cuenta. Hoy solo se usa para deshacer un registro a medias. | Registro (rollback) |

### 3.2 `suscripcionRepository`

| Método | Qué hace |
|---|---|
| `obtenerOCrear(padreId)` | Devuelve la suscripción; si no existe, la crea como `GRATUITO`/`ACTIVA`/`NONE` **de forma atómica** (upsert): dos peticiones simultáneas no deben crear dos filas ni fallar. Se llama en casi todas las peticiones (cupo, resumen, analizar, historial). |
| `obtenerPorPadre(padreId)` | Lectura simple. |
| `buscarPorRevenueCatAppUserId(id)` | |
| `actualizarPorPadre(padreId, cambios)` | Upsert con `actualizadoEn = ahora`. |
| `eliminarPorPadre(padreId)` | Rollback del registro. |

### 3.3 `usoRepository` — la reserva atómica del cupo diario

| Método | Qué hace |
|---|---|
| `reservar({ padreId, dia, limite })` | **Atómico.** Si `contador < limite`, lo incrementa en 1 y devuelve `{ permitido: true, contador }`. Si no, no cambia nada y devuelve `{ permitido: false, contador }`. Crea la fila del día si no existe. |
| `liberar({ padreId, dia })` | Resta 1 si `contador > 0` (cuando el análisis falla o la foto es fuera de alcance dentro del tope). |
| `registrarFueraDeAlcance({ padreId, dia, limite })` | **Atómico**, igual que `reservar`, sobre `fueraDeAlcance`. La fila ya existe porque antes se reservó. |
| `obtener({ padreId, dia })` | Fila del día o `null` (para `GET /resumen`). |

**Cómo se usa** (`tarea.service.js → analizar`):

1. `reservar` **antes** de llamar a la IA. Si no hay cupo: 429 `LIMITE_DIARIO`
   sin gastar IA.
2. Se llama a Gemini (hasta ~60 s con reintento).
3. Si la IA falla, la foto es inválida o es fuera de alcance dentro del tope:
   `liberar`. Si sale bien, la reserva se queda (cuenta como usado).

**Por qué debe ser atómica.** El límite (2 gratuito / 10 Premium) es lo que
acota el costo de la IA y es una regla de negocio. Si la operación fuera "leer
el contador → comparar → escribir contador+1" en pasos separados, dos o más
peticiones simultáneas del mismo papá (doble toque, reintentos de red, un
script) leerían el mismo valor, todas pasarían la comparación y el papá
gastaría más análisis que su límite. La prueba de integración
`backend/test/mongo.test.js` lo comprueba: 6 peticiones simultáneas con plan
gratuito → **exactamente 2** aceptadas; 14 con Premium → **exactamente 10**.
Cualquier motor nuevo debe pasar esa misma prueba.

Implementación actual en MongoDB: `findOneAndUpdate({ padreId, dia, contador:
{ $lt: limite } }, { $inc: { contador: 1 } }, { upsert: true })`. Si la fila ya
está en el límite, el upsert intenta insertar otra y choca con el índice único
`(padreId, dia)`; ese error se captura y se reintenta sin upsert. El índice
único es el que impide filas duplicadas del mismo día.

### 3.4 `consultaRepository`

| Método | Qué hace |
|---|---|
| `crear(datos)` | Guarda la guía (§2.4). |
| `listarPorPadre(padreId, { limite = 50, salto = 0 })` | Más recientes primero; `limite` máximo 100. Usa el índice `(padreId, creadoEn desc)`. |
| `buscarPorIdYPadre(id, padreId)` | Solo si la guía es de ese papá; `null` si no existe, no es suya o el id es inválido. |
| `contarPorPadre(padreId)` | Total de guías (para el resumen). |
| `eliminarPorIdYPadre(id, padreId)` | Borra solo si es del papá; devuelve cuántas borró (0 o 1). |
| `eliminarPorPadre(padreId)` | "Limpiar historial"; devuelve cuántas borró. |

Regla: **toda** lectura o borrado de guías filtra por `padreId`. Nunca se
consulta una guía solo por su id.

## 4. Lo que NUNCA se guarda

| Dato | Dónde se garantiza |
|---|---|
| **La foto** (ni el archivo, ni el buffer, ni una URL, ni un hash, ni los metadatos EXIF) | `upload.js` usa multer en memoria; `imagen.privacy.js` quita metadatos; el buffer se llena de ceros al terminar; los esquemas no tienen ningún campo de imagen. Probado en `mongo.test.js`. |
| **Datos del niño** (nombre, edad, escuela, foto) | El registro rechaza `hijos`; analizar rechaza `nombreHijo`; el prompt pide no repetir datos personales. No existe ninguna tabla de hijos. |
| La contraseña en claro | Solo `passwordHash` (bcrypt). |
| El texto del prompt o la respuesta cruda de la IA | Solo se guarda la guía ya validada. |
| Tokens JWT | No se guardan (son sin estado; caducan solos). |

Los logs del servidor tampoco incluyen correo, nombre, token, contraseña ni
imagen. Si el motor nuevo tiene registro de consultas (query logs), revisar que
no se active con los valores de los parámetros en producción.

## 5. Volumen estimado por usuario

Supuestos: guía completa de 3–6 KB en JSON (los límites de §2.4 la topan en
~20 KB en el peor caso).

| Entidad | Por papá | Tamaño |
|---|---|---|
| `padres` | 1 fila | ~0.3 KB |
| `suscripcions` | 1 fila | ~0.3 KB |
| `usodiarios` | 1 fila por día **con uso** | ~0.1 KB cada una |
| `consultas` | 1 por análisis válido (máx. 2/día gratuito, 10/día Premium) | ~3–6 KB cada una |

Escenarios por papá y por año:

- **Gratuito activo** (2 análisis, 4 días a la semana): ~420 consultas y ~210
  filas de uso → ~2–3 MB/año. Ojo: hoy las guías de los gratuitos **también se
  guardan** aunque no puedan ver el historial (si pasan a Premium lo ven).
- **Premium intenso** (5 análisis al día, 5 días a la semana): ~1,300 consultas
  → ~5–8 MB/año.
- **Peor caso Premium** (10 al día, todos los días): ~3,650 consultas → ~20 MB/año.

Ejemplo: 10,000 papás con mezcla 90 % gratuito / 10 % Premium ≈ 30 GB/año,
dominado por `consultas`. Lecturas por petición autenticada: 1 (`padres` por
id) + 1 (`suscripcions`), y en analizar 1–3 escrituras en `usodiarios` y 1 en
`consultas`.

Recomendaciones (decisiones de negocio, **no implementadas**): caducar las
filas de `usodiarios` con más de ~90 días (no se vuelven a leer) y decidir una
retención para `consultas` (por ejemplo, no guardar las de gratuitos o
borrarlas tras N meses), y un borrado de cuenta completo (`padres` +
`suscripcions` + `usodiarios` + `consultas`).

## 6. Si se migra a otro motor (por ejemplo PostgreSQL / Supabase)

Qué cambiar, sin tocar servicios, controladores ni la app:

1. **Repositorios nuevos.** Una función `crearRepositoriosPostgres()` (o el
   nombre que sea) con los cuatro repositorios y los mismos métodos de §3.
   Cambiar `container.js` para usarla y `config/database.js` + `server.js` para
   abrir/cerrar la conexión (pool de `pg`, Prisma, Drizzle, o el cliente de
   Supabase). Agregar la variable de conexión a `config/env.js` y
   `.env.example`.

2. **Ids.** Hoy son `ObjectId` y el código usa `documento._id.toString()` y
   valida el formato con `/^[a-f0-9]{24}$/`. Opciones: (a) devolver objetos con
   `_id` (por ejemplo `uuid` mapeado a `_id`) para no tocar nada más, o
   (b) cambiar `idDe()` en `application/serializers.js`, `firmarToken()` en
   `auth.service.js` y las validaciones de formato de `padre.repository.js` y
   `consulta.repository.js` (ids inválidos deben seguir dando `null` → 404, no
   500). Los JWT emitidos con ids viejos dejarán de valer: los papás tendrán
   que iniciar sesión otra vez.

3. **Esquema sugerido.**
   - `padres(id, nombre, correo UNIQUE, password_hash, plan, revenuecat_app_user_id, fecha_registro)`.
     Guardar `correo` ya en minúsculas o usar `citext`.
   - `suscripciones(id, padre_id UNIQUE REFERENCES padres ON DELETE CASCADE, plan, estado, proveedor, revenuecat_app_user_id, entitlement_id, fecha_inicio, fecha_renovacion, actualizado_en)`.
   - `uso_diario(padre_id REFERENCES padres ON DELETE CASCADE, dia DATE, contador INT NOT NULL DEFAULT 0 CHECK (contador >= 0), fuera_de_alcance INT NOT NULL DEFAULT 0, PRIMARY KEY (padre_id, dia))`.
     `dia` sigue calculándose en el servidor con `diaActual()` (hora de CDMX),
     **no** con `CURRENT_DATE` de la base, que usa la zona del servidor de BD.
   - `consultas(id, padre_id REFERENCES padres ON DELETE CASCADE, grado_escolar, materia, tema, ..., creado_en)`
     con índice `(padre_id, creado_en DESC)`. Las partes anidadas
     (`paraElPapa`, `ejemploParecido`, `ejercicios`) caben bien en columnas
     `JSONB`: la app siempre lee la guía completa y nunca filtra por ellas.
   - Los `enum` pueden ser `CHECK` o tipos `ENUM`.

4. **Reserva atómica en SQL** (una sola sentencia, sin transacciones largas):

   ```sql
   INSERT INTO uso_diario (padre_id, dia, contador)
   VALUES ($1, $2, 1)
   ON CONFLICT (padre_id, dia) DO UPDATE
     SET contador = uso_diario.contador + 1
     WHERE uso_diario.contador < $3
   RETURNING contador;
   -- Sin fila devuelta → sin cupo (leer el contador actual para el 429).
   ```

   Igual para `fuera_de_alcance`. `liberar` es
   `UPDATE ... SET contador = contador - 1 WHERE ... AND contador > 0`. **No**
   usar "SELECT y luego UPDATE" sin bloqueo. Para `obtenerOCrear` de la
   suscripción: `INSERT ... ON CONFLICT (padre_id) DO NOTHING` y luego `SELECT`
   (o `DO UPDATE ... RETURNING`).

5. **Correo duplicado.** Capturar la violación de unicidad (`23505` en
   PostgreSQL) en `padreRepository.crear` y convertirla en el mismo `AppError`
   409 `CORREO_DUPLICADO`.

6. **`passwordHash` oculto.** En SQL no existe `select: false`: los métodos
   normales deben listar columnas explícitas sin `password_hash`, y solo
   `buscarPorCorreoConPassword` la incluye. La serialización de `padres` nunca
   debe devolverla.

7. **Supabase en particular.** El backend se conecta con la cadena de conexión
   de Postgres (o la `service_role` key) **solo desde el servidor**; la app no
   habla con Supabase directamente, así las reglas (cupo, Premium, borrar solo
   lo propio) siguen en el backend. Si algún día la app leyera directo, haría
   falta RLS por `padre_id` en todas las tablas. Supabase Auth no se usa: el
   login es propio (bcrypt + JWT); adoptarlo sería un cambio aparte.

8. **Guías con formato anterior.** Convertirlas en la migración de datos al
   formato nuevo, o conservar los campos viejos en un `JSONB` para que
   `serializers.js` las siga leyendo.

9. **Pruebas.** Adaptar `backend/test/mongo.test.js` al motor nuevo (por
   ejemplo con Postgres en Docker o `pg-mem`): debe seguir pasando el flujo
   completo, la concurrencia (6 → 2, 14 → 10), la liberación del cupo, el tope
   de fuera de alcance, el registro simultáneo con el mismo correo (201 + 409),
   el borrado solo del dueño y la comprobación de que ni la foto ni datos del
   niño llegan a la base. Las pruebas que usan `memoria.js` no cambian.

10. **Fuera de la base de datos.** El límite de ráfagas (`express-rate-limit`)
    vive en la memoria del proceso; con varias instancias del backend habría
    que moverlo a un almacén compartido (Redis o la propia base). No afecta al
    cupo diario, que ya está en la base.

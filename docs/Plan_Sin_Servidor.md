# Plan: Matix sin servidor propio y sin IA (2.0 · rumbo nuevo)

Decidido por Gian el 2 de diciembre de 2026. Estado: **PLAN EN REVISIÓN** (no
hay código aún).

## Por qué

- El cerebro vivía en Railway y el servicio ya no existe ("Application not
  found"). Supabase (plan free) estuvo pausado desde julio; se restauró el
  2-dic-2026 con los datos intactos (30 tareas, 26 eventos, 46 tablas, 21 MB).
- Gian quiere: **cero costo fijo**, **lo mínimo de llamadas de IA** (lógica
  programada, determinista) y que todo siga funcionando **con la PC apagada**.

## Arquitectura destino

```
Teléfono (Flutter)                         Supabase (free, siempre arriba)
  ├─ UI del hub                              ├─ Postgres + RLS (solo el dueño)
  ├─ Capa de comandos en Dart  ── HTTPS ──>  ├─ Auth (1 usuario, registro cerrado)
  │   (parser de fechas, ruta rápida,        ├─ pg_cron + Edge Function
  │    reglas: repetición, papelera…)        │    └─ push FCM de recordatorios
  ├─ Voz y "Oye Matix" en el teléfono        └─ Realtime (canal del agente PC)
  └─ Notificaciones (FCM + locales)
PC (opcional): agente_pc escucha Realtime; Obsidian (fase aparte)
```

Qué sigue funcionando con la PC apagada: TODO salvo controlar la propia PC.

## Principios (mejores prácticas que rigen todas las fases)

1. **Seguridad primero**: la app usa la *anon key* (pública por diseño) y un
   usuario autenticado; RLS en TODAS las tablas con política "solo el dueño".
   La *service_role* nunca va en la app. Registro de usuarios cerrado.
2. **Invariantes en la base, no en el cliente**: lo que debe cumplirse siempre
   (crear la siguiente instancia al completar una tarea repetida, sincronizar
   el árbol del proyecto y el set del día, `actualizado_en`) va en funciones
   Postgres (`rpc`) atómicas o triggers. Así vale igual para la app, el agente
   PC o cualquier cliente futuro, y no se duplica la lógica.
3. **Paridad probada al portar**: cada pieza que pasa de Python a Dart (parser
   de fechas, ruta rápida, horario) se porta con sus casos de prueba
   exportados a un archivo compartido de fixtures (`docs/fixtures/*.json`) que
   corren AMBOS lados hasta retirar el Python. Mismo resultado o no se mergea.
4. **Migración por sección y reversible**: cada repositorio de la app pasa a
   una interfaz con dos implementaciones (cerebro / Supabase) detrás de un
   flag. La UI no cambia. Si algo falla en device, se vuelve atrás sin
   rebuild de lógica.
5. **Recordatorios a prueba de Honor**: el repo ya documenta que las alarmas
   locales NO disparan en OEM que matan el segundo plano (por eso se pasó a
   FCM). Se mantiene FCM, ahora enviado desde Supabase (pg_cron → Edge
   Function), gratis. Las locales quedan solo como respaldo.
6. **IA opcional y explícita**: ninguna función crítica depende de un modelo.
   Si en algún punto se usa IA, es por botón y con costo visible.
7. **Gates de siempre**: `flutter analyze` + `flutter test`, pytest del cerebro
   mientras exista, migraciones `00NN_*.sql` aplicadas con el helper y
   verificadas, commit + push por paso, `ESTADO.md`/`CHECKLIST` al día.

## Fase 0 — Cimientos (seguridad e infraestructura gratis)

| Paso | Qué | Verificación |
|---|---|---|
| 0.1 | ✅ Reactivar el keep-alive de Supabase (GitHub desactivó el workflow) y comprobar que corre verde | HECHO 3-dic-2026: run `47105092561` verde |
| 0.2 | Supabase Auth con enlace mágico: crear el único usuario (Gian), cerrar el registro, deep link de vuelta a la app | ✅ HECHO 10-dic-2026: `auth.users` = 1 (dueño, confirmado), registro CERRADO, redirección `dev.matix.matix://login-callback`. El correo vive solo en `MATIX_OWNER_EMAIL` de `tools/.env.prod.local`, nunca en el repo |
| 0.3 | ✅ HECHO 10-dic-2026 (variante sin login): migración `0051_acceso_anon` — RLS activo en las 47 tablas (incluye las 3 que no lo tenían); 25 tablas del hub abiertas a `anon`/`authenticated` (política `app_anon_todo`), 22 internas o sensibles CERRADAS (RLS sin políticas + privilegios revocados; `app_versions` queda de solo lectura por `0050_apks_privado` + `0052`). La RLS "solo dueño" con `es_dueno()` sigue APARCADA hasta que haya login | probado con la anon key real: lee y escribe (insert/update/delete) en el hub; 401 en las cerradas y en `rpc/latir` |
| 0.4 | ✅ HECHO 10-dic-2026: Edge Function `supabase/functions/recordatorios/` DESPLEGADA (tareas, eventos, rituales briefing/cierre/repaso, nudges con silencio y disponibilidad, ventana de recuperación de 10 min / 2 h, dedup en las bitácoras, modo `{"prueba": true}` para el botón de Ajustes; textos sin emojis; 13 tests de la lógica pura con `node --test supabase/functions/recordatorios/logica_test.ts`). Secreto `FIREBASE_SERVICE_ACCOUNT_JSON` en Supabase. `0056_cron_recordatorios` aplicada: pg_cron + pg_net llaman a la función cada minuto, con la anon key en Vault (`recordatorios_auth`). Fuera de este paso (quedan para después): rendición de cuentas, asistencia a eventos, automatizaciones, planificador y proactividad del scheduler viejo | prueba `{"prueba": true}`: FCM aceptó 3/3 envíos a los `device_tokens`; el cron corre cada minuto con respuesta 200. Falta que Gian confirme que la notificación llegó al teléfono |
| 0.5 | ✅ HECHO 10-dic-2026 (sin login): `supabase_flutter` + `app/lib/core/supabase/supabase_base.dart` (init en `main()` con `SUPABASE_URL`/`SUPABASE_ANON_KEY` por `--dart-define`), flag `MatixConfig.usaSupabase('<sección>')` (por defecto todo a Supabase; `MATIX_CEREBRO_SECCIONES` vuelve secciones al cerebro), ejemplo vivo en `features/push/data/push_repository.dart` y guía `docs/Guia_Repos_Supabase.md`. Secrets `SUPABASE_URL` y `SUPABASE_ANON_KEY` creados en GitHub; el workflow de APP debe pasarlos como `--dart-define` | analyze + 602 tests verdes local; build del CI con los defines: pendiente de APP |

**Acceso anon (0.3, 10-dic-2026), qué queda cerrado y por qué** (`supabase/migrations/0051_acceso_anon.sql`):

- Abiertas (la app las lee y escribe): `tareas`, `subtareas`, `proyectos`, `proyecto_detalles`, `arbol_nodos`, `set_diario_items`, `tracks`, `eventos`, `automatizaciones`, `despertar_dia`, `cursos`, `evaluaciones`, `sesiones_clase`, `apuntes`, `cuadernos`, `movimientos`, `categorias`, `cierres_dia`, `profile`, `config_horario`, `config_rituales`, `config_nudges`, `config_planificacion`, `config_proactividad`, `device_tokens`.
- Cerradas, secretos: `secretos_runtime` (llaves de runtime) y `oauth_google` (tokens de Google). Con la anon key en el APK, abrirlas sería regalar credenciales.
- Cerradas, infraestructura: `latido` (solo el keep-alive), `app_versions` (solo LECTURA para la app desde `0052`, para buscar actualizaciones; escribir es del CI), `costos_api`, `config_costos`, `config_matix` (modelos de IA retirados).
- Cerradas, bitácoras del motor de recordatorios: `recordatorios_enviados`, `nudges_enviados`, `rituales_enviados`, `planificacion_enviados`, `proactividad_enviados`, `pings_rendicion_cuentas`. Las escribe la Edge Function con `service_role`; la app no las necesita.
- Cerradas, IA retirada: `conversaciones`, `mensajes_chat`, `chat_operaciones`, `memoria`, `memoria_conversacional`, `recuerdos`, `apunte_chunks`, `material_chunks`, `entrevistas_perfil`. Son datos personales sin uso en la app sin IA: menos superficie expuesta.
- Tabla nueva de una sección: RLS activo siempre y, si la app la usa, la misma política (receta en `docs/Guia_Repos_Supabase.md`). Si una sección necesita una tabla cerrada, se abre con su propia migración y se justifica aquí.

**Lección del 10-dic-2026**: el proyecto se volvió a pausar entre el 4 y el 8
de diciembre pese a un SELECT cada ~3 días. Arreglo: migración `0049_latido`
(tabla de una fila + RPC `latir()` solo para `service_role`) y el keep-alive
ahora ESCRIBE a diario. Desde el 10-dic-2026 el `pg_cron` de 0.4 llama a la
Edge Function cada minuto, así que la actividad es continua.

Límites del plan free a vigilar: 500 MB de BD (hoy 21 MB), 500k invocaciones
de Edge Functions al mes (el cron por minuto usa ~44k), pausa tras 7 días sin
uso (la evita el uso diario + el keep-alive).

## Fase 1 — Tareas sin cerebro (sección piloto)

| Paso | Qué | Verificación |
|---|---|---|
| 1.1 | ✅ HECHO 10-dic-2026 (migración `0053_tareas_rpc`): RPCs `completar_tarea`, `reabrir_tarea`, `eliminar_tarea`, `restaurar_tarea`, `borrar_tarea_permanente`, `vaciar_papelera_tareas`. La repetición y el sync árbol/set del día van en un TRIGGER (`AFTER UPDATE OF completada`), así un UPDATE plano también los aplica; otro trigger borra el recuerdo al destruir la tarea | `bash tools/test-sql.sh supabase/tests/tareas_rpc_test.sql` corre como `anon` y revierte todo: PASA |
| 1.2 | ✅ HECHO 10-dic-2026 (falta device): `TareasRepository` y `SelectoresRepository` son interfaz con `...Cerebro` y `...Supabase` (flag `tareas`, por defecto Supabase); UI intacta. Completar/reabrir/papelera van por las RPC; un UPDATE plano también dispara los efectos (trigger). `0057`: "no existe" responde 404 | tests Dart de mapeo + `python tools/smoke-tareas.py` (anon key real, limpia lo que crea): PASA; device pendiente |
| 1.3 | ✅ HECHO 10-dic-2026: `app/lib/core/comandos/fechas_es.dart` (compartido: FINANZAS lo reusa). 75 casos + 15 de señal en `docs/fixtures/fechas_es.json`, generadas desde el Python con `cerebro/scripts/generar_fixtures_comandos.py`. De paso se arregló el título cuando solo quedaba un conector ("a las", "el") | verde en pytest (`test_fixtures_compartidas.py`) y en `flutter test` (`test/core/comandos/`) |
| 1.4 | ✅ Ruta rápida en Dart (`app/lib/core/comandos/ruta_rapida.dart`, 72 casos en `docs/fixtures/ruta_rapida.json`) conectada al chat: sin cerebro (flag `matix`) el chat es `MatixChatLocal`, determinista: crea, consulta, completa, reabre, mueve de fecha, borra y restaura tareas por su título (`features/tareas/domain/ordenes_tareas.dart`). Nunca adivina: "a las 5" sin a. m./p. m. lo pregunta con opciones, y si el título encaja con varias tareas pide elegir | fixtures + tests del chat local ✅; device pendiente |
| 1.5 | ✅ Sin cerebro (flag `voz`) el mic del chat usa el dictado del teléfono en vivo (`DictadoNativoService.iniciarSesion/terminarSesion`), sin subir audio; Whisper queda solo con el cerebro | device pendiente |
| 1.6 | Cierre: flag en Supabase por defecto, ESTADO/CHECKLIST, nota de sesión | uso real 2-3 días |

**Hecho cuando**: con el cerebro apagado puedes crear, editar, completar,
repetir, borrar y restaurar tareas desde la app y por voz, y te llega el
recordatorio push a la hora exacta.

## App: distribución privada (sesión APP, 10-dic-2026)

| Paso | Qué | Estado |
|---|---|---|
| A.1 | Bucket `apks` privado + autoupdate por URL firmada sin cerebro (0050) | ✅ hecho; build 219 publicado en privado por el CI |
| A.2 | Borrar APKs viejos (3 GB > 1 GB free) | ⏳ OK de Gian |
| A.3 | Plataforma iOS + aislar lo solo-Android | ✅ hecho |
| A.4 | Build y firma iOS en GitHub Actions macOS → TestFlight | ✅ build 222 subido a TestFlight |
| A.5 | Gian instala en Android y iPhone y abren sin errores | ✅ build 242 por aire (Shorebird), confirmado por Gian 10-dic-2026 |

Detalle y pasos de Gian: `docs/DISTRIBUCION.md`.

## Fases siguientes (una sección a la vez, mismo patrón)

2. Calendario y eventos (recurrencia, asistencia; Google Calendar vía Edge
   Function). **Avance 10-dic-2026 (CALENDARIO):** eventos por Supabase con
   las RPCs de `0063_eventos_rpc` (alcances de serie, papelera, asistencia);
   la app pregunta el alcance al tocar una ocurrencia y respeta las fechas
   excluidas. Horario de clases ya iba por Supabase (UNIVERSIDAD) y ahora se
   edita. Uso diario pulido (evento en dos toques, vista Día) y avisos de
   series en cada ocurrencia (`0067`). Google Calendar: Edge Function
   `google-calendar` lista (botón "Sincronizar", sin empuje en cada edición);
   desplegada (11-dic); falta la URI en Google Cloud (Gian) y reconectar, ver `docs/Google_Calendar.md`. Falta la prueba en el
   teléfono.
3. Finanzas (movimientos, categorías, consultas).
   | Paso | Qué | Estado |
   |---|---|---|
   | 3.1 | `MovimientosRepository` interfaz + Supabase (tabla `movimientos`, acceso anon de 0051) | ✅ 10-dic-2026, CRUD probado con la anon key |
   | 3.A | Inspirado en Wallet: cuentas con saldo, categorías de 2 niveles, etiquetas, transferencias (0062) + pantallas Cuentas/Categorías | ✅ 10-dic-2026 |
   | 3.2 | Ruta rápida en Dart sin IA: "gasté 15 en almuerzo", "ayer 20 en taxi", "me pagaron 500 de sueldo"; barra en Finanzas/Inicio + frecuentes + extensión del chat (`FinanzasChat`) con consultas. Fechas PASADAS con parser propio (el de TAREAS solo mira al futuro) | ✅ 10-dic-2026 |
   | 3.3 | Bloque D: medidores (saldo, proyección de fin de mes con programados, vs mes pasado), buscador y filtros con total, categoría tocable en el dashboard | ✅ 10-dic-2026 |
   | 3.4 | Bloque C: pagos programados (`fin_programados`, RPC `fin_registrar_programado`/`fin_saltar_programado` con candado por fecha) con avisos locales + presupuestos por categoría (`fin_presupuestos`) con ritmo diario y avisos 80/100 % (0068) | ✅ 10-dic-2026 |
   | 3.6 | Recibos y Yape/Plin por cámara sin IA: lector local en Dart (reglas de Raztrea), clasificación y extracción locales de la cámara inteligente | ✅ 11-dic-2026 |
   | 3.5 | Bloque E: deudas con abonos (`fin_deudas`, `fin_deuda_abonos`, cierre por trigger), ajustan saldos por cuenta; frases en el chat (0069) | ✅ 10-dic-2026 |
   El recibo por cámara usa IA: queda fuera o como botón opcional.
4. Universidad, apuntes y proyectos (árbol, fases). EN CURSO (UNIVERSIDAD,
   10-dic-2026): reglas de proyectos en la base (0054), repaso semanal sin IA
   (0055) y los repos de cursos, evaluaciones, apuntes, proyectos y repaso ya
   van directo a Supabase. Plan del proyecto editable sin IA con plantillas
   (0066) y Universidad pulida para el día a día. Falta: probar en el teléfono.
5. Inicio y horario automático (portar `horario.py` / `planificador.py`).
6. Modo sin conexión: copia local + cola de cambios que se sube al volver la
   señal.
7. Agente PC por Supabase Realtime (reemplaza el WebSocket al cerebro).
8. Nutrición: sección NUEVA de Matix (decidida el 10-dic-2026). Diseño
   aprobado en `docs/Nutricion.md`; N1 hecha (registro, resumen, agua, peso,
   metas, tarjeta en Inicio) y N2 hecha (guardadas, lo mismo que ayer, voz y
   texto con Matix) y N3 hecha (guía del plato, nota del día, tips y plan
   semanal) y N4 hecha (recordatorios y ajuste semanal; la barra a
   elección se retiró en el rediseño y Nutrición se abre desde Vida).
   Falta probarla en device.
9. Retirar el cerebro: lo que quede de IA, solo como opción explícita.

## Qué se pierde o queda opcional

Chat libre con la IA, RAG/memoria semántica, visión por cámara, resúmenes
generados (briefing, cierre del día narrado) y extracciones con IA ("extraer
tareas de un texto", "desglosar", "estimar duraciones"). Cada una se evalúa en
su fase: o se reemplaza por reglas, o queda como botón opcional, o se retira.

## Decisiones de Gian

- **Sin login ni candado por ahora** (10-dic-2026). Gian es el único que usa
  Matix y nadie más lo instala; el login queda para "muy a futuro o nunca, a
  menos que sea necesario". Consecuencias:
  - 0.3 (RLS solo dueño) y 0.5 (pantalla de login) quedan **APARCADOS**. La app
    usará la anon key con políticas que permiten al rol `anon` trabajar sobre
    las tablas del hub.
  - Lo de 0.2 (usuario creado, registro cerrado, redirección) queda hecho y
    dormido: no estorba y permite activar el login después sin rehacer nada.
  - Riesgo aceptado: quien obtenga el APK puede sacar la anon key y leer o
    borrar los datos. Condición para que sea aceptable: **el APK no se publica
    en ningún sitio público** (el repo está PÚBLICO en GitHub al 10-dic-2026).
- **iPhone: cuenta de desarrollador de Apple** (10-dic-2026). Gian ya la
  tiene. Uso personal por TestFlight (sin publicar en la App Store). Build iOS
  en la nube (sin Mac). Lo propio de Android (wake word, widgets, servicio de
  accesibilidad) no llega al iPhone; el hub, la voz del teléfono y las
  notificaciones sí.
- **Login: enlace mágico** (3-dic-2026; APARCADO el 10-dic-2026, ver arriba). Se inicia sesión una sola vez por
  instalación; la sesión se guarda y se renueva sola. Implementación:
  - Usuario único creado por admin; registro público CERRADO
    (`shouldCreateUser: false` en la app + signups deshabilitados).
  - El enlace vuelve a la app por deep link (esquema propio de Android,
    añadido a la lista de redirecciones permitidas de Supabase Auth).
  - Respaldo: el mismo correo trae un código (OTP, hoy de 8 dígitos, válido
    1 hora) para escribirlo si el enlace no abre la app.
  - El SMTP integrado de Supabase permite 2 correos por hora; sobra para un
    solo usuario. Si molesta, SMTP propio gratis más adelante.
  - Deep link: `dev.matix.matix://login-callback` (esquema = applicationId).
    El intent-filter del AndroidManifest se añade en 0.5 junto al login.
  - Config de Auth leída el 3-dic-2026 (corregida el mismo día en 0.2): `site_url` =
    `http://localhost:3000`, lista de redirecciones vacía y **registro
    abierto** (`disable_signup = false`). Rotación de refresh token activa y
    sin caducidad por inactividad (bien para "una sola vez").

- **Aprender sin IA** (26-dic-2026): Matix aprende contando lo que se repite y
  pidiendo confirmación, nunca con modelos. Sin tablas nuevas: la evidencia sale
  de los datos que ya existen y las decisiones se guardan en el teléfono. Ver
  `docs/Aprender_Sin_IA.md`.

- **Organización del trabajo** (10-dic-2026): una sesión por área, colgadas de
  "MATIX · DIRECTOR": BASE (Supabase y recordatorios), APP (Android + iPhone
  juntos), TAREAS, CALENDARIO, FINANZAS, UNIVERSIDAD y NUTRICIÓN (sección
  nueva). Obsidian queda FUERA por ahora (Gian no lo ve claro).
- **Repo público** (10-dic-2026): Gian lo deja como está ("tengo mis métodos
  de seguridad"). Regla que se mantiene: ningún APK/IPA ni llave en releases,
  artefactos o archivos públicos.

## Decisiones pendientes de Gian (una a la vez)

- (Nutrición: diseño aprobado el 10-dic-2026, ver `docs/Nutricion.md`.)

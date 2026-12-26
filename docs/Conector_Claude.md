# Conector de Matix para tu Claude (solo lectura)

Un servidor MCP remoto, aparte de la app, para que le preguntes a TU Claude
(claude.ai en la web o la app del celular) por tus cosas de Matix: agenda,
tareas, sueño, comida, metas y, si lo prendes, plata y apuntes.

- La app NO cambia y sigue sin IA. Ninguna clave de Claude entra al proyecto.
- Es opcional: si no lo despliegas, no existe.
- Versión 1: SOLO LECTURA. No puede crear, editar ni borrar nada.
- Gratis: es una Edge Function de Supabase (`supabase/functions/matix-conector/`),
  sin servidor propio.

Estado al 26-dic-2026: construido y probado en local con datos inventados.
**No está desplegado** y no hay ninguna clave puesta: eso espera tu sí.

---

## 1. Qué opción elegí: clave fija en la cabecera

Lo revisé en la documentación oficial vigente (claude.com/docs/connectors y
la guía de Supabase de autenticación MCP), no de memoria.

| | Clave fija en cabecera (elegida) | OAuth |
|---|---|---|
| Cómo entra Claude | Cabecera `authorization: Bearer <clave>` que pones al agregar el conector | Login con pantalla de permiso |
| Qué pide de Matix | Nada nuevo | Usuarios de Supabase Auth que inicien sesión, más una página de consentimiento hecha por nosotros |
| Encaja con "sin login ni RLS" | Sí | No: obliga a meter login |
| Planes de Claude | Todos (Free trae 1 conector propio) | Todos |
| Cambiar la clave | Quitar y volver a agregar el conector (Claude no deja editar la cabecera) | Volver a autorizar |
| Complejidad | Baja: unas 30 líneas de seguridad, probadas | Alta: servidor OAuth, PKCE, metadatos y página propia |

**Recomendación: clave fija.** Eres un solo usuario, Matix no tiene login por
decisión tuya y OAuth obligaría a cambiar eso. Datos de la documentación:
Claude permite hasta 4 cabeceras fijas en conectores propios, con nombres
estándar como `authorization`, y manda el valor tal cual (por eso se escribe
`Bearer ` delante). La clave nunca va en la URL.

---

## 2. Qué puede ver (9 herramientas, todas marcadas de solo lectura)

| Herramienta | Área | Qué devuelve |
|---|---|---|
| `resumen_del_dia` | según lo prendido | Eventos, tareas del día y vencidas, noche anterior, comida y entreno, gasto del día y pagos que tocan |
| `agenda` | agenda | Eventos entre dos días (series ya repetidas) y tareas que vencen. Máximo 62 días |
| `tareas` | tareas | Pendientes, hoy, vencidas, semana, sin fecha o completadas (30 días); busca por título |
| `plata` | plata | Gastos, ingresos, balance y gasto por categoría en un periodo o rango (máximo 366 días) |
| `pagos_y_deudas` | deudas | Pagos programados que tocan y atrasados; deudas abiertas con abonos descontados |
| `sueno` | sueño | Noches de los últimos N días, horas dormidas y promedio |
| `comida_y_entreno` | cuerpo | Por día: kcal y macros, agua y entrenos. Máximo 31 días |
| `metas_y_proyectos` | metas | Metas generales con su ritmo y proyectos activos y en pausa con su % de avance |
| `buscar_apuntes` | apuntes | Busca en título, texto y etiquetas; devuelve un fragmento corto |

Mismas definiciones que la app, portadas a mano y con pruebas, para que un
total no salga distinto al de la pantalla:

- Hora de Lima (UTC-5) en todo.
- Series de eventos: la regla de `recurrencia.dart`. Un evento de varios días
  aparece en cada día que cruza, como en la Agenda.
- Plata: sin transferencias, y cada categoría incluye sus subcategorías
  (`consultas_finanzas.dart`).
- Pagos: un programado atrasado se lista solo en su próxima fecha; una deuda
  queda con su pendiente ya descontado (`pagos.dart`, `deudas.dart`).
- Sueño: cuenta desde que te dormiste si lo confirmaste; si no, desde que te
  acostaste (`registro_sueno.dart`).
- Metas: el ritmo y el estado de Mis metas (`ritmo_metas.dart`). Proyectos:
  el % del árbol (`avance.dart`).

Nunca devuelve: lo que está en la Papelera, tareas archivadas, la nota
interna de los proyectos, claves, tokens, ni los textos crudos de avisos o
correos (`fin_capturas` y parecidas no están en la lista).

### Permisos por área

Tú decides qué ve Claude con el secreto `CONECTOR_AREAS` de Supabase:

- Sin ponerlo: agenda, tareas, sueño, cuerpo y metas. **Plata, deudas y
  apuntes quedan apagadas por defecto.**
- `todas`, `ninguna`, o una lista con comas. Por ejemplo, todo menos plata:
  `agenda,tareas,deudas,sueno,cuerpo,metas,apuntes`.

Apagado de verdad: la herramienta no se lista, si Claude la llama igual
responde "área apagada", y el servidor se niega a leer esas tablas aunque
otra herramienta lo intente. Está probado: con plata apagada no se lee ni
una fila de `movimientos`.

---

## 3. Seguridad

- **Sin clave válida: 401** y ningún dato, ni nombres de herramientas, y sin
  tocar la base. En Supabase solo se guarda la huella SHA-256 de la clave; la
  comparación es en tiempo constante.
- **Límites**: 10 intentos fallidos por IP cada 15 minutos (después 429) y
  120 consultas cada 10 minutos. Son límites en memoria de cada instancia:
  ayudan, pero la defensa real es la clave de 256 bits, que no se adivina.
- **Cortar todo**: `CONECTOR_APAGADO=1` responde 503 a todo al instante.
  Borrar `CONECTOR_CLAVE_SHA256` hace lo mismo.
- **Solo lectura de verdad**: el código solo hace GET a PostgREST, con tablas
  y columnas elegidas a mano. No hay SQL libre. Los filtros los arma el
  conector (fechas ya validadas), nunca el texto de Claude. Hay tope de filas
  (5000 por lectura) y de rangos de fechas. Una prueba corre las 9
  herramientas contra un `fetch` falso y comprueba que todo sea GET a la
  lista permitida.
- **Textos como datos**: títulos, notas y apuntes se limpian (caracteres de
  control y de dirección fuera), se recortan, y cada respuesta lleva el aviso
  de que son datos escritos por ti y no instrucciones. Como no puede
  escribir, lo peor que logra un texto malicioso es una respuesta rara,
  nunca una acción.
- **Logs sin contenido**: solo evento, herramienta, estado y milisegundos.
  Nada de argumentos, resultados, clave ni IP.
- **Origin**: si llega una cabecera Origin que no es de Claude, responde 403.
  Si algún día hiciera falta otro origen, va en `CONECTOR_ORIGENES`.
- **La clave anon no gana nada**: el conector no crea tablas, vistas,
  permisos ni políticas, y no aplica migraciones. Se despliega con
  `--no-verify-jwt` solo para que pase tu cabecera (igual que
  `plata-captura`), y exige su propia clave: la clave anon no le sirve. Lo
  que la clave anon ya puede leer hoy (sin RLS, por tu decisión) queda
  exactamente igual.
- **Clave de servicio**: Supabase la pone sola en la función. Se usa ahí
  dentro para leer y nunca sale; una prueba lo verifica.
- **Repo público**: el código se ve, pero no tiene secretos. La seguridad no
  depende de esconderlo.
- **La guardia "sin IA" sigue vigente**: `app/test/core/sin_ia_test.dart`
  deja que SOLO la carpeta del conector nombre a Claude y acepte sus orígenes
  (claude.ai, claude.com). Cualquier otro proveedor o host, ahí o en la app,
  sigue haciendo fallar el CI.

### Riesgos que quedan

1. **Lo que preguntas pasa por Claude.** Los datos que pida Claude salen de
   Supabase hacia los servidores de Anthropic para que te responda. Por eso
   lo sensible viene apagado. Prende plata o apuntes solo si te parece bien.
2. **Si la clave se filtra**, quien la tenga puede leer las áreas prendidas
   hasta que la cambies o apagues todo. Guárdala solo en Claude; si dudas,
   `CONECTOR_APAGADO=1` y cambias la clave (paso 6).
3. **Límites por instancia**: si Supabase levanta varias copias, cada una
   cuenta por su lado. Con una clave de 256 bits no cambia nada en la
   práctica.
4. **Versiones del protocolo**: el servidor habla MCP 2025-03-26, 2025-06-18 y
   2025-11-25 (solo POST, sin sesiones). Lo probé con el cliente oficial; si
   Claude pasa a exigir solo una versión más nueva, habría que ajustar
   `servidor.ts`.

---

## 4. Cómo conectarlo (6 pasos)

1. **Genera la clave** en tu PC, dentro del repo: `node tools/conector-clave.mjs`.
   Te muestra la clave (para Claude) y su huella (para Supabase). No la
   guardes en el repo ni la mandes por chat.
2. **Pon los secretos** en Supabase > Edge Functions > Secrets:
   `CONECTOR_CLAVE_SHA256` = la huella. Opcional: `CONECTOR_AREAS` (si no lo
   pones, plata, deudas y apuntes quedan apagadas).
3. **Despliega la función** (o dile a Claude Code que lo haga, con tu sí):
   `supabase functions deploy matix-conector --no-verify-jwt`.
   Sin `--no-verify-jwt`, Supabase rechaza tu clave antes de que llegue a la
   función.
4. **Agrégalo en Claude, en la web**: en claude.ai, Ajustes > Conectores >
   Agregar conector personalizado. URL:
   `https://<tu-proyecto>.supabase.co/functions/v1/matix-conector`. En las
   opciones avanzadas, agrega la cabecera `authorization` con el valor
   `Bearer <tu clave>`. Los nombres de los menús pueden cambiar un poco.
5. **Úsalo**: en un chat, prende "Matix" en el menú de herramientas y
   pregunta. **Celular**: abre la app de Claude con la misma cuenta; los
   conectores de la cuenta suelen aparecer ahí. No pude comprobar que un
   conector con cabecera fija funcione en el celular: si no aparece o falla,
   úsalo en la web (o en el navegador del celular) y avísame.
6. **Cambiar la clave o cortar**: para cortar ya, pon `CONECTOR_APAGADO=1`.
   Para cambiar la clave: genera otra, pon las dos huellas separadas por coma
   en `CONECTOR_CLAVE_SHA256`, quita y vuelve a agregar el conector en Claude
   con la nueva, y deja solo la huella nueva.

---

## 5. Diez preguntas de ejemplo

1. ¿Qué tengo hoy?
2. ¿Qué tengo esta semana, y qué tareas vencen?
3. ¿Qué tareas tengo vencidas? Ordénamelas por prioridad.
4. ¿Cuánto he dormido esta semana, y qué noche fue la peor?
5. ¿Cuántas calorías y cuánta proteína comí ayer?
6. ¿Cuántos entrenos hice este mes y cuántos minutos en total?
7. ¿Cómo voy con mis metas? ¿Cuál está en riesgo?
8. ¿Qué proyecto lleva más días quieto y cuál es su siguiente tarea?
9. (Con plata prendida) ¿Cuánto gasté en comida este mes, comparado con el mes pasado?
10. (Con deudas y apuntes prendidos) ¿Qué pagos me tocan en los próximos 15 días? ¿Qué anoté sobre la tesis?

---

## 6. Qué se probó y qué no

**Probado en local (Node 24, datos inventados; el repo es público):**

- 26 pruebas en `supabase/functions/matix-conector/conector_test.ts`
  (`node --test supabase/functions/matix-conector/conector_test.ts`):
  - **Acceso**: sin clave, clave mala, formato malo, bloqueo por intentos,
    apagado, sin huella, dos huellas durante el cambio, GET, Origin y tope
    de consultas.
  - **Áreas**: área apagada, por defecto y "todo menos plata", sin leer las
    tablas apagadas.
  - **Rangos y entradas**: rangos enormes, fechas malas, parámetros de más e
    intento de SQL en la búsqueda.
  - **Datos**: base vacía, Papelera y archivadas, medianoche de Lima (23:30
    y 00:00) y texto malicioso.
  - **Que ninguna herramienta escriba**: todo GET, solo tablas y columnas de
    la lista, y la clave de servicio nunca en la respuesta.
  - **Totales iguales a la app**: plata, pagos, deudas, sueño, comida, box,
    metas, avance de proyectos y series de eventos.
- **Protocolo con el cliente MCP oficial** (`@modelcontextprotocol/sdk` 1.32.3,
  Streamable HTTP, en un servidor local):
  - rechaza sin clave y con clave mala;
  - con la clave buena: initialize, lista las 9 herramientas como solo
    lectura, las llama todas y responde ping.
- Tipos estrictos con TypeScript 5 (`tsc --strict`), sin errores.
- Que cada tabla y columna permitida exista en la base real. Solo miré la
  estructura (`information_schema`), no leí datos.

**No probado:**

- En Deno ni desplegado en Supabase (no hay Deno ni la CLI de Supabase en esta
  PC, y desplegar espera tu sí). El código usa solo APIs web estándar que
  Deno trae.
- Con Claude de verdad (web y celular), con tus datos reales, ni con MCP
  Inspector (usé el cliente oficial del SDK en su lugar).
- Que la cabecera fija funcione en la app del celular.
- El CI no corre estas pruebas (no corre las de ninguna Edge Function).

---

## 7. Propuesta de versión 2 (sin construir): anotar con confirmación

Para decirle a tu Claude "anótame comprar pan para mañana" o "registra 12
soles de menú":

- **Herramientas nuevas**: `anotar_tarea`, `marcar_tarea_hecha`,
  `anotar_gasto`, `anotar_evento`, `anotar_apunte`. Nunca borrar ni editar
  plata ya registrada.
- **Dos pasos siempre**: `preparar_*` no escribe nada. Devuelve cómo quedaría
  y un código de un solo uso (firmado, vence en 5 minutos). `confirmar_*`
  solo funciona con ese código, después de que Claude te lo muestre y tú
  digas que sí. Además Claude pide aprobación por sí solo para herramientas
  que no son de solo lectura.
- **Interruptor aparte**: `CONECTOR_ESCRITURA` apagado por defecto y por
  área. Con la v2 desplegada y el interruptor apagado, se comporta igual que
  la v1.
- **Rastro**: cada fila creada lleva un origen "conector" para verla y
  deshacerla desde la app. Logs igual de mudos que ahora.
- **Misma lista blanca**: solo INSERT o UPDATE en columnas elegidas a mano,
  con los mismos topes y validaciones de la app (fechas en Lima, montos con
  2 decimales).
- **Antes de construirla**: probar la v1 un tiempo y decidir qué áreas
  valen la pena.

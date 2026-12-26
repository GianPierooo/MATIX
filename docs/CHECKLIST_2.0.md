# Checklist Matix 2.0 — rumbo "determinista primero, IA como escalación"

Hoja de ruta de la etapa de afinamiento de costos de IA. La 1.0 está TERMINADA
(ver `docs/ESTADO.md`); esto NO reescribe nada, AFINA fugas de tokens sin perder
la comprensión natural.

> **RUMBO NUEVO (2-dic-2026): Matix sin servidor propio y sin IA.** El cerebro
> en Railway ya no existe y Supabase estuvo pausado (restaurado el 2-dic, datos
> intactos). Gian decidió migrar a: app → Supabase directo (RLS, solo el
> dueño), lógica determinista en Dart, recordatorios por pg_cron + Edge
> Function, IA solo opcional. Plan completo y fases: `docs/Plan_Sin_Servidor.md`.
> Estado: plan en revisión, Fase 0 sin empezar. Lo de abajo queda como
> historia de la etapa anterior.
>
> Fase 0 sin servidor (BASE):
> - ✅ 0.3 acceso anon: `0051_acceso_anon` (hub abierto a la app, internas cerradas).
> - ✅ 0.5 cliente Supabase en la app (`app/lib/core/supabase/`, guía `docs/Guia_Repos_Supabase.md`; el CI de Android e iPhone ya pasa los defines).
> - ✅ 0.4 Edge Function `recordatorios` desplegada; `0056_cron_recordatorios` la llama cada minuto (pg_cron + pg_net). FCM aceptó el push de prueba; falta que Gian confirme que llegó al teléfono.
> - ✅ Respaldo diario (`tools/respaldo.py`, workflow `respaldo.yml`, bucket privado `backups`, 30 días) + bitácora `auditoria_cambios` (0072) + push de prueba 1/min + `apuntes-img` privado (0073). Ver `docs/Respaldo.md`.
> - ⏳ Seguridad sin login (decide Gian): llaves `sb_publishable_` revocables, sesión anónima con RLS por `auth.uid()`, o quitar el DELETE directo a anon.
> - ⏳ Sin internet: no hay cola offline; casi todo conserva lo escrito si falla, salvo el chat (borra el texto antes de enviar) y la fecha meta de proyectos (el error de red no se muestra).
>
> Fase 2 sin servidor (CALENDARIO):
> - ✅ RPCs de eventos (`0063_eventos_rpc` + `supabase/tests/eventos_rpc_test.sql`): alcances de serie, papelera, asistencia, validación de la regla.
> - ✅ Repo Supabase de eventos (flag `calendario`), excepciones de la serie en Dart, diálogo "solo este / este y los siguientes / todos".
> - ✅ Respuesta de asistencia ("¿Fuiste?") por la RPC, sin cerebro.
> - ✅ Editar una clase del horario (día, horas, aula).
> - ✅ Uso diario: evento en dos toques con fecha escrita, vista Día clara, aviso 10 min por defecto.
> - ✅ Recordatorios de series: avisan cada ocurrencia (`0067` + test SQL).
> - ✅ Google Calendar: Edge Function `google-calendar` + app (tests verdes).
> - ✅ Google: secretos subidos y función `google-calendar` desplegada (11-dic, OK de Gian); tile visible por defecto.
> - ⏳ Google: Gian añade la URI de redirección en Google Cloud y reconecta (`docs/Google_Calendar.md`).
> - ✅ Agenda: huecos libres tocables, "+" y Ahora en la Semana; sync de Google automático al abrir; avisos previos en eventos de Google (13-dic).
> - ✅ Auditoría Calendario/Google (13-dic, `0075`): sync sin eco, por lotes y con candado; sin borrados que reaparecen ni duplicados al restaurar; días enteros de varios días; aviso de reconectar; errores legibles.
> - ✅ Eventos a Google al instante al crear, mover, editar o borrar (16-dic): cola sin red, sin duplicados, aviso de solo lectura o reconectar.
> - ✅ Eventos por comando en el chat sin IA (16-dic): agendar (título, persona, lugar, rango o duración, "en 2 horas", repetición, aviso), mover o correr la hora, cambiar duración y cancelar con confirmación; busca "lo de mañana", "el de Juan" o "muévelo"; tarjeta, Deshacer y chip si la hora era dudosa. Desde el 16-dic lee fechas con `interpretarFecha` (rangos, finde, de lunes a viernes, repeticiones guardadas como serie que llegan así a Google); la hoja rápida también. Desde el 16-dic también repite cada N días, semanas o meses ("cada 2 semanas", "cada 3 meses"): migración 0115 `recurrencia_intervalo`, la app y los recordatorios lo respetan, sube a Google con INTERVAL y si cambias la regla de la serie en Google vuelve al hub (función desplegada y probada con Google el 16-dic). 23-dic: "Más opciones" de la hoja rápida conserva la repetición y el aviso; el contador de un evento ya no sale en rojo un día antes (rojo solo si ya pasó o falta 1 h o menos); editar y borrar con los tres alcances tienen pruebas en la app y en SQL. Falta probarlo en el teléfono con el flag `asistenteLocal`.
> - ✅ Agenda más clara (26-dic): tipo con ícono y color, títulos sin emojis, ahora y lo que sigue con cuenta regresiva, hueco hasta tu hora de dormir con tarea sugerida, rutinas juntas en los próximos días. Falta verlo en el teléfono.
> - ⏳ Google (26-dic, en el repo sin desplegar): lo borrado en Matix no revive y freno de más de 25 borrados. Lee todas las filas por páginas (había 1029 ligadas y Supabase corta en 1000) y, confirmado con `confirmar_borrado`, borra en Google por tandas de 250 al ritmo que Google aguanta. Gian decide si los 717 de la papelera (rutinas y Flambo) se borran también en su Google antes de desplegar y reconectar.
> - ⏳ Gian decide: qué hacer con los eventos de Google al desconectar; si se publica la pantalla de consentimiento (vence cada 7 días en Prueba).
> - ⏳ Prueba en el teléfono con el cerebro apagado.
>
> Fase 4 sin servidor (UNIVERSIDAD):
> - ✅ Reglas de proyectos en la base (`0054_proyectos_reglas` + `supabase/tests/proyectos_reglas_test.sql`).
> - ✅ Repaso semanal determinista (`0055_repaso_semanal`, resumen por plantilla).
> - ✅ Repos Supabase: cursos, sesiones, evaluaciones, apuntes, proyectos (con % de avance en Dart), repaso.
> - ✅ Plan del proyecto editable sin IA: plantillas por tipo + fases y pasos a mano (`0066_arbol_editable`, test SQL como anon).
> - ✅ Botones que abrían el chat fuera (sesión de estudio: SIN IA; intake: crear proyecto abre su plan).
> - ✅ Universidad diaria: clases de hoy, próximas entregas/exámenes, poner notas, promedio y nota necesaria, editar/borrar cursos y evaluaciones, horario semanal.
> - ⏳ Prueba en el teléfono con el cerebro apagado.

## Filosofía (la escalera)

Para cada cosa, quedarse en el PRIMER escalón que la resuelva:

1. Comando directo tipado (`cerebro/app/comandos/`).
2. Clasificador por keywords (sin LLM).
3. Plantilla determinista.
4. Modelo barato (gpt-4o-mini / Haiku).
5. Modelo fuerte (Sonnet) — solo si de verdad hay que razonar o generar.

La base ya es buena: enrutador y clasificador por keywords sin LLM
(`enrutador.py`, `clasificador_rapido.py`), briefing/cierre por plantilla
(`briefing/armar.py`, `briefing/cierre.py`), dedup de embeddings por hash
(`recuerdos.py:141`), prompt caching en Anthropic (`llm.py`).

## Reglas de verificación

- AMBOS gates verdes antes de CADA commit (`flutter analyze --no-fatal-infos` +
  `flutter test` en `app/`; `uv run pytest -q` en `cerebro/`).
- Separar SIEMPRE lo "probado por unit tests + gates" de lo "pendiente de
  verificación en vivo": mientras el data plane de Supabase siga restringido
  (OTA caído), el cerebro no puede leer prod y NADA se declara "verificado en
  vivo".

## Estado (al día)

Matix aprende sin IA (26-dic-2026, `docs/Aprender_Sin_IA.md`):
- ✅ Motor común `core/aprender/` con niveles, porqué, olvido, pausa y topes.
- ✅ Categoría y cuenta por comercio en Anotar gasto; hora real en Nueva tarea.
- ✅ Pantalla "Lo que Matix sabe de ti" y simulación de 60 días.
- ✅ La frase de la semana sale en Hoy (ni notificación ni widget) y hay fila en Más.
- ⏳ Siguientes usos: lo aplazado 3 veces, avisos que siempre ignoras, comidas y
  entrenos por día.
- ⏳ Probar en el teléfono.

Sin servidor · App (Android + iPhone, sesión APP):
- ✅ APK privado: bucket `apks` privado (0050), autoupdate lee `app_versions` y
  firma URL temporal con la anon key, sin cerebro; dart-defines de Supabase en CI.
- ✅ Plataforma iOS creada (CocoaPods, `dev.matix.matix`, permisos, push) y lo
  solo-Android aislado con `esAndroid`; app iOS registrada en Firebase.
- ✅ Job `ios-testflight` (GitHub Actions macOS + codemagic-cli-tools).
- ✅ CI verde de punta a punta: build 219 en el bucket privado (run 48552304516).
- ⚠️ Build Android fijado a Flutter 3.44.1: falta migrar `app/android` a AGP 9.1+ /
  Gradle 9.3.1+ / Kotlin 2.4.10+ (mínimos de Flutter 3.50).
- ⏳ OK de Gian para borrar ~110 APKs viejos (3 GB > 1 GB free; prune pausado).
- ✅ 5 secrets de iOS cargados; CI firma y compila el IPA (build 222, run 48584895708).
- ✅ `flutter_onnxruntime` fuera del build iOS (su host de binarios murió en nov-2026).
- ✅ App creada en App Store Connect; build 222 subido a TestFlight sin errores (10-dic-2026).
- ✅ Crash al abrir en iOS (flutter_contacts + UIScene) arreglado con copia parchada; build 229.
- ✅ Shorebird: actualizaciones por aire. El CI publica patch si solo cambió Dart y release si cambió algo nativo.
- ✅ Base por aire: release 1.0.0+242 en Shorebird (Android + iOS/TestFlight), con `--no-tree-shake-icons`. Patch #1 publicado en las dos plataformas por el CI (run 244).
- ✅ Gian instaló el 242 en Android e iPhone y abre bien (10-dic-2026).
- ✅ Instalado y abriendo en Android y en iPhone (TestFlight).

Sin servidor · Tareas (Fase 1):
- ✅ 1.1 RPCs + triggers de tareas en Postgres (`0053`, `0057`), tests SQL como anon.
- ✅ 1.2 repos de tareas y selectores por Supabase (flag `tareas`), smoke real OK.
- ✅ 1.3 parser de fechas en Dart, paridad con Python por fixtures.
- ✅ 1.4 ruta rápida en Dart + chat local sin IA (crear, consultar, completar, mover, borrar, restaurar por título).
- ✅ 1.5 voz: dictado del teléfono como camino principal sin cerebro.
- ✅ Revisión de vencidas viejas: fila agrupada en Inicio, revisión una por una, archivar todas con deshacer, Archivadas (`0065`, archivar no borra).
- ✅ Uso diario: Inicio con lo de hoy primero, crear tarea en segundos (texto o dictado), deslizar a hoy/mañana con deshacer.
- ✅ Rollover de Inicio sin cerebro: todas a hoy, revisar una por una, aviso honesto por arrastre.
- ✅ Planificador local (Fase 5): mover lo atrasado al siguiente hueco libre (disponibilidad, eventos, clases, Lima) desde Limpiar atrasadas y el detalle, con deshacer.
- ✅ Más simple: deslizar hecha/posponer con deshacer, vistas Hoy / Próximo / Algún día, atrasadas con Todo a hoy o Con el planificador, tarea de proyecto en una línea.
- ✅ Hooks de avisos de Tareas (`avisosTareasProvider`) listos para Notificaciones.
- ✅ Auditoría 13-dic (Tareas, Proyectos, Apuntes, Búsqueda, Papelera): repetidas sin desfase ni copias (`0074`), sin internet sin excepciones crudas ni guardar encima tras carga fallida, Deshacer con pantalla cerrada, posponer no adelanta la entrega, archivar apaga alarmas, borrar definitivo solo de la papelera.
- ✅ Vaciar papelera con filtro, prioridad de proyecto editable (`0076`) y reactivar sin choque, listas perezosas, formulario de tarea en hora de Lima.
- ✅ Texto del aviso de atrasadas.
- ✅ `avisosHoyTareasProvider` (atrasadas con Mover a hoy).
- ✅ Entrada a Proyectos solo desde Mis metas; se crea desde Nueva meta.
- ✅ Búsqueda global sin IA (palabras sueltas, tildes, plural, errores, filtros escritos normal, eventos repetidos una vez, más áreas, chips, recientes, ¿Quisiste decir?): banco 106/106, 5 ms con 3000.
- ✅ Búsqueda: fechas por día, día de la semana, rangos y últimos N días; sinónimos peruanos; total de "¿cuánto gasté…?"; abre deudas, pagos, porqués y entrenos (comidas: su día). Banco 2 a ciegas 94/100, luego 100/100.
- ✅ Dividir en pasos sin servidor (plantillas de `pasosPara` o escritos a mano, quedan como subtareas); `features/desglose` borrado.
- ⏳ 1.6 prueba en device y uso real 2-3 días.

Sin servidor · Finanzas (Fase 3):
- ✅ 3.1 movimientos por Supabase (repo cerebro/Supabase, flag `finanzas`).
- ✅ 3.A cuentas con saldo, categorías con subcategorías, etiquetas y transferencias (0062).
- ✅ 21 movimientos viejos reacomodados al catálogo nuevo (10-dic-2026, con visto bueno de Gian).
- ✅ 3.2 captura rápida sin IA: barra en Finanzas e Inicio (texto o dictado, vista previa, Deshacer), frecuentes de un toque y chat de Matix («gasté 15 en almuerzo con yape», «pasé 100 del banco a yape», «cuánto gasté en comida este mes», «borra el último»).
- ✅ 3.3 medidores (saldo total, cierre del mes proyectado con los pagos programados que faltan, comparación con el mes pasado), lupa con filtros (texto, rango, tipo, categoría, cuenta, etiqueta) y total; tocar una categoría del dashboard abre su lista; «cómo cierro el mes» en el chat.
- ✅ 3.E deudas (0069): quién te debe y a quién le debes, abonos que la cierran solos, mueven el saldo de la cuenta sin contar como gasto; en el chat «le presté 50 a Juan», «Juan me devolvió 20», «le debo 30 a Ana», «quién me debe».
- ✅ Recibos y Yape/Plin con la cámara sin IA: lector local (TOTAL, base + IGV, RUC, fecha, comercio, cuenta), clasificación y extracción de tareas/eventos locales; revisión antes de guardar.
- ✅ Gasto en dos toques (monto + categoría sugerida) con check animado; resumen del mes arriba con tope general (0071) y barra que cambia de color; lógica de avisos de tope al 80 % y 100 % lista para Notificaciones.
- ✅ Aviso de tope como notificación (canal Finanzas, una vez por clave; `vigia_topes.dart`, 4c99a81).
- ✅ Auditoría de Finanzas: montos con un solo lector («1,200» = 1200), abonos de deudas sin pasarse, errores legibles con Reintentar, Deshacer que avisa si falla, fechas en hora de Lima, transferencia del recibo sin duplicar.
- ✅ Metas de compra (0080): apartar sin mover saldos, ritmo por semana/mes, compra que crea un solo gasto, celebración; Pagos por hacer con semana, atrasados y calendario (programados + deudas).
- ⏳ Avisos de metas y de deudas que vencen como notificación (lógica lista: `avisosMetasProvider`, `avisosDeudasProvider`; los conecta NOTIFICACIONES).
- ✅ Provider de metas en formato `ResumenMeta` para "Mis metas" en Vida (metas de compra y pagos del mes, `resumenMetasCompraProvider`).
- ✅ Bocetos de la fila 6: detalle de Meta de compra (tarjeta verde, aportes rápidos +50/+100/+200, por qué, cuenta, aviso, últimos aportes) y Pagos por hacer (esta semana / resto del mes, tira de dos semanas, fecha grande, "Ya pagué" que tacha).
- ✅ Plata (Revision_Apartados §2): asistente de primer uso en 3 pasos, pantalla principal en el orden pedido, tarjeta Plata en Vida y `avisosHoyFinanzasProvider` para Hoy.
- ✅ Captura automática tipo Monedita (0081-0082, docs/Captura_Automatica_Plata.md): parser único en SQL para correos de BCP, Interbank, Sip y agora y para avisos de Android, dedupe por id y entre vías (monto, ±3 min, comercio), cuenta por fuente, reglas por palabra más último uso del comercio, transferencias propias automáticas, modo revisar o instante, bandeja Por revisar / Sin categoría / No entendido, lector de avisos nativo con guía de permiso y batería, y Apps Script con LEEME.
- ⏳ Captura automática: Edge Function `plata-captura` desplegada y probada (16-dic). Falta pegar el Apps Script en el Gmail y probar el lector de avisos en el Honor (necesita release completa). Los formatos de los avisos de Android se afinan con lo que caiga en "No entendido".
- ✅ Plata bloque 1 (0083): tarjetas de crédito con cierre, pago y línea (cuánto pagar, hasta cuándo, mejor día para comprar, aviso en Hoy antes del vencimiento), "Hoy puedes gastar" en Plata y en Vida, y calendario de los próximos 30 días con saldo proyectado.
- ✅ Plata bloque 2 (0120): "Tu plata de hoy" en el Cierre del día (revisar lo que entró solo), "¿esto es tu luz?" que enlaza un gasto con su pago sin contarlo dos veces, cuadrar saldo con un toque en Cuentas y "¿apartas para tus metas?" cuando entra el sueldo.
- ✅ Plata bloque 3: "Ojo con estos cobros" (suscripción nueva, subida de precio, cobro duplicado) en Plata y en Hoy; gastos grandes del año con cuánto apartar al mes y su meta en un toque; resumen del domingo (semana contra tu normal, hormiga, fin de semana, categoría disparada).
- ✅ Plata bloque 4 (0121): dólares como moneda de verdad (cuentas y tarjetas en USD, cada movimiento guarda soles, dólares y su tipo de cambio; tipo de cambio gratis del día guardado en el teléfono y avisado sin internet; totales y "Hoy puedes gastar" en soles; editor, captura rápida, chat y cuadre en dólares) y widget de Plata que ya convierte y deja la línea del dólar (`plata_tc`).
- ✅ Correcciones de Plata tras la prueba completa (0122): día de pago en la base con quincena e irregular, pagos fijos sin monto avisados, metas sin cuenta restan del disponible, invitación a poner saldos, signo en Te queda, Pagos por hacer visible sin pagos, textos en Plata, y `pagarFijo` compartido para "Ya pagué" y "pagué la luz".
- ⏳ VOZ: usar `pagoFijoDeTexto` y `pagarFijo` (application/pagar_fijo.dart) para "pagué la luz".
- ⏳ Plata bloque 4, pendientes (el widget nativo ya pinta `plata_tc`, en ámbar si es viejo; WIDGETS 2244e05): captura automática de avisos en US$ (hoy caen en "No entendido"); pagos programados, metas y deudas en dólares.
- ⏳ Probar Finanzas en el teléfono con el cerebro apagado (incluye fotos reales de boletas y Yape).
- ✅ 3.C pagos programados (0068: registrar/saltar por RPC sin duplicar entre teléfonos, aviso local el día antes y el día, «Por pagar» en Finanzas e Inicio, «qué me toca pagar» en el chat) y presupuestos por categoría (mensual o semanal, ritmo por día, aviso al 80 % y 100 % al guardar).

Sin servidor · Nutrición (Fase 8, sección nueva, `docs/Nutricion.md`):
- ✅ Diseño aprobado por Gian (10-dic-2026).
- ✅ N1 tablas + catálogo peruano (`0058`), Hoy, Registrar, agua, peso, perfil y metas, tarjeta en Inicio.
- ✅ N2 lo mismo que ayer, comidas guardadas (`0059`), registro por voz o texto con Matix (`NutricionChat`).
- ✅ N3 guía del plato, nota del día, tips, plan de comidas semanal (`0061`).
- ✅ N4 recordatorios de comidas y agua, ajuste semanal de la meta (`0064`).
- ✅ N4 barra a elección hecha y luego retirada en el rediseño (7f9fca5): barra fija; Nutrición se abre desde Vida.
- ✅ Más dinámico y simple (13-dic-2026): atajos de un toque para la comida de la hora (lo de ayer, guardadas, recientes y favoritos), anillo de kcal animado, agua con un toque en toda la tarjeta, recordatorios como plan puro listo para el canal Nutrición.
- ✅ Canal Android "Nutrición" para los recordatorios (NOTIFICACIONES, 90aa10d): sin sonido, respeta el interruptor y las horas de silencio, tocar abre Nutrición.
- ⏳ Confirmar a mano los valores del INS del catálogo; prueba en device.

Primera racha (telemetría + determinismo + handlers):
- ✅ T2 telemetría por operación (`e357ae2`).
- ✅ T3 umbral de tools 240→600 (`ea2783b`).
- ✅ T4 acotar ruteo al fuerte (`ff1763e`).
- ✅ T5 parser de fechas-es determinista (`7a55b86`).
- ✅ T6 subtareas (G6) + restaurar papelera (G13) por IA (`29be5f3`).

Segunda racha (determinismo profundo + infra + funcional + design system):
- ✅ B1 consultas de tareas deterministas en la ruta rápida (`53d0149`).
- ✅ B2 resumen de documento PC al barato + cap + MAP en lotes (`62a4117`).
- ✅ B4 desempate de proactividad al barato (`ad13c14`).
- ✅ B3 prefijo de tools CORE-primero + 2º cache breakpoint (`3df83e8`).
- ✅ C1 keep-alive de Supabase (GitHub Action cada ~3 días) (`3930851`).
- ✅ D1 split de recurrencia empuja la fila nueva a Google (`387f609`).
- ⚠️ D2 marcar-hecho desde el widget: base Dart (deep-link `completar:`) hecha y
  testeada (`9642838`); **falta el botón nativo en los RemoteViews** (device-only).
- ✅ E1 CERRADO: `MatixButtonStyles` (primario/Alto/Medio/Compacto/Ancho +
  destructivo/exito) + los 19 primarios canónicos (accent+white) convertidos
  (tandas A-E, `bb22d8c`→`c1729de`). Queda 1 NO-canónico a propósito
  (`entrenar_voz_screen.dart:495`, accent SIN foreground → convertirlo cambiaría
  el color de texto). 0 primarios canónicos sin convertir, 0 imports muertos.
- ⚠️ E2 tokens `MatixSpacing` (18/22/26/28/36/40/42) creados + primeros usos
  (`ff5d7cf`). **~640 números mágicos restantes** = por tandas por-archivo.
- ⚠️ E3 colores de sombra → tokens `MatixColors.shadow*` (`15473a4`). Los ~8
  `BoxShadow` inline DIFERIDOS: no matchean tokens existentes (el glow del FAB es
  "casi" fab, no exacto) → serían tokens single-use sin reuso y con riesgo de look.

Endurecimiento de tests (Fase 2, esta racha): ampliada la red de las 4 fronteras
deterministas, TODAS confirmadas sólidas (sin bugs nuevos): parser de fechas
(disyunciones, cross-type, bordes mes/año, meridiano 1-12, `c03d9b1`); frontera
B1 (consultas puras vs 10 frases trampa, `57fee96`); ruteo al fuerte (sub/sobre-
escalación, `953ea28`); selección de tools (umbral 600, dos grupos, prefijo CORE,
`d04b59f`).

Salud del repo: 🟢 VERDE (verificado 2 veces). `main == origin/main`, nada colgado,
sin stashes, sin secretos trackeados, prune del CI bien formado, gates verdes de
cero (pytest 798 passed/200 skipped; flutter 597 passed; analyze 1 info no-fatal).
Rojos ESPERABLES en Actions: `build-and-publish` en commits que tocan `app/**`
falla en "Subir APK a Storage" por 402 (storage restringido); los gates verdes.

Auditoría adversarial (racha previa):
- 🐞→✅ P0: el parser de fechas ADIVINABA con dos fechas/horas ("el lunes o el
  martes" → lunes) y aceptaba meridiano inválido ("a las 99pm" → 15:00). Arreglado:
  delega ante múltiples/inválidas (`ecfbfaa`).
- 🐞→✅ Sub-escalación: una consulta del hub con razonamiento ("revisa mis tareas y
  dime cuál priorizar y por qué") se degradaba al barato. Umbral 70→40 (`de6110c`).
- ✅ Drift de conteo de tools 124→128 corregido (`4837f57`).
- ✅ Telemetría: resumen-doc y proactividad ahora etiquetan su operación (`499a9a0`).
- Verificado sólido: paridad tool-defs↔handlers (128=128, 0 huérfanos); frontera de
  B1 (intercepta 4, delega 6, sin falsos); T2 cubre CADA call-site de llm.py;
  G6/G13 wired en `_HANDLERS` + TOOL_DEFINITIONS; sin TODO/FIXME.

VERIFICACIÓN EN VIVO PENDIENTE: el data plane de Supabase sigue restringido (OTA
caído). Nada se declara verificado contra prod. Ahorros reales = leer la telemetría
de T2 (`GET /matix/uso` → `por_operacion`) cuando el servicio vuelva. D1 (Google)
se verifica contra Google real; D2 (widget) se valida en device.

Deferidos con criterio (bajo valor / alto churn): LRU de embedding de consulta
(repeticiones idénticas raras, embeddings ~$0.02/1M → ahorro despreciable); rollout
E1/E2 masivo (mecánico, ~650 sitios). Anotados, no bloqueantes.

## Tareas

### T2 — Telemetría de tokens por operación (fundamento) · DISEÑO
Instrumentación centralizada en `cerebro/app/matix/llm.py` que registre por
llamada: modelo, tokens in, tokens out y la OPERACIÓN (chat/embedding/visión/
extracción/…). Hoy `uso.py` acumula tokens y costo pero mezcla chat+visión y NO
distingue operación. Barato, sin filtrar contenido sensible. El número base real
se captura en vivo; ahora se deja la instrumentación lista.

### T3 — No volcar las 128 tools en mensajes medianos · #3
`seleccion_tools.py:133` `_UMBRAL_LARGO = 240` → subir a ~600. Un mensaje
conversacional de 2-3 frases hoy cruza a "todas las 128 tools" en cada vuelta del
loop (hasta `_MAX_VUELTAS=6`). CORE = 44 tools. Ajustar/añadir tests de selección.

### T4 — Acotar el ruteo al modelo fuerte · #2
Sonnet ~20x el mini en input. Dos fugas:
- `chat.py:403`: `if doc_texto or imgs: modelo = fuerte` — TODO adjunto va a
  Sonnet (un recibo/Yape simple no lo necesita).
- `enrutador.py:120-137` `_PESADO`: verbos "explica/revisa/mejora/corrige"
  capturan el fuerte en casos triviales.
Refinar sin degradar lo que sí necesita razonar. Tests de casos frontera.

### T5 — Parser de fechas-es determinista · #1 (la pieza grande) · DISEÑO
Hoy las fechas las resuelve el LLM a propósito: `clasificador_rapido.py:172`
`_MARCADORES_FECHA` y su uso en `:204`/`:265` VETAN la ruta rápida cuando hay
fecha. Diseñar un parser es-PE en America/Lima ("mañana", "pasado mañana", "el
viernes", "viernes 10am", "en 2 semanas", "el 15", "hoy en la noche", …) para que
esos recordatorios/tareas no gasten un turno de LLM.
REGLA INNEGOCIABLE: si el parser NO está seguro, cae de vuelta al LLM. Nunca
adivina. Set de tests EXHAUSTIVO (casos claros que resuelve + casos ambiguos que
delega).

### T6 — Handlers deterministas (si hay margen)
- G6: crear/marcar/borrar subtarea (hoy inexistente como comando/tool).
- G13: restaurar de papelera (los comandos existen pero no están en `_HANDLERS`
  ni expuestos como tool; "restaurar" en `tools.py` solo es una NOTA que manda a
  la app).
Priorizar el handler tipado en `cerebro/app/comandos/`; la IA solo elige la
intención.

## Estado de arranque (contexto)

- Storage de Supabase RESTRINGIDO por cuota (bucket `apks` acumulaba APKs). El
  prune del CI ya está commiteado (`86cab2f`); el dueño borra los viejos en el
  Dashboard. Mientras siga restringido, el OTA está caído y no hay verificación
  en vivo.
- Migraciones 0038-0048 aplicadas en prod. Backup lógico data-only en
  `C:\Users\gianp\Matix_backups\`.

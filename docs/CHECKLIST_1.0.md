# Checklist Matix 1.0

Foto honesta de qué cierra la versión 1.0, sacada cruzando el inventario de
`docs/ESTADO.md` con el código real del repo. Es el archivo de referencia para
preguntarle a Matix en chat "qué falta para 1.0" / "qué me sugieres atacar
ahora". Lo mantiene el flujo estándar (ver regla §0.9 de `CLAUDE.md`): cada
prompt que cierra o destapa un ítem mueve la línea entre secciones acá.

**Definición de "1.0":** Matix es el hub diario del usuario, usable a fondo en
device, con el chat de Matix como puerta principal (texto + voz), las capacidades
de scheduling y rollover trabajando el tiempo de verdad, y validación en device
estable. **NO** entra polish de UI/animaciones ni features de capas posteriores
(RAG sobre código, casa inteligente, sincronía bidireccional con servicios
externos más allá del calendario Google que ya está parcial). La meta es
"sólido y honesto para uso diario", no "perfecto".

Marcas: ✅ Hecho · ⚠️ Parcial (sirve pero le falta algo concreto) · ❌ Falta ·
↩️ Post-1.0 (consciente y explícito).

---

## ✅ Hecho (capacidades cerradas)

- [x] Cuerpo dinámico, sin IA (31-dic-2026): propuesta de entreno para hoy con trote y barras, salida en vivo completa, comidas sugeridas que aprenden y diseño nuevo de Entreno, Comida y Sueño.
- [ ] Probar en el teléfono: una salida completa con la pantalla apagada (que avise al cumplir el trote), y que el final de Cuerpo quede sobre la barra de Android.
- [x] Inglés en 60 días y hábitos con versión mínima, "después de" y hora propia, sin IA (28-dic-2026).
- [x] Hábitos, inglés, sueño, alarma y correcciones por voz en el chat, sin IA (28-dic-2026): a ciegas, de 58 a 114 de 150 bien y de 24 a 16 en silencio.
- [ ] Probar en el teléfono: marcar y corregir hábitos hablando, y que la alarma dicha abra el Reloj a la hora correcta.
- [ ] Probar en el teléfono: «quita la alarma» abre la lista de alarmas del Reloj (es código nativo: necesita versión nueva, no parche) y poner una alarma sigue funcionando.
- [ ] Probar en el teléfono: hábitos desde la hoja de Anotar con Deshacer, y «es al revés, ella me debe a mí» tras anotar una deuda.
- [x] La hoja de anotar entiende los hábitos, las deudas se voltean con «es al revés» y «quita la alarma» abre el Reloj (28-dic-2026): a ciegas, de 10 a 42 de 60 bien y de 3 a 2 en silencio.
- [x] Modo cama más vivo y dictado del iPhone sin cortes (28-dic-2026).
- [ ] Probar en el iPhone: que Modo cama y Anotar oigan bien, y las guías para dormir.
- [ ] Probar en el teléfono: voz y dictado en inglés, grabar y escuchar "Tu minuto", y el aviso del día siguiente.
- [x] Sin IA de verdad (26-dic-2026): se borró el código viejo de IA (cerebro, chat con modelo, Whisper, voz en la nube, wake word, manos libres, cámara en vivo, proactividad, nudges, modos); todo va directo a Supabase y la voz es la del teléfono. En Android también salieron el servicio de accesibilidad (leer pantalla y WhatsApp automático), las burbujas flotantes y los permisos de overlay, micrófono en segundo plano y galería; el canal nativo que queda se llama `dev.matix.matix/permisos`. `test/core/sin_ia_test.dart` impide que vuelva un proveedor de IA o un host no permitido. El chat local aprende atajos de Gian (0060, Ajustes > Lo que Matix aprendió).
- [x] Pagos, deudas con fecha y metas por voz o texto, sin IA (26-dic-2026): crean el pago de Plata, la deuda con vencimiento o la meta, con aviso y Deshacer; la hoja de anotar dice qué guardó y para cuándo y muestra la hora propuesta antes de guardar. Primera medición a ciegas: 72,2 %; falta probarlo en el teléfono.
- [x] Tarjeta antes de guardar pagos, deudas y metas dichos (26-dic-2026): monto, fecha y sentido a la vista, con Guardar, Corregir y Cancelar, en el chat y en la hoja de anotar; no se pierde al cerrar la app y se puede apagar en Atajos. «Más tarde» queda para hoy con hora y aviso. Falta probarlo en el teléfono.
- [x] Plata dicha, segunda vuelta (26-dic-2026): completa lo sobreentendido y muestra lo entendido antes de guardar si un monto o un día no cuadra. Tres bancos nuevos a ciegas: 81,7, 76,7 y 80,8 % (6, 3 y 4 errores graves), por debajo del 90 % buscado; ya corregidos quedan en 95,0, 94,2 y 95,8 %. Falta probarlo en el teléfono.
- [x] Confianza y relatos, sin IA (26-dic-2026): lo que no cuadra se ve antes, un relato sale en lista para marcar y lo no entendido queda en Apuntes por revisar. Última medición a ciegas, en silencio por cada 60: cortas de 2 a 1 y relatos de 17 a 3; tarjeta en 1 de 31 cortas claras, sin contar pagos, deudas ni metas.
- [ ] Probar en el teléfono: las 15 frases, la lista para marcar de un relato y las frases de noche.
- [x] Voz: «mil 200», «dos mil 300» y «1,200» valen completos en gasto, ingreso, pago, deuda y meta; si no se sabe el monto, tarjeta.
- [x] Voz: cuentas entre varios, con tarjeta que pregunta el reparto (26-dic-2026).
- [x] Voz: enseñar una palabra en pausa dice que se usará al reanudar (26-dic-2026).
- [ ] Voz: probar en el teléfono las cuentas entre varios y los relatos con dos cosas.
- [x] Voz: deudas entre varios en dólares, devoluciones a varios y más formas de decirlo (27-dic-2026): a ciegas de 30 a 60 %, en silencio de 14 a 6 de 50.
- [ ] Voz: relatos con dos cosas; a ciegas entiende 42 % (antes 34 %) y el resto se corrige en la tarjeta.
- [ ] Decidir: en «Ana me debe la mitad», ¿el gasto queda entero o solo tu parte?
- [x] Aprende las palabras que oye mal, sin IA (26-dic-2026): sugiere a la primera, cambia a la segunda, se enseña y se olvida hablando. Falta probarlo en el teléfono, sobre todo si pasarle sus nombres al reconocedor ayuda de verdad.
- [x] Dictado a fondo, sin IA (26-dic-2026): limpieza del ruido, nombres propios del teléfono, señal de duda antes de guardar y micrófono que explica por qué se detuvo. Tres bancos a ciegas: 74,2, 46,7 y 77,5 % (11, 35 y 9 errores en silencio). Falta probarlo en el teléfono: llamada entrante, sin internet, sin permiso y sonidos a la vez.
- [x] Hora única "1:23 pm" en toda la app, horas de Agenda en una línea, anillo de Sueño con duración y colores del tema sin los de fábrica (23-dic-2026).
- [x] Detalles de Hoy tras la prueba web (23-dic-2026): fecha y hora enteras a 320 y 375 px, hora de los eventos abajo, horas en 12 h en toda la app (salvo columnas fijas y widgets), Agua sin cortar y Entreno "Elige tu plan" sin plan.
- [x] Correcciones de la prueba completa (23-dic-2026): Deshacer que funciona tras cambiar de pantalla, avisos que se van solos y se leen en modo claro, espacio final sobre la barra, app en español de Perú (semana desde el lunes), Hoy sin repetidos y con hora viva, sueño en Tu semana, y formatos únicos (`core/formatos.dart`).
- [x] Pregúntale a Matix, interfaz lista detrás del flag `asistenteLocal` (apagado): tarjetas, chips de corrección, Deshacer, voz y estados. Se enciende cuando el banco de frases de SIN-IA pase el 95 %.
- [x] Voz sin IA, motor nuevo (23-dic-2026): varias cosas dictadas en una frase se guardan cada una con su tipo, día, hora y monto; tarjetas en vivo que se corrigen, Deshacer por cada una, dictado es-PE que no corta en las pausas y aprende de las correcciones. Medido a ciegas: 87,5 % (antes 16,7 %) en un banco nuevo de 120 frases, 78,1 % en el primero reservado de 270. Detalle en `docs/Asistente_Sin_IA.md`, sección 14.
- [x] Voz sin IA, segunda ronda (23-dic-2026): préstamos y deudas en todas sus formas van a Deudas (antes caían como gasto), «Luis me pagó» mira su deuda, viajes de varios días, títulos limpios y «no hay clase» ofrece cancelarla.
- [x] Voz sin IA, tercera ronda (23-dic-2026): «compra huevos y pan» es tarea (antes comida), «se me olvidó anotar que ayer…» conserva el día, «cada fin de mes» es una sola tarea mensual, y un salto de línea separa siempre. Las tareas de fin de mes ya no se corren al pasar por febrero (migración 0123).
- [x] Matix conversa, sin IA (25-dic-2026): pregunta lo que falta, parte lo grande en pasos, ofrece ratos libres, aprende de las respuestas (0124) y «¿Cómo te fue?» en Hoy. A ciegas 78,3 %.
- [x] Mismo aviso previo al responder la hora, pregunta mañana o noche (y aprende), y no parte lo que es una sola cosa (26-dic-2026). A ciegas 91,0 %.
- [x] «Mañana en la tarde» como respuesta deja hora y aviso programado, y un lugar raro no se guarda a ciegas (26-dic-2026).
- [x] «Llamar al banco mañana en la tarde», «en la noche», «saliendo del trabajo» o «después de almuerzo» quedan con hora y aviso sin preguntar, y mover una tarea mueve su aviso (26-dic-2026).
- [x] Lo dicho solo con el día («hoy llamar al banco» después de las 7 am) avisa ese mismo día: 17:00, 20:00 si llegó tarde, o el cierre del día; víspera de cumpleaños, exámenes y citas a las 19:00, y el resumen de la mañana con nombres (26-dic-2026).
- [ ] Desplegar la Edge Function `recordatorios` nueva (briefing con nombres, cierre que nombra lo de hoy sin hora; el push de recordatorios sigue como respaldo). Lo decide Gian.
- [ ] Probar en el teléfono: Matix conversa (hora dudosa, que el aviso suene, hoja de anotar con voz, retomar una charla, tarjeta de Hoy).
- [ ] Probar en el teléfono: dictado largo con pausas, micrófono de Pregúntale y Anotar por voz al mantener el ícono.
- [x] Asistente sin IA, fases 1-6: registro, tubería, fechas ampliadas, preguntas sobre sus datos, utilidades y aprender de correcciones (0110 alias, 0111 lo no entendido). Banco `asistente_es.json` de 470 frases al 100 % (91,5 % en frases nuevas): ya pasa el 95 %; `asistenteLocal` ENCENDIDO por defecto desde el 16-dic-2026 (se apaga con `--dart-define MATIX_ASISTENTE=false`).

### Hub diario y CRUD
- ✅ Esquema de datos completo (`supabase/migrations/0001 → 0048`).
- ✅ Navegación principal (`home_shell` · 5 pestañas + secciones fuera de barra).
- ✅ CRUD completo en device: tareas, eventos, apuntes, proyectos, finanzas,
  cursos/clases, evaluaciones, cuadernos, categorías.
- ✅ Papelera + restaurar + borrado permanente para tareas/eventos/apuntes.
- ✅ Notificaciones locales + push (FCM) con scheduler cada minuto.
- ✅ Notificaciones 100 % locales (NOTIFICACIONES, 13-dic-2026): recordatorios
  de tareas y eventos programados en el teléfono (antes solo llegaban por push),
  receivers del plugin en el AndroidManifest (sin ellos no disparaban ni
  sobrevivían al reinicio), iPhone inicializado, botones Hecho / Posponer
  (10 min, 1 h, mañana), tocar abre el item aunque la app esté cerrada, 5
  canales (Recordatorios, Resumen del día, Atrasadas, Finanzas, Nutrición),
  resumen de la mañana con lo del día, atrasadas en un solo aviso diario, horas
  de silencio y pantalla Más > Notificaciones con permisos y prueba. Lógica en
  `core/notificaciones/plan_avisos.dart` con tests. Segunda ronda: botones del
  diseño (Listo, hecho / En 1 hora / Posponer…), atrasadas con Ver y ordenar /
  Mover a hoy, avisos de tope de Finanzas, aviso antes de un evento, banner de
  permisos con guía Honor y sin duplicar rituales del push. Tercera ronda:
  canales Pagos (con "Ya pagué" sin abrir la app) y Metas, tope diario por
  canal, avisos agrupados, no avisar lo ya hecho, resumen con pagos de la
  semana y meta más atrasada, domingo con avance de metas, Pesarme, y vista
  previa de cada aviso en Más > Notificaciones. Después: canales Ejercicio y
  Sueño, silencio mientras duermes, bandeja de avisos en la campana de Hoy
  (con Pendiente hoy) y resumen de la mañana con "Lo importante hoy".
- ✅ Avisos, segunda pasada (26-dic-2026): cierre antes de dormir, tareas de
  noche al despertar, "Ya pagué" confirma antes de anotar, montos y deudas
  ocultos en la pantalla bloqueada (con opción), textos con la acción primero,
  prioridad en el tope de 64 del iPhone y silencio según la meta de sueño.
- ✅ Avisos menos y mejor (26-dic-2026): máximo 6 automáticos que suenan al
  día, nunca dos timbres a la vez salvo lo Urgente, noche en 2, oficina,
  pesarte al despertar, agua medida, pasadas espaciadas con salida, aprender
  sin IA qué avisos no atiendes. Falta verlo en el teléfono (5 pasos en la
  nota de NOTIFICACIONES).
- ✅ Avisos aprenden con el motor y la memoria de `core/aprender`
  (26-dic-2026): lo respondido se ve, se corrige, se olvida y se pausa en "Lo
  que Matix sabe de ti"; lo de la ronda 3 pasó sin volver a preguntar. Falta
  verlo en el teléfono.
- ✅ La rutina de la noche sigue la meta del plan gradual y se programa 4
  noches adelante (SUEÑO, 26-dic-2026).
- ✅ Sueño y Modo cama con el aprendizaje común (26-dic-2026): se ven, se
  olvidan y se pausan en Lo que Matix sabe de ti; la pausa no toca el plan
  gradual ni la rutina. Falta verlo en el teléfono.
- ✅ Widgets de pantalla de inicio Android (16-dic-2026): Anotar, Hoy,
  Próximo, Plata, Sueño, Agua y comida, Metas y Pregúntale a Matix, con
  botones que actúan sin abrir la app (cola local + subida en segundo plano).
  Ver `docs/Widgets.md`.
- ✅ Widgets dinámicos (23-dic-2026): Siguiente con cuenta regresiva y
  Hecho/Posponer/Siguiente, Calendario + urgentes, Sueño con "¿a qué hora te
  dormiste?", Deshacer de 6 s, repintado por hora y a medianoche, y poner
  widgets desde Ajustes. Ver `docs/Widgets.md` §6.
- ✅ Rediseño de widgets (31-dic-2026): los diez con un solo sistema visual en
  Android y iPhone, Entreno nuevo, vista previa en el selector y menos trabajo
  al ponerlos. Ver `docs/Widgets.md` §7.
- ✅ Rendición de cuentas con botones de acción (app cerrada): tareas
  "¿Hiciste X?" (Sí / No, mañana / No, más tarde) + asistencia a eventos fuera
  de casa "¿Fuiste a X?" (Sí fui / No fui / Reprogramar). Alimentan el motor de
  evolución (tasas de cierre + asistencia).
- ✅ Intensidad graduable de los avisos (dial Ajustes: suave/medio/intenso/
  máximo, default intenso) → mecanismos Android (heads-up / persistente /
  full-screen) con canales por importancia; re-alerta escalada por intensidad;
  silencio nocturno gatea todo (ni el máximo dispara full-screen de noche).
  MagicOS: guía honesta (batería + full-screen intent + autoarranque). Lo
  nativo de timing/entrega es de dispositivo (no corre en CI).

### Chat con Matix (Capa 2)
- (Chat con modelo, Whisper y manos libres retirados el 26-dic-2026; hoy el chat es local y sin IA.)
- ✅ Chat de texto con tool-calling (128 tools del hub).
- ✅ Voz de entrada (Whisper `whisper-1`, filtro de alucinaciones).
- ✅ Modo manos libres con TTS (OpenAI `tts-1` voz `onyx`).
- ✅ Selección de modelo OpenAI/Anthropic (auto-router por mensaje).
- ✅ Memoria personal + memoria conversacional con recall semántico.
- ✅ TTS desacoplado y async con reintentos (no tumba cámara ni chat).
- ✅ Red anti-markdown en el chokepoint del display (asteriscos muertos).

### Wake word
- (Retirado el 26-dic-2026 al quitar la IA; queda como historia.)
- ✅ Pipeline ONNX local (`oye_matix.onnx`) en primer plano y en foreground
  service nativo (segundo plano).
- ✅ Entrenamiento de voz del usuario (pantalla + endpoints).
- ✅ Multi-window: `resizeableActivity=true` + `configChanges` completo —
  funciona como ventana flotante sobre un juego sin recrear.
- ✅ Overlay flotante al disparo (gated default-OFF; opt-in en Ajustes con
  permiso `SYSTEM_ALERT_WINDOW`; degrada honesto a fullscreen).

### Cámara en vivo
- (Retirado el 26-dic-2026 al quitar la IA; queda como historia.)
- ✅ Sesión continua con muestreo inteligente (cambio de escena + topes de
  frames/min, duración, auto-stop).
- ✅ Narración por frame (gpt-4o-mini detail=low) + TTS no bloqueante.
- ✅ Reintentos transitorios en `narrar-frame` y en TTS (502/timeout no la matan).
- ✅ Ritmo en vivo sin trabas: captura/visión desacopladas (último frame gana,
  sin cola), una sola petición de visión en vuelo, TTS interrumpible por época
  (nada de audio viejo acumulado), timeout agresivo por proveedor (~3.5 s) +
  failover rápido respetando el proveedor pinneado, e indicador "mirando…".

### Planificación / scheduling
- ✅ Vista «Hoy» (timeline del plan) en Inicio.
- ✅ Plan del día determinístico (`/horario`) con ventanas libres, colocación
  del set en el pico (trabajo profundo) y skills/tareas en ventanas ligeras.
- ✅ Transición tras compromisos fuera de casa (clase / evento con ubicación):
  buffer configurable (`config_horario.transicion_min` default 1h + override por
  evento, migración 0043) donde NO se coloca trabajo de casa.
- ✅ Ningún proyecto activo sin acción siguiente: si no quedó en el set ni con
  tarea de hoy, se deriva el siguiente paso del árbol o se sintetiza "Definir el
  siguiente paso de X" (mata el bug "0%, sin acción").
- ✅ Apartado «Huecos libres» en Tu día: ventanas libres legibles con UNA
  sugerencia dosificada que de verdad cabe por hueco (motor determinista del
  cerebro, instantáneo y sin tokens).
- ✅ Práctica de skill SIEMPRE tentativa (nunca fija): `anclas_fijas` excluye
  las anclas que son skill → liberan el pico para trabajo de proyecto.
- ✅ Backlog vivo: tareas sin fecha se ofrecen como tier ligero al final;
  el robot las surfacea ("tienes N sin fecha, ¿las acomodo en un hueco?").
- ✅ Set del día con propuesta a hora configurada + escalación dosificada.
- ✅ Rollover de tareas no cumplidas + guardrail honesto anti-acumulación
  ("ya no es de mover de día, toca re-escopar / bajar la carga").
- ✅ Modelo Tarea↔bloque enlazado: completar desde cualquier surface
  sincroniza tareas + plan + rollover + set del día (`invalidarHub`).

### Robot-compañero (mascota)
- ✅ Avatar visible (halo + cuerpo claro · contraste real sobre el fondo).
- ✅ Tarjeta única con robot integrado (no dos cajas separadas; sombra
  completa; padding del ListView reserva espacio → no tapa contenido).
- ✅ Modo persona alineado a las ANCLAS del usuario (despertar/dormir),
  NO al horario de silencio de pings.
- ✅ Pool de mensajes ambiental con rotación, opciones tocables, captura
  rápida desde la burbuja, dosificado y minimizable.
- ✅ Arreglos visuales del iPhone (25-dic-2026): barra de abajo con el alto real, hoja de anotar sin teclado al abrir y con Guardar a la vista, Tu día en números opaco, Agenda sin hora pegada ni Dormir repetido. Falta verlo en el iPhone.
- ✅ Más dinámico, primera ronda (23-dic-2026): Ahora que avanza solo en Agenda, Esqueleto en las cargas que quedaban, vacíos de Agenda, Tareas, Ejercicio y Nutrición con acción, y lo que comiste hoy en la pestaña Comida. Recorrido en `docs/Dinamismo.md`. Hoy según mañana, tarde y noche hecho. Falta verlo en el teléfono.
- ✅ Matix oficial (16-dic-2026): el mismo personaje de Logimatix, 7 poses
  (suma sorpresa y visor vacío) y 5 animaciones con transparencia
  (`MatixAnimado`: entrada, saluda, explica, piensa, celebra) en la
  bienvenida, Pregúntale a Matix, la fiesta y los vacíos. Respeta reducir
  movimiento. Plan en `docs/Mascota_Matix.md`. Falta verlo en el teléfono.

### Proyectos / skills / evolución (mucho por chat)
- ✅ Perfil profundo de proyecto + entrevista (0029).
- ✅ Árbol de descomposición con elaboración progresiva (0030).
- ✅ Intake analítico con tipos + gate de meta medible + realismo (0032).
- ✅ Flag `es_skill` con tope blando aparte del de 3 proyectos (0034).
- ✅ Evolución/seguimiento: check-in semanal, hitos %, estancamiento +
  re-scope, adaptación al ritmo (0033).
- ✅ RAG/biblioteca de material por (skill, bloque) con embeddings + tool
  `buscar_material` (0015).

### Rituales y vistas
- ✅ Briefing matutino + Cierre del día + Repaso semanal.
- ✅ Búsqueda global, Memoria («Sobre mí»), Auto-update in-app.

### Apariencia
- ✅ Modo blanco por defecto + selector Claro / Oscuro / Sistema en Ajustes > Apariencia (10-dic-2026). Falta verlo en el teléfono.
- ✅ Rediseño (11-dic-2026): barra Hoy · Agenda · Matix · Vida · Más, Hoy rehecho, captura universal en el botón Matix, Agenda en línea de tiempo, Más ordenado con Avanzado plegado, Universidad apagada por defecto. Bocetos fila 2 y 3: Más agrupado, resumen de la mañana, cierre de noche, Proyectos con meta, chat con Lo guardé así, Apuntes con filtro, Tareas agrupadas y Limpiar atrasadas, alta Tarea o Evento, Buscar en todo y Tu semana. Botón de cámara (OCR local) de vuelta en Tareas, Apuntes y Calendario. Fila 4: Papelera (se borra sola a los 30 días), Atajos, Perfil Sobre mí, Tu mes y Leer recibo o Yape en Finanzas, revisión de recibo y Registrar comida. Falta probarlo en el teléfono con datos reales.

- ✅ Belleza y movimiento (13-dic-2026): splash y bienvenida del primer arranque (saltable, repetible desde Más), tarjeta que crece al detalle, listas escalonadas, check que rebota y se tacha, números que cuentan, barras y anillos que se llenan, botón Matix con pulso, mascota que duerme de noche y celebra al cerrar el día, deslizar para actualizar con la mascota, hápticos ligeros, tarjetas con degradado del área; respeta reducir movimiento. Anotar unificado y "Habilidades". Falta verlo en el teléfono.
- ✅ Revisión a fondo, REDISEÑO (13-dic-2026): Hoy con Lo importante hoy (hasta 3 avisos de todas las áreas, acción en un toque que se pone verde con Hecho; deslizar = por hoy no), Ahora, Luego hoy con eventos y tareas por hora, Tu día en números (Agua toca +1) y la meta que necesita un empujón; Vida en 4 tarjetas (Plata, Cuerpo con 3 anillos, Metas, Apuntes) más Tu semana; Cuerpo con pestañas Entreno · Comida · Sueño; el botón Matix solo anota (Entreno incluido) y el chat con IA queda apagado como Pronto (`chatIaActivo`); bienvenida al boceto de la fila 6, con lo que quieres lograr. Falta verlo en el teléfono.

### Teléfono (Capa 6)
- ✅ Fase 1: intents (abrir, llamar, SMS/correo prellenado, leer galería).
- ✅ Tier C.0: leer pantalla (accesibilidad, solo lectura).
- ✅ Tier C.1: enviar WhatsApp tras confirmación.

### Calidad e ingeniería
- ✅ Gate del CI verde: `flutter analyze --no-fatal-infos` + `flutter test`
  (app) y tests PUROS del cerebro (`uv run pytest`). Si el gate falla, el APK
  NO se construye ni publica.
- ✅ Auto-update in-app (APK release publicado en Supabase Storage).
- ✅ Toolchain local completo (Flutter 3.44.1 + uv + Android SDK 36.1 con
  licencias aceptadas + `flutter build apk --debug` end-to-end verde).

### Auto-conciencia del propio estado
- ✅ Tool `obtener_cambios_recientes` (`tools.py`) — el chat responde "qué se
  actualizó" leyendo commits reales del repo, no inventando.
- ✅ `docs/ESTADO.md` y `docs/CHECKLIST_1.0.md` inyectados como contexto fresco
  del chat cada turno (`system_prompt.py`).
- ✅ Regla de auto-update en `CLAUDE.md` §0.9 (vive en §0, la enforza el flujo).
- ✅ Sonidos de Matix (26-dic-2026, docs/Sonidos.md): efectos propios por
  sintesis, estilo Mixto por defecto con Calido y Cristal a eleccion, reglas
  (silencio con la voz, nunca dos encima, la meta sola, tope al repetir) y
  Ajustes > Sonidos con Escuchar y ambientes.

---

## ❌ Falta para 1.0

Las cosas que cierran el chat-como-puerta-principal y el "Matix sabe su propio
estado" — para que el dueño NO dependa de un advisor externo para saber qué
hay y qué falta.

### Validación en device estable
- ⚠️ PDF (26-dic-2026): probar en el teléfono adjuntar un PDF desde el chat
  y compartirlo desde otra app (Android y iPhone, con la app abierta y
  cerrada); un estado de cuenta real con texto, uno escaneado, uno con
  clave (en Android 16), uno de más de 30 páginas con Cancelar a la mitad, y
  que la tabla marque como "Ya registrado" lo que ya está en Plata. Fotos:
  una tabla, una girada, una borrosa y dos boletas juntas.
- ⚠️ Entreno (13-dic-2026): probar en el teléfono un plan listo,
  un entreno en vivo completo con el descanso avisando con la pantalla
  apagada, subir de nivel, un box con campanas con el teléfono bloqueado y
  que sume a "Volver al box", y el aviso "Hoy toca" a la hora del plan.
  Tras las correcciones del 23-dic: activar el plan un martes y ver que el
  lunes no sale como "faltó" ni la meta como "Atrasada"; los chips de
  esfuerzo legibles en modo claro; un entreno a medias con su resumen.
  Tras el 25-dic: elegir un plan listo de un toque y verlo en Hoy y en los
  avisos; que con "Entreno box" apagado no salga box en ningún lado y que
  al prenderlo vuelva todo.
  Pendiente de otras sesiones: colocar `EntrenoTab` en Cuerpo, la cajita de
  Hoy, la opción Entreno de la hoja Matix y el canal Ejercicio.
- ⚠️ Metas (13-dic-2026): probar en el teléfono crear un hábito, un número y
  un hito; "Hoy sí" y "+1" desde Mis metas; la celebración al cumplir la
  semana; pasar un paso a Tareas; que los proyectos y las habilidades
  (Practicar Inglés, Guitarra…) y "Volver al box" salgan en Mis metas.
  Ya enchufadas Finanzas, Nutrición, Ejercicio y Sueño; avisos de Metas en
  "Lo importante hoy". REDISEÑO coloca las tarjetas en Hoy y Vida.
- ⚠️ Mis porqués (21-dic-2026): en Mis metas tocar la tarjeta morada de
  motivación y anotar un porqué de cada tipo (uno sobre la plata y otro ligado
  a una meta); ver que Hoy muestre uno con Matix y cambie al día siguiente;
  abrir una meta de plata y ver sus porqués; prender "Mándamela en el resumen
  de la mañana" y revisar el aviso de las 7; en el chat "anota una
  motivación: …", "por qué quiero el dinero: …" y "dame mi motivación".
- ⚠️ Sueño (13-dic-2026): probar la alarma en el Honor (con la pantalla
  bloqueada y en silencio, "Ya estoy despierto", "5 min más" dos veces,
  reiniciar el teléfono) y en el iPhone con iOS 26 (permiso de alarmas,
  detener, "5 min más"); "Me voy a dormir" desde el aviso de -15 y desde
  Sueño; el gráfico y la racha tras unas noches; en el Honor, activar Health
  Connect en Sueño y ver que trae las noches sin toques. Post-1.0: HealthKit
  en el iPhone (apagado; hay que activarlo en el App ID y la firma).
  Marcar en un toque (16-dic): en el Honor, agregar Dormir al panel rápido
  desde la tarjeta Marca en un toque y tocarlo con el teléfono bloqueado y
  sin internet (no deben llegar los avisos de rutina de esa noche), probar
  los atajos del ícono (Dormir, Desperté); en el iPhone, Siri "Me voy a
  dormir en Matix" y la automatización del modo Dormir de
  docs/Sueno_Atajos_iPhone.md. Hora real en que te dormiste: en el Honor,
  prender la opción en Sueño, dar Acceso al uso, acostarse y seguir con el
  teléfono un rato; en la mañana Sueño debe preguntar la hora y, al
  confirmarla, bajar las horas de anoche. Al encender la extensión del
  iPhone: Sueño en la pantalla de bloqueo, botones del Centro de control y la
  actividad en vivo al marcar Me voy a dormir (docs/Sueno_Atajos_iPhone.md).
  Noches sin hora de dormir: tocar Ya estoy despierto sin Me voy a dormir y
  elegir la hora en la hoja; completar las 7 noches viejas en su tarjeta y ver
  que Anoche y Tu semana ya cuentan las horas.
  Recuperar sueño: con REDISEÑO ya insertada TarjetaRecuperarSueno en Hoy,
  tras una noche corta ver la siesta propuesta entre la oficina y el deep work
  de Flambo, agendarla (avisos de acostarse y despertar), probar Otra hora y
  Hoy no (docs/Sueno_Recuperar.md). Elegir corta o larga con la tarde libre;
  en Sueño ver TU PLAN PARA DORMIR MÁS TEMPRANO con la meta de esta noche.
- [ ] Probar en el Honor que la alarma calle Spotify y el ambiente de Matix,
  que suene en una llamada y con audífonos, y el despertar suave (muestra,
  subida de 60 s y paso al tono normal). Rama sueno/modo-cama.
- [ ] Probar en teléfono la alarma reforzada: la suma y "Apagar sin la suma"
  en Android; "¿Sigues de pie?" a los 5 min en Android y en iPhone con iOS 26;
  posponer 0 a 3 veces.
- [ ] Probar el Modo cama en el teléfono (docs/Modo_Cama.md, "Lo que solo se
  puede comprobar en un teléfono").
- ⚠️ Notificaciones locales (13-dic-2026): probar en el Honor y en el iPhone
  (recordatorio a la hora, Hecho y Posponer con la app cerrada, reinicio del
  teléfono, tocar abre la tarea; "Ya pagué" con la app cerrada, avisos
  agrupados, vista previa). Antes de publicar: decidir si se apagan
  recordatorios, rituales y nudges del push de la Edge Function `recordatorios`
  (si no, los recordatorios de tareas y eventos llegan dos veces; los rituales
  ya no: el teléfono salta su copia mientras `config_rituales` los tenga
  activos). Segunda ronda: probar "Posponer…" (abre la hoja), "Mover a hoy"
  en el aviso de atrasadas, el aviso de tope de Finanzas y la guía de Honor.
  Segunda pasada: en la pantalla bloqueada "Paga Luz hoy" sin monto; "Ya
  pagué" con la app cerrada abre Matix y pregunta (en iPhone también); el
  cierre a las 9:30 pm con sueño a las 10.
- ⚠️ Widgets de inicio (16-dic-2026): tras un release completo, ver en el
  Honor la vista previa del selector y si se quitó el lag al ponerlos, poner
  los diez y probar claro/oscuro, tamaños, Hecho, Ya pagué,
  Hoy sí, +1 vaso, Me voy a dormir y Ya estoy despierto sin red y con la app
  cerrada (deben subirse al volver la red o al abrir), y que los atajos de
  Anotar abran la hoja preseleccionada. Desde el 23-dic también: Calendario
  en 4x4 y en 4x2, la cuenta regresiva de Siguiente, Deshacer, la pregunta
  de la hora de dormir, el botón Poner de Ajustes en MagicOS y que a
  medianoche cambie solo de día.
- ⚠️ Vista «Hoy» (timeline): falta validación en device (lo apuntó el
  inventario · listada como "falta validación en device" en ESTADO §INVENTARIO).

### Operación
- ⚠️ Migración `0038_rollover_tareas.sql` (`tareas.veces_reprogramada`):
  está commiteada pero NO confirmada aplicada en prod desde esta máquina (no
  hay token Supabase local). El código degrada sin ella (best-effort), pero
  el guardrail por repeticiones del rollover no cuenta hasta aplicarla.
- ❌ Rotación de credenciales que quedaron expuestas (ESTADO §Pendientes:
  access token Supabase + DB password). Bloqueante para "1.0 seguro".

### Limpieza honesta
- ⚠️ Tabla `tracks` legacy (código retirado en 2026-06-04 pero la migración
  con 1 fila de Calistenia quedó sin uso). Decidir si se DROPea con migración
  destructiva o se ignora; documentarlo.
- ⚠️ Tablas que nadie usa tras quitar la IA (26-dic-2026). Revisadas contra
  la app, las Edge Functions, las funciones y triggers de la base, el cron y
  los scripts de `tools/`; solo las usaba `cerebro/`: apunte_chunks,
  automatizaciones, chat_operaciones, config_costos, config_horario,
  config_matix, config_planificacion, config_proactividad, conversaciones,
  costos_api, cuadernos, despertar_dia, entrevistas_perfil, material_chunks,
  memoria_conversacional, mensajes_chat, pings_rendicion_cuentas,
  planificacion_enviados, proactividad_enviados, profile, proyecto_detalles,
  secretos_runtime, tracks. Varias tienen el trigger `auditar_cambio` o el de
  `actualizado_en`, que solo corren si alguien escribe. Siguen vivas y NO van
  en la lista: auditoria_cambios (triggers y cron `auditoria-retencion`),
  asistente_no_entendido (RPC `anotar_no_entendido` de la app), latido (RPC
  `latir` del keepalive) y recuerdos (el trigger `trg_tareas_olvidar` de tareas
  borra ahí). Borrarlas pierde datos: lo decide Gian.
- Sonidos por probar en el telefono de Gian: que el cruce de las capas de los
  ambientes no se note, que sigan con la pantalla apagada toda la noche (en
  Android con el servicio y su notificacion), que la alarma los calle, que los
  efectos respeten el modo silencio y no corten Spotify, y si la noche y la
  concentracion suenan premium (rondas 2 y 3 en la rama, entran a main cuando
  el DIRECTOR avise). Por decidir: sonido propio de avisos (3 candidatos) y
  despertar con subida (de Sueño).

---

## ↩️ Post-1.0 (consciente y explícito · NO entra a 1.0)

### Polish de UI / animaciones / cambios visuales
- ↩️ Iconografía custom (hoy se usan iconos del sistema).
- ↩️ Modo claro (la app vive bien en dark; no es 1.0).

### Features fuera del foco actual
- ↩️ Cámara en vivo "frame-perfect" en tiempo real (el muestreo actual con
  ~3s es deliberado y suficiente para 1.0).
- ↩️ Teléfono Tier B (automatización libre de tocar/escribir en apps
  arbitrarias). Tier C.1 alcanza para 1.0.
- ↩️ Google Calendar bidireccional COMPLETO (hoy es PARCIAL/temprano; alcanza
  para 1.0 como tile en Ajustes).
- ↩️ RAG sobre el código del repo (no es lo que pidió la versión 1.0; los dos
  archivos `ESTADO.md` + `CHECKLIST_1.0.md` van como contexto directo).
- ↩️ UI dedicada para árbol/perfil/intake de proyectos (hoy se operan por chat;
  funciona para 1.0).
- ↩️ UI para navegar la biblioteca de material (hoy se trae por chat).
- ↩️ Pantalla propia para skills (hoy se ven como proyectos).
- ↩️ Pantalla propia para automatizaciones (hoy se operan por chat).
- ↩️ Widgets del iPhone: el código está (`app/ios/MatixWidgets/`, bandera
  `kWidgetsIos` apagada); encenderlos pide App Group y App ID de la extensión
  en el portal de Apple (pasos en `docs/Widgets.md` §3). También: widgets de
  pantalla de bloqueo, Controles de iOS 18 y subir home_widget a 0.11.

### Capas posteriores
- ↩️ Capa 5 — casa inteligente (Home Assistant).
- ↩️ Capa 6 — PC y archivos: **6.0a + 6.0b + 6.1 HECHO** (agente local
  `agente_pc/`, canal WebSocket/TLS con secreto compartido, registry tipado, rails
  allowlist/denylist + traversal/symlink/TOCTOU + audit + kill switch). Lectura:
  listar, buscar, leer, resumir. Organización con gate (la app confirma): mover,
  renombrar, crear carpeta, organizar por tipo/fecha/proyecto. **Borrado** y
  **escritura** de contenido quedan post-1.0, con confirmación reforzada (ver
  `docs/Capa6_Agente_PC.md`).
- ↩️ Capa 7 — visión por cámara (la foto→apunte ya cuenta como Capa 7 parcial;
  el resto es post-1.0).
- ↩️ Capa 8 — proactividad en su versión final (ya hay base sólida con el
  motor de proactividad + rollover; "final" implica más triggers y aprendizaje
  de patrones del usuario · post-1.0).

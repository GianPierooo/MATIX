# Modo cama (prueba en el celular)

Echado en la cama: la hora, lo primero de mañana y Matix para conversar, con la
pantalla oscura. Es la prueba en el teléfono antes de pensar en un proyector.
Entrada: Sueño > tarjeta "Modo cama" > Abrir. Código en
`app/lib/features/modo_cama/`.

## Qué hace

- **Pantalla**: negro puro, tonos ámbar, hora grande, día, "Mañana 9 am ·
  ..." (el primer evento con hora de mañana) y Matix tenue. Sirve en vertical
  y en horizontal. En ajustes: Espejo y Girar 180° para proyectar.
- **Cuidar la pantalla**: se mantiene encendida (wakelock_plus) solo mientras
  el modo está abierto, sin barras del sistema. Sin tocar nada por 45 s se
  atenúa; tras "me voy a dormir" queda casi negra. El contenido se mueve unos
  píxeles cada minuto (una vuelta en 8 min) para no quemar la pantalla. El
  primer toque con la pantalla atenuada solo la despierta.
- **Plata oculta**: en pantalla los montos se ven como "S/ •••" salvo que
  actives "Mostrar la plata". La voz sí los dice.
- **Conversación por turnos**: un toque empieza; escucha hasta 20 s (se corta
  con 4 s de silencio, la pausa del dictado de siempre); Matix responde en voz
  y en letras grandes; luego reabre el micrófono 7 s por si sigues. Se corta
  con silencio, "gracias", "eso es todo" o un toque. Nunca escucha mientras
  habla: hablar y escuchar van uno tras otro, con un respiro de 0,4 s. Como
  mucho 8 vueltas seguidas sin tocar.
- **Entender**: lo que dices va al asistente de siempre (el mismo chat, con su
  tarjeta de confirmar antes de guardar plata y metas; "sí", "no" y "mejor..."
  se contestan por voz igual que escritos). Si no entendió, pregunta y no
  guarda. Lo hablado queda también en el chat de Matix.
- **Noche**: "¿qué tengo mañana?" lo responde el asistente. "Me voy a dormir"
  (o "buenas noches") registra la noche con el flujo de Sueño y oscurece. "Hagamos el
  cierre del día": pide hasta 3 cosas que sí hiciste y la descarga mental, lo
  lee y pregunta "¿lo guardo?"; solo con un sí claro lo guarda en Cierre del
  día (si no entiende dos veces, no guarda).
- **Aprender sin IA, con el motor común** (`core/aprender`,
  docs/Aprender_Sin_IA.md): cada frase es un tema de Sueño cuyo valor es la
  hora en que la pides. Con 2 veces la ofrece, con 3 la deja puesta; arriba
  salen hasta 3 cosas que sueles pedir cerca de esta hora (± 1 h). No aprende
  respuestas ("sí", "mañana"), cerrar ni frases de una palabra. Los pedidos se
  guardan solo en el teléfono (SharedPreferences, `modo_cama_aprendido_v1`),
  como mucho 300 y 180 días, nunca en Supabase ni en logs. Se ve, se corrige
  la hora, se olvida y se pausa en "Lo que Matix sabe de ti" (área Sueño); el
  interruptor de los ajustes del modo es la misma pausa. Migración local: si
  lo tenías apagado, Sueño queda en pausa una vez, sin preguntar; lo pedido
  se queda.
- **Ambientes**: en ajustes del modo, "Sonido para dormir" ofrece los de
  `core/sonido/ambientes.dart` (lluvia, mar, fondo suave) y "Apagar el
  sonido". Suenan con el volumen de Ajustes > Sonidos. Mientras el micrófono
  está abierto el ambiente se calla (se le avisa al motor con `cambiarVoz`) y
  vuelve al cerrarse.
- **Matix protagonista**: grande (en horizontal cerca de la mitad del alto),
  respira lento y cambia por fase: escuchando (aro ámbar, late rápido),
  pensando (halo violeta, lento), hablando (halo cálido) y dormido (respira
  muy despacio, tenue pero visible). Sus imágenes se precargan para que
  aparezca desde el primer cuadro. Con "reducir movimiento" queda quieto.
- **Letra para el techo**: en horizontal todo escala con el alto (respuesta
  cerca del 10 % del alto), pensado para leerse a 2-2,5 m. El título de lo de
  mañana va en una línea y se achica si es largo. Las sugerencias solo se ven
  en reposo, para empezar.

- **Ronda 3, para una noche real** (echado, a oscuras, medio dormido):
  - Nada salta: hora, Matix y texto tienen alto fijo en las 4 fases (vertical
    y horizontal); las sugerencias van debajo de Matix en su propio espacio,
    reservado aunque estén ocultas. Los cambios de texto se funden (sin
    animación con "reducir movimiento").
  - Nunca mudo: distingue "no te oí", sin reconocedor ni internet, micrófono
    negado y micrófono ocupado. Cada aviso se dice en voz una vez por noche;
    después queda solo en pantalla.
  - A ciegas: toda la pantalla es el botón; vibra firme al abrir el micrófono
    y suave al cerrarlo (sin sonidos). Un toque mientras habla lo corta. Los
    ajustes se abren manteniendo el dedo en la esquina (un toque casual
    conversa). Para salir con atrás hay que hacerlo dos veces en 3 s.
  - Charla de noche: voz más baja y algo más lenta (se restaura al salir);
    respuestas largas en partes con "Hay N partes más. ¿Sigo?"; entiende
    "repite", "más bajo", "más alto", "más despacio", "para", "sigue".
  - Recordar a oscuras: "acuérdame de..." se guarda y confirma corto
    ("Anotado: ... Si no era, di borra."); "borra" lo deshace. Plata y metas
    siguen con su tarjeta y su "sí".
  - Su sueño: usa la hora de dormir de esta noche (meta del plan gradual si la
    hay) y la alarma real de mañana (se ve bajo la hora). Pasada la hora
    ofrece una vez "dime buenas noches", no vuelve a abrir el micrófono y solo
    sugiere "me voy a dormir". Buenas noches registra, dice la alarma (o que
    no hay, una vez), baja el ambiente y oscurece.
  - Toda la noche: Matix deja de animarse atenuado o dormido. Llamada, alarma
    o salir de la app cortan micrófono y voz; al volver queda en reposo, sin
    escuchar solo: la alarma siempre gana.
  - Sin cargador: no hay forma de saberlo sin una dependencia nueva, así que
    la pantalla se suelta sola (vuelve a apagarse como siempre) a los 20 min
    de "buenas noches" o a los 60 min sin tocar. Un toque la prende.
  - Alarmas: "despiértame a las 6", "me levanto a las cinco y media" o
    "cambia la alarma pa las 7" se ponen y se confirman repitiendo día y
    parte del día ("mañana domingo a las 6 y 30 de la mañana"); poner una
    hora equivocada es el peor error, así se nota al oírla. Sin hora, el
    asistente la pregunta.
  - "borra" quita solo lo último que dictó en esa charla (aunque haya otra
    pregunta en medio); "no" o "eso no" valen solo justo después. Pedir
    borrar otra cosa ("borra la tarea del gym") nunca va al asistente.
  - Muletillas de noche ("pe", "causa", "porfa", "nomás", "oye ya", "para
    para") y el porqué ("baja la voz que mi vieja duerme") no cambian la
    orden.
  - Banco sellado: 40 frases escritas por un agente que no vio el código,
    medidas una vez (ver docs/ESTADO.md y el informe de la ronda 3).
  - Medidas (pruebas): frases de noche bien entendidas 28/44 antes, 44/44
    después (las reglas se ajustaron con ese mismo corpus). Cuadros por
    minuto: antes 3750 abierta, atenuada y dormida; ahora 2870 abierta, 0
    atenuada y 0 dormida (57 solo el minuto del fundido).

- **Ronda 4, más vivo y que oiga bien**:
  - Oír en el iPhone: escucha de corrido (10 s para empezar, 2,5 s callado
    para terminar, hasta 50 s hablando) sin reabrir el micrófono, con el
    reconocedor normal de Apple; si falla prueba el del teléfono una vez.
    "Te escucho" sale solo con el micrófono ya abierto (antes dice "Un
    segundo") y lo que va entendiendo se ve en grande. Si el dictado del
    iPhone está apagado, dice dónde prenderlo. En todos los teléfonos el
    límite de 7 s al seguir la charla es para empezar, no para terminar.
  - "respira conmigo": 12 respiraciones (4 s y 6 s), Matix crece y se achica
    y vibra al tomar aire; voz solo en las 3 primeras. "relájame": el cuerpo
    por partes. "cuéntame algo": 5 relatos propios que rotan. Terminan a
    oscuras y sin preguntar; un toque las corta. No anotan la noche.
  - "no puedo dormir" ofrece las tres. "ayúdame a dormir" hace todo de
    corrido: lo de mañana, anotar lo que falte, buenas noches y respirar.
  - "pon lluvia", "pon el mar toda la noche", "apaga el sonido en media hora".
  - Cielo: estrellas, luna que cruza de 7 pm a 7 am y lluvia, olas o
    luciérnagas según lo que suena. Quieto y sin repintar al atenuarse; se
    apaga en ajustes ("Cielo de noche").
  - Cambia con la hora: cuánto falta para dormir, tu hora, madrugada (menos
    luz) y buenos días. Pasada la medianoche "lo primero" es lo de hoy.

## Capturas

`flutter test test/features/modo_cama/modo_cama_screen_test.dart` con
`CAPTURAS_CAMA=<carpeta>` guarda las capturas y dos láminas con las 4 fases y
las sugerencias (vertical y horizontal). Usa Roboto y los íconos reales de
`material_fonts` de Flutter (o la carpeta de `FUENTES_MATERIAL`); si no los
encuentra, falla.

## Sin dependencias ni permisos nuevos

Usa lo que ya estaba: `speech_to_text` (por `DictadoNativoService`),
`flutter_tts` (por `VozDispositivoFlutterTts`), `wakelock_plus` y
`permission_handler` (solo para leer el estado del micrófono). Sin IA.

## Lo que solo se puede comprobar en un teléfono

- Que el dictado del teléfono no corte antes de tiempo en la cama (voz baja,
  ventilador) y que 7 s alcancen para seguir.
- Que Matix no se escuche a sí mismo con el altavoz (el respiro de 0,4 s).
- Sin internet y sin el español descargado: que salga el aviso (y no "no te
  oí").
- Que la voz de noche (volumen 0,7, ritmo 0,85) se oiga bien y que al salir
  la voz de Matix vuelva a la de siempre.
- Las vibraciones al abrir y cerrar el micrófono.
- Una llamada o la alarma con el modo abierto: que gane y que al volver no
  escuche solo.
- Que la pantalla se apague sola a los 20 min de dormir.
- Permiso del micrófono negado: el aviso y que tras darlo funcione al tocar.
- Que la pantalla no se apague mientras el modo está abierto y sí al salir.
- El brillo atenuado y "casi negro" en una pieza oscura; el movimiento cada
  minuto.
- Espejo y girar 180° contra el techo, cuando haya proyector.
- iPhone: el límite de Apple de cerca de 1 minuto por dictado no afecta (los
  turnos son cortos), pero falta verlo.

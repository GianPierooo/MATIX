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
- **Aprender sin IA**: cuenta qué pides y a qué hora. Cada vez pesa menos con
  el tiempo (la mitad a los 10 días); arriba salen hasta 3 cosas que sueles
  pedir cerca de esta hora (± 1 h), si pasan un puntaje mínimo (una sola vez
  no basta). No aprende respuestas ("sí", "mañana"), cerrar ni frases de una
  palabra. Se guarda solo en el teléfono (SharedPreferences), como mucho 300
  pedidos y 90 días, nunca en Supabase ni en logs. "Lo que aprendí de ti"
  (ajustes del modo) muestra cada frase con sus veces y hora típica, la borra,
  borra todo o apaga el aprendizaje.
- **Ambientes**: el motor de sonido de APP todavía no tiene ambientes en bucle
  en la app (están en `tools/sonido`). Queda el punto de enganche
  `ambientesCamaProvider` en `application/ambientes_cama.dart`: cuando se
  llene, el modo los ofrece en sus ajustes.

## Sin dependencias ni permisos nuevos

Usa lo que ya estaba: `speech_to_text` (por `DictadoNativoService`),
`flutter_tts` (por `VozDispositivoFlutterTts`), `wakelock_plus` y
`permission_handler` (solo para leer el estado del micrófono). Sin IA.

## Lo que solo se puede comprobar en un teléfono

- Que el dictado del teléfono no corte antes de tiempo en la cama (voz baja,
  ventilador) y que 7 s alcancen para seguir.
- Que Matix no se escuche a sí mismo con el altavoz (el respiro de 0,4 s).
- Sin internet: si el teléfono no tiene el español descargado, el dictado no
  oye nada y el modo se queda callado como con silencio.
- Permiso del micrófono negado: el aviso y que tras darlo funcione al tocar.
- Que la pantalla no se apague mientras el modo está abierto y sí al salir.
- El brillo atenuado y "casi negro" en una pieza oscura; el movimiento cada
  minuto.
- Espejo y girar 180° contra el techo, cuando haya proyector.
- iPhone: el límite de Apple de cerca de 1 minuto por dictado no afecta (los
  turnos son cortos), pero falta verlo.

# Cómo aprende Matix (sin IA)

El motor común vive en `app/lib/core/aprender/`. No hay modelos: cuenta lo que
se repite, pesa más lo reciente y pide confirmación.

## Quién aprende qué

| Qué | Dónde se calcula | Dónde se guarda | Cómo se olvida |
|---|---|---|---|
| Categoría y cuenta de cada comercio | `finanzas/domain/aprendido_plata.dart` (motor) | No se copia: se cuenta de `movimientos` | Lo que Matix sabe de ti |
| Hora real en que terminas cada tipo de tarea | `tareas/domain/aprendido_tareas.dart` (motor) | No se copia: se cuenta de `tareas` | Lo que Matix sabe de ti |
| Qué aviso automático no atiendes y qué respondiste a "¿Bajo este aviso?" | `avisos/domain/aprender_avisos.dart` (motor) y `core/notificaciones/memoria_avisos.dart` | Las veces que sonó: `matix.notif.cuentas`. Lo que respondiste: la memoria común | Lo que Matix sabe de ti |
| Lo que decides sobre lo anterior (sí, no, corregir, olvidar, pausar) | `core/aprender/memoria.dart` | Solo en el teléfono (`matix_aprender_v1`) | Lo que Matix sabe de ti |
| Cuánto te toman las cosas, franjas, preguntas que saltas | `asistente/conversar/habitos.dart` | `asistente_habitos` (0124) y copia local | Lo que Matix sabe de ti |
| Correcciones del chat (nombres, am o pm) | `asistente/aprendizaje/` | `asistente_alias` (0110) y copia local | Lo que Matix sabe de ti |
| Frases enseñadas a mano | `features/atajos/` | `atajos_aprendidos` (0060) y copia local | Atajos, una por una |
| Categoría de lo capturado solo | disparador de `0081` y reglas de Plata | `movimientos`, `fin_captura_reglas` | Reglas de captura |
| Lo que pides en el Modo cama y a qué hora | `modo_cama/domain/aprendizaje_cama.dart` (motor, `Regla.hora()`) | Los pedidos, solo en el teléfono (`modo_cama_aprendido_v1`) | Lo que Matix sabe de ti (Sueño) |
| Hora en que te acuestas (solo se muestra) | `sueno/domain/aprendido_sueno.dart` (la del plan gradual, de tus noches; no se corrige a mano) | No se copia: sale de tus noches | La X o la pausa solo la ocultan; el plan gradual y la rutina no cambian |

La duración de las tareas ya se aprendía en `habitos.dart`; no se repitió.

## Reglas del motor

- Mira las últimas 8 veces, hasta 180 días. A los 30 días una vez pesa la
  mitad, y también pesa menos cuanto más atrás está en la fila.
- **Sugiere** con 2 veces y más de la mitad del peso.
- **Lo deja puesto** (siempre a la vista) con 3 veces y 70 % del peso.
- Si lo cambias, baja a sugerir. Si lo cambias dos veces, se calla. Vuelve a
  subir con 3 veces nuevas o si le dices que sí.
- Plata tiene `siempreConfirma`: nunca pasa de sugerir, ni con lo corregido a
  mano. Lo mismo tiene que valer para borrar o mandar algo a alguien.
- Un día de la semana o una franja con costumbre propia manda en ese momento.
- Topes: 300 decisiones y 200 correcciones guardadas.
- Una sola frase por semana ("Noté que…"), sin culpa.

Ideas vistas en otros, sin copiar código: Actual Budget (MIT) pone la categoría
con 3 movimientos iguales y mira unos 180 días. zoxide (MIT) multiplica la
frecuencia por 4, 2, 0,5 o 0,25 según haga menos de una hora, un día, una
semana o más; aquí el peso baja de a pocos.

## Cómo se conecta otra área

1. Saca señales de tus propias tablas: `Senal(Tema(area, que, sobre), valor,
   cuando)`. `cuando` va en hora de Lima; `anotada`, el instante real.
2. Pregunta con `concluir(tema, senales, memoria:, ahora:)`. Si es una hora del
   día, `regla: Regla.hora()` y el valor en minutos.
3. `c.puesto`: úsalo y muéstralo con `c.porque`. Si no, solo ofrécelo.
4. Si lo cambia: `memoriaAprenderProvider.notifier.deshacer(tema, valor)`.
5. Para que salga en la pantalla, un `Provider<List<Sabido>>` en
   `fuentesSabido` (`features/aprender/providers/lo_que_sabe_providers.dart`).
   Si se debe poder pausar, súmala a `_pausables` de la pantalla.

Ya conectado: la ruta `aprender` (`main.dart`), la fila en Más y la frase de la
semana en Hoy (`avisosAprenderProvider`). Sale solo el día en que Matix la dice y
va con `soloHoy`: ni notificación, ni bandeja, ni widget.

Avisos (NOTIFICACIONES): cada aviso Normal automático que sonó es una señal
"atendido" o "ignorado" del tema `avisos|aviso|<tipo>`. Con `concluir` y las
últimas 5 (Android) u 8 (iPhone) todas ignoradas, la bandeja pregunta una vez.
Lo que respondes va con `corregir` (callado, `mover:<min>` o `igual`) y es lo
único que cambia un aviso: el motor nunca baja nada solo, y lo Importante o
Urgente no se cuenta. En pausa los avisos suenan como siempre. Si olvidas uno,
vuelve a contar de cero y puede preguntar otra vez. Lo respondido en la ronda 3
(`matix.notif.aprendido` y `matix.notif.preguntados`) pasa una sola vez con
`MemoriaAprenderNotifier.migrar`.

El chat se pausa aparte, con su propio botón: `pausadas` contiene `chat`. La pausa
general no lo toca.

Pendiente de otras sesiones:

- Ninguno de SUEÑO: el modo cama ya usa `concluir`. El plan gradual lo pidió
  Gian y sale de sus noches registradas: ni la pausa (de Sueño o de todo) ni
  olvidar lo tocan, y lo aprendido nunca cambia la alarma ni el objetivo de
  sueño. La pausa de Sueño solo corta lo de la cama (anotar y sugerir).

## Medición

`test/core/aprender/simulacion_60_dias_test.dart`: una persona inventada, 60
días, 20 azares. Cambia de cuenta y de hora a mitad de camino, tiene un
comercio sin costumbre y una de cada diez veces paga con cualquier cuenta.

| De lo que propuso, acertó | Ahora | Antes |
|---|---|---|
| Categoría | 93 % | 83 % |
| Cuenta | 88 % | 36 % (la última usada) |
| Hora de la tarea | 83 % (94 % cuando la dejó puesta) | 6 % (las 9 am) |

Se calla cuando no sabe: 15 % de las categorías, 17 % de las cuentas y 32 % de
las horas. Por persona en 60 días: 27 propuestas corregidas en unos 150 gastos y
60 tareas, y 9 frases, nunca más de una por semana. Es una persona inventada:
con los datos de verdad puede salir distinto.

## Límites

- Tus decisiones no pasan de un teléfono a otro ni entran al respaldo. Al
  reinstalar, lo olvidado puede volver a aprenderse de tus movimientos y tareas.
- La hora real es la hora en que marcas la tarea. Si marcas tres o más casi
  juntas, no cuentan.
- Lo que Plata categoriza sola al capturar cuenta como tuyo si no lo corriges.

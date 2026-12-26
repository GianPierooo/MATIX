# Cómo aprende Matix (sin IA)

El motor común vive en `app/lib/core/aprender/`. No hay modelos: cuenta lo que
se repite, pesa más lo reciente y pide confirmación.

## Quién aprende qué

| Qué | Dónde se calcula | Dónde se guarda | Cómo se olvida |
|---|---|---|---|
| Categoría y cuenta de cada comercio | `finanzas/domain/aprendido_plata.dart` (motor) | No se copia: se cuenta de `movimientos` | Lo que Matix sabe de ti |
| Hora real en que terminas cada tipo de tarea | `tareas/domain/aprendido_tareas.dart` (motor) | No se copia: se cuenta de `tareas` | Lo que Matix sabe de ti |
| Lo que decides sobre lo anterior (sí, no, corregir, olvidar, pausar) | `core/aprender/memoria.dart` | Solo en el teléfono (`matix_aprender_v1`) | Lo que Matix sabe de ti |
| Cuánto te toman las cosas, franjas, preguntas que saltas | `asistente/conversar/habitos.dart` | `asistente_habitos` (0124) y copia local | Lo que Matix sabe de ti |
| Correcciones del chat (nombres, am o pm) | `asistente/aprendizaje/` | `asistente_alias` (0110) y copia local | Lo que Matix sabe de ti |
| Frases enseñadas a mano | `features/atajos/` | `atajos_aprendidos` (0060) y copia local | Atajos, una por una |
| Categoría de lo capturado solo | disparador de `0081` y reglas de Plata | `movimientos`, `fin_captura_reglas` | Reglas de captura |
| Pedidos del modo cama | rama `sueno/modo-cama` | Solo en el teléfono | En esa pantalla |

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

Pendiente de otras sesiones:

- **REDISEÑO**: agregar `avisosAprenderProvider` a `_fuentes` de
  `hoy/providers/avisos_hoy_providers.dart`. Sale solo el día en que Matix dice
  la frase. Hasta entonces la frase se ve únicamente en la pantalla.
- **APP**: abrir `LoQueSabeScreen` con la ruta `aprender` en `main.dart` y una
  fila propia en Ajustes. Hoy se entra por Atajos.
- **VOZ**: `lo_aprendido.dart` ya no se usa en la app (solo en pruebas) y se
  puede borrar; respetar `memoria.estaPausada(AreaAprender.chat)` para que la
  pausa valga también en el chat.
- **SUEÑO**: el modo cama puede usar `concluir` con `Momento` en vez de su
  propia cuenta.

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

# Entreno: lo mejor de las apps pro, aplicado a Matix

Análisis del 16-dic-2026 (sesión EJERCICIO). Sin onboarding: Matix ya sabe tu
nivel (Bloque 2), tu plan y tu sueño; el resto lo aprende de lo que registras.

## Qué hacen las mejores y qué copiamos

| App | Lo que la hace buena | En Matix |
|---|---|---|
| Hevy / Strong | Valores de la vez pasada en cada serie, descanso automático por ejercicio, RPE, récords, pantalla de bloqueo con el descanso | Meta de hoy por serie (la vez pasada + 1), "la última vez" y récord en vivo, esfuerzo por serie (Me sobraban / Justo / Al fallo), descanso con aviso aunque apagues la pantalla, pantalla siempre encendida mientras entrenas |
| StrongLifts / doble progresión | Sube solo cuando cumples todo el rango; repite si fallas | Meta de hoy: +1 rep (o +5 s) hasta el techo del rango; si fue al fallo y corto, repite. Al terminar, "Para la próxima": subir nivel, +2,5 kg de lastre, ir por 2 más o bajar |
| Fitbod | Mapa de recuperación por músculo, detección de estancamiento | Series por músculo esta semana (pecho, espalda, hombros, brazos, piernas, core) contra el rango 10-20; aviso cuando un ejercicio lleva 3 sesiones sin mejorar |
| Calimove / Thenics / Thenx | Escaleras de progresión con meta por nivel y técnica de cada paso | 11 progresiones con estado (En camino, Casi subes, Sube a X), técnica clave de cada una en vivo, y tu propia nota por ejercicio |
| Whoop / Oura | "Readiness": cuánto darle hoy según el sueño | Tu entrenador: con lo que dormiste anoche (de Sueño) te dice si hoy va ligera, normal o a buscar récord, con botón de versión ligera |
| Programas serios (RP, 5/3/1) | Semana de descarga programada | Semana suave sugerida tras 6 semanas seguidas (o 2 ejercicios estancados): mitad de series, un toque para activarla y otro para volver |
| Apps de combos de box | Combos cantados por número, tipo de round, nivel | Box con combos cantados por voz (1 jab, 2 cruzado, 3 y 4 ganchos, 5 y 6 uppercuts, defensas desde intermedio), round de técnica, velocidad, potencia o libre, y "últimos 10, a tope" |
| Apple Fitness / Duolingo | No romper la racha | "Día malo: 10 min": 3 ejercicios, 2 series, descanso corto; cuenta como entreno |

También: calentamiento de 5 minutos según lo que toca (muñecas y hombros
primero), voz que cuenta 3-2-1 al final del descanso y te dice qué sigue, con
un botón para silenciarla.

## Tu equipo y las alternativas

Entrenas pura calistenia en casa con barra, paralelas, silla y piso (la
pared cuenta como piso). Nada pide bandas, bancos ni pesas: la progresión de
fondos empieza en la silla y la transición del muscle-up es con salto desde
la silla.

Cada ejercicio tiene alternativas con ese equipo, de más fácil a más duro
(`domain/alternativas.dart`), con su técnica clave. Se cambian con "Cambiar"
en pleno entreno (las series que faltan pasan al nuevo; lo ya hecho queda
con su nombre) o en el editor ("Cambiar por una alternativa"). Al cambiar se
conservan series, reps y descanso; la progresión y el lastre se quitan
porque es otro ejercicio.

## La propuesta de hoy (31-dic-2026)

Al abrir Entreno ya hay algo concreto para hoy; el plan semanal fijo pasa a
ser opcional (Plan, rutinas y ajustes). Son reglas fijas, sin IA, en
`domain/propuesta_hoy.dart`: el mismo historial da siempre la misma propuesta.

De otras apps se tomó una idea de cada una: Fitbod arma la sesión con tu
objetivo, equipo, tiempo e historial; Runna deja decir que no estás al 100 %;
Freeletics pregunta cómo te fue y ajusta la siguiente. (Lo sabemos por sus
páginas de ayuda y reseñas, no por usarlas a fondo.)

### Qué decide y con qué

| Regla | Valor | De dónde sale |
|---|---|---|
| Días de fuerza | 2 al empezar, 3 desde el bloque 2 | ACSM 2009 (2-3 novato, 3-4 intermedio) [1] |
| Cada grupo (barras, empuje, piernas, abdomen) | 2 días por semana | OMS 2020: fuerza de todos los grupos 2 o más días [2] |
| Series | 2 al volver o empezar; suben hasta donde entra el tiempo (tope 4, o 5 si la última salió fácil) | Más series rinden más, cada vez menos: Schoenfeld 2017 [3], Pelland (preprint) [4] |
| Subir de variante | al cumplir la meta en todas las series | Doble progresión; ya estaba en la app |
| Trote y barras el mismo día | sí, trote corto antes | Schumann 2022, 43 estudios: no frena fuerza máxima ni músculo; la fuerza explosiva sí puede bajar si va en la misma sesión [5] |
| Tope de trote | 10 % más que el más largo de 30 días | Cohorte de 5205 corredores: más lesiones al pasarse de 10 % en una sesión [6] |
| Primer trote | 15 min, conversando | Prueba del habla (CDC) [7] y el arranque suave de Couch to 5K (NHS) [8] |
| Dormiste menos de 6 h | mitad de series; menos de 5 h, movilidad | Craven 2022: dormir poco baja el rendimiento cerca de 7,6 % en promedio [9] |
| Ayer duro o 3 días seguidos | día suave | Regla prudente nuestra |
| 5 días activos en la semana | descanso | Regla prudente nuestra |
| 10 días o más sin entrenar | vuelve con 2 series y 70 % del trote | Regla prudente nuestra |
| Menos de 90 min para dormir | movilidad | Regla prudente nuestra |

Lo que hay que saber de esas fuentes:

- El 10 % del estudio es sobre **distancia**; aquí se aplica a **minutos**,
  porque la distancia es opcional. Es una adaptación prudente, no un dato del
  estudio.
- Los descansos entre series (45 a 90 s) son más cortos que los 2-3 min que
  recomienda ACSM para fuerza: es para que la salida entre en el tiempo que
  tienes. Con tiempo, descansa más.
- Solo se leyeron completas las páginas del NHS [8] y MedlinePlus [10]. Lo
  demás sale del resumen que muestra el buscador, porque PubMed, PMC y ACSM no
  dejaron abrir el artículo. ACSM publicó una actualización en 2026 que no se
  pudo leer.

### Lo que completa a trotar y colgarse

Trote y barras dejan fuera el empuje, casi toda la fuerza de piernas y parte
del abdomen. La propuesta los suma, y pone primero lo que menos hiciste en 7
días. Si tu nivel lo permite, alterna la técnica de muscle-up y front lever al
inicio, con el cuerpo fresco, y la flexión vertical hacia el pino.

### Semana de ejemplo (bloque 2, sin historial, 30 min, desde un lunes)

| Día | Qué toca |
|---|---|
| Lunes | Trote 7 min, dominada, flexión, sentadilla y abdomen, vuelta 5 min |
| Martes | Trote suave y estirar |
| Miércoles | Trote y barras, otra combinación |
| Jueves | Movilidad |
| Viernes | Trote y barras |
| Sábado | Trote suave y estirar |
| Domingo | Libre |

Se recalcula cada día con lo que hiciste de verdad.

### Lo que no hace

- No escribe entrenos ni activa planes solo.
- No inventa repeticiones: "Ya lo hice" guarda las series sin contar y no
  cuentan para récords ni para subir de nivel.
- No propone lastre ni box.
- No diagnostica. Al cerrar la salida recuerda parar si algo dolió fuerte o
  hubo mareo, e ir a emergencias con dolor de pecho, desmayo o falta de aire
  (MedlinePlus [10]).

### Fuentes

1. ACSM 2009, progresión en fuerza: https://pubmed.ncbi.nlm.nih.gov/19204579/
2. OMS 2020: https://pmc.ncbi.nlm.nih.gov/articles/PMC7719906/
3. Schoenfeld 2017, volumen semanal: https://pubmed.ncbi.nlm.nih.gov/27433992/
4. Pelland y otros, preprint: https://sportrxiv.org/index.php/server/preprint/view/460
5. Schumann 2022: https://link.springer.com/article/10.1007/s40279-021-01587-7
6. Garmin-Runsafe: https://pmc.ncbi.nlm.nih.gov/articles/PMC12421110
7. CDC, prueba del habla: https://www.cdc.gov/physical-activity-basics/measuring/
8. NHS, Couch to 5K: https://www.nhs.uk/better-health/get-active/get-running-with-couch-to-5k/
9. Craven 2022: https://pmc.ncbi.nlm.nih.gov/articles/PMC9584849/
10. MedlinePlus, mareo: https://medlineplus.gov/ency/article/003093.htm

## Lo que queda para después

- Descanso en la pantalla de bloqueo con el contador vivo (notificación en
  curso, como el Live Activity de Hevy): depende de NOTIFICACIONES.
- Superseries y circuitos.
- Gráfico por ejercicio (mejor serie por sesión) en el historial.
- Semana de test de máximos cada 4-6 semanas (como Calimove).
- Fuerza relativa con tu peso de Nutrición (dominada con lastre / peso).

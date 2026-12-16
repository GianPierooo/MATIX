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

## Lo que queda para después

- Descanso en la pantalla de bloqueo con el contador vivo (notificación en
  curso, como el Live Activity de Hevy): depende de NOTIFICACIONES.
- Superseries y circuitos.
- Gráfico por ejercicio (mejor serie por sesión) en el historial.
- Semana de test de máximos cada 4-6 semanas (como Calimove).
- Fuerza relativa con tu peso de Nutrición (dominada con lastre / peso).

# Recuperar sueño (Sueño, sin IA)

Matix sugiere cómo recuperar el sueño perdido. Las reglas son puras y están
probadas en `app/lib/features/sueno/domain/recuperar_sueno.dart`. La tarjeta
para Hoy es `TarjetaRecuperarSueno`
(`app/lib/features/sueno/presentation/tarjeta_recuperar_sueno.dart`), con su
provider `recuperarSuenoProvider`
(`app/lib/features/sueno/application/recuperar_sueno.dart`). REDISEÑO la
inserta en Hoy.

Son sugerencias generales, no consejo médico.

## Qué hace

1. **Lo que faltó dormir.** Cuenta lo que faltó para llegar a 7 h anoche y en
   las últimas 7 noches, usando solo las noches completas. Si anoche falta la
   hora de dormir, no la inventa: pide completarla con un toque.
2. **Siesta en un hueco libre de hoy.** Revisa los eventos y las tareas con
   hora (Flambo viene del calendario) y deja 10 min de aire antes y después.
   - Es corta por defecto: 20 min de sueño más 10 para quedarse dormido.
   - Es de 1 h 30 min solo si anoche faltaron 2 h o más y hay sitio.
   - Va desde las 12 pm y termina a más tardar a las 3 pm, y al menos 6 h
     antes de la hora de dormir.
3. **Sin hueco, acostarse antes.** Propone acostarse hoy 15 o 30 min antes de
   lo normal (pasos moderados), y solo si esa hora todavía no pasó.
4. **Salida temprano.** Desde las 5 pm revisa lo primero de mañana antes del
   mediodía, por ejemplo Flambo a las 9 am. La alarma tiene que sonar al menos
   2 h antes (lo de Gian: levantarse antes de las 7 am). Si no alcanza, o si
   esa noche no hay alarma, avisa la noche anterior.
5. **Una sugerencia al día como máximo**, y en la tarjeta, no como
   notificación. Se calla si durmió bien o si tocó "Hoy no". El aviso de salida
   temprano sale aunque haya tocado "Hoy no".

## Siesta corta o larga y total del día

Con mucha deuda (2 h o más anoche, o 5 h o más en la semana) y la tarde
libre, se ofrecen las dos y él elige. Por ejemplo, de martes a jueves sale
de Flambo a la 1 pm y puede dormir de 1:10 a 2:50 pm. Si la larga acaba a
menos de 8 h de su hora de dormir, una frase avisa que puede costarle
dormirse a su hora. Ya hecha la siesta, la tarjeta da el total del día
(noche + siesta), aparte de las horas de la noche, que no cambian.

## Plan de ajuste gradual (`domain/ajuste_sueno.dart`)

- La hora de levantarse queda fija.
- La meta de esta noche es su hora típica reciente (la mediana de sus
  últimas 5 noches con hora de dormir) menos 15 min, o 30 si está a más de
  2 h del objetivo.
- Nunca es más temprano que el objetivo guardado, que no cambia.
- Como sale de la mediana, la meta baja recién cuando lo logra unas noches,
  y una noche mala no tira abajo lo avanzado.
- En Sueño se ven la meta, si anoche la cumplió y el avance desde lo más
  tarde de hace una semana.
- Con un plan en curso, "acuéstate antes" usa esa meta.

## Alarma reforzada (lo que permite cada sistema)

| | Android | iPhone iOS 26 (AlarmKit) | iPhone antes de iOS 26 |
|---|---|---|---|
| Posponer de 0 a 3 veces | Sí | Sí | No (son avisos) |
| Apagar con una suma | Sí, con "Apagar sin la suma" manteniendo presionado | No: el botón de apagar es del sistema | No |
| Volver a sonar a los 5 min ("¿Sigues de pie?") | Sí, hasta 3 veces si no responde | Sí, una vez | No |
| Despertar suave | Sí, apagado de fábrica | No (AlarmKit no deja subir el volumen) | No |
| La alarma toma el audio | Sí | Lo maneja el sistema | Lo maneja el sistema |

**La alarma toma el audio (Android).** Al sonar pide el audio de forma
transitoria (uso alarma): Spotify, el ambiente de Matix y otras apps se pausan
o callan mientras suena, y lo recuperan al apagarla, posponerla o si el
servicio termina por un fallo. Primero empieza a sonar y después pide el
audio, así pedirlo nunca la retrasa; si el sistema no se lo da (por ejemplo,
en una llamada en curso) suena igual. Con audífonos: Android saca las alarmas
por el parlante además de los audífonos (es regla del sistema para el canal de
alarma); no se puede forzar solo parlante desde la app. Falta verlo en el
Honor.

**Despertar suave (Android, apagado de fábrica).** Solo en el primer sonar de
la mañana: el sonido suave (el pad de los sonidos para dormir) sube de -30 dB
a 0 en 60 s, sin vibrar. Si a los 60 s no la apagó, entra el tono de alarma de
siempre con vibración. Si el sonido suave no carga, suena directo el tono del
sistema. Lo pospuesto y el "¿Sigues de pie?" suenan siempre firmes, y la suma
para apagar sigue igual. No se puede prender sin escuchar antes la muestra
(12 s de la misma subida, por el canal de alarma).

Todo viene apagado. No se usa contar pasos ni escanear algo: pedirían
permisos de sensores o de cámara para algo que la suma ya cubre.

## Botones

- **Agendar siesta.** Guarda la siesta de hoy en el teléfono y programa dos
  avisos: uno para acostarse y otro para despertar. El de despertar suena sí o
  sí (`programarConPrioridad`).
- **Otra hora.** Abre un selector de hora y valida que la siesta acabe antes
  del límite.
- **Hoy no.** Calla la tarjeta hasta mañana.
- **Quitar siesta.** Quita la siesta y cancela sus avisos.

La siesta se cuenta aparte: no se suma a ninguna noche ni la cambia, y no hace
falta migración.

## Fuentes

- Sleep Foundation, deuda de sueño (menos de 7 h; recuperar es lento):
  https://www.sleepfoundation.org/how-sleep-works/sleep-debt-and-catch-up-sleep
- Mayo Clinic, "Napping: Do's and don'ts for healthy adults" (20 a 30 min, a
  primera hora de la tarde, no después de las 3 pm):
  https://www.mayoclinic.org/healthy-lifestyle/adult-health/in-depth/napping/art-20048319
- Sleep Foundation, power nap (unos 20 min, o unos 90 min para un ciclo
  completo; las largas dan más pesadez y, tarde, estorban la noche):
  https://www.sleepfoundation.org/sleep-hygiene/power-nap

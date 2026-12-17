# Captura automática de gastos (idea tipo Monedita)

Objetivo: que los yapeos, plineos y consumos con tarjeta entren solos a Plata,
sin servidor propio, sin IA, gratis y con la PC apagada.

Referencia: Monedita (moneditaapp.com, Perú). Lee correos de bancos (Gmail u
Outlook por OAuth, o reenvío a un alias), y en Android lee las notificaciones
de Yape y de las apps de bancos con Plin. Reglas por palabra para categorizar,
bandeja "sin categoría", modo "guardar al instante / revisar antes", importa
los últimos 30 días al conectar, avisa honesto de lo que no capta.

## Limitación clave

Yape NO manda correo por cada yapeo: solo los que envías, y desde el mínimo
que elijas (S/ 10 o más). Lo que te yapean no llega por correo. Plin igual:
el correo lo manda el banco y solo de lo que pagas. Por eso hacen falta dos
vías.

## Vías

1. **Android: lector de notificaciones** (NotificationListenerService nativo).
   Filtra en el teléfono por paquete (Yape, apps de BCP, Interbank, BBVA,
   Scotiabank, Sip/agora) y descarta el resto. Capta yapeos chicos y los
   recibidos. Guiar el permiso de acceso a notificaciones y la exclusión de
   batería (crítica en Honor). No existe en iPhone.
2. **Correo: Google Apps Script en el Gmail del dueño.** Activador cada 5 min,
   `GmailApp.search` con los remitentes de abajo y `newer_than:1d`,
   `UrlFetchApp.fetch` a una Edge Function de Supabase con un secreto propio.
   La función parsea con regex e inserta. Sin OAuth propio, sin caducidad de
   7 días. El dueño pega el script una vez (lo prepara FINANZAS en
   `tools/apps-script/` con instrucciones paso a paso). Sirve para iPhone.
3. **Deduplicar**: mismo monto, ±3 min y comercio parecido = un solo
   movimiento. Guardar el id del correo o de la notificación para no repetir.

## Formatos reales (sacados del Gmail del dueño, anonimizados)

| Remitente | Asunto | Qué es | Campos (regex sobre texto plano) |
|---|---|---|---|
| `notificaciones@notificacionesbcp.com.pe` | `Realizaste un consumo con tu Tarjeta de Débito BCP - Servicio de Notificaciones BCP` | Gasto débito BCP (incluye Plin pagado desde BCP: comercio `PLIN-NOMBRE`) | `Realizaste un consumo de *S/ 25.00* con tu *Tarjeta de Débito BCP* en *COMERCIO.*`; `Fecha y hora \| *05 de enero de 2027 - 03:06 PM*`; `Número de operación \| *123456*` |
| `notificaciones@notificacionesbcp.com.pe` | `Constancia de Yapeo a Celular - Servicio de Notificaciones BCP` | Yapeo enviado desde BCP | `Realizaste un yapeo a celular de *S/ 40.00*`; `Enviado a \| *NOMBRE*`; `Destino \| *Banco*`; `Fecha y hora \| *05 de enero de 2027 - 03:35 PM*`; `Número de operación \| [*01234567*]` |
| `notificaciones@notificacionesbcp.com.pe` | `Realizaste un retiro de tu wardadito.` | Movimiento entre cuentas propias (NO es gasto: transferencia) | `Realizaste un retiro de *S/ 15.00* en tu wardadito *NOMBRE*`; `Fecha y hora \| *02 de diciembre de 2026 - 10:58:50*` |
| `servicioalcliente@netinterbank.com.pe` | `Constancia de Pago Plin` | Plin / pago desde Interbank | Tipo en `Constancia de ...` (ej. `recarga Plin a tarjeta de transporte`); fecha `15 Dic. 2026 08:06 AM`; `Moneda y monto: \| S/ 5.00`; `Código de operación: \| 00123456`; destinatario cuando aplica |
| `no-reply@servicioalcliente.sip.pe` | `Sip, realizaste un consumo con tu Tarjeta de Crédito Sip` | Gasto tarjeta de crédito Sip | `Establecimiento: \| COMERCIO`; `Monto: \| S/. 1.60`; `Fecha de operación: \| 12/12/2026 a las 11:22` |
| `no-reply@servicioalcliente.sip.pe` | `El pago de tu Tarjeta de Crédito Sip se realizó con éxito` | Pago de tarjeta (transferencia, no gasto nuevo) | — |
| `no-reply@operaciones.agora.pe` | `Realizaste una operación` | Envío a celular desde Sip (a Yape u otro) | `Operación realizada: Enviar a celular`; `MontoS/ 20.00`; `Enviado aNOMBRE`; `DestinoYape`; `Fecha y Hora14/12/2026 - 11:47`; `Nro. de Operación123456789` (sin separadores en el texto plano) |

Ignorar: avisos de empleo, encuestas (`medallia`), comprobantes y estados de
cuenta, promociones (`avisos.interbank.pe`).

Notas de parseo:
- Montos con `S/` o `S/.`, separador de miles posible (`1,234.50`).
- Fechas en tres formatos: `05 de enero de 2027 - 03:06 PM`,
  `15 Dic. 2026 08:06 AM`, `12/12/2026 a las 11:22` / `14/12/2026 - 11:47`.
  Todo en hora de Lima.
- El cuerpo del BCP viene con `*` de negrita en texto plano; quitarlos antes.
- Número de operación = clave de deduplicación por banco.
- Movimientos entre cuentas propias (wardadito, yapeo a uno mismo, pago de
  tarjeta) van como transferencia, no como gasto. Detectar el nombre del
  dueño en "Enviado a".

## UX en Plata

- Interruptor "Guardar al instante / Revisar antes" (por defecto: revisar).
- Bandeja "Por revisar" y "Sin categoría", con un toque para categorizar.
- Reglas por palabra clave (sin IA): "si el comercio dice X → categoría Y";
  aprender del último uso del mismo comercio. Mapa inicial de suscripciones
  (Spotify, Google Workspace, Netflix, iCloud…).
- Cuenta de origen deducida (Tarjeta Débito BCP, Interbank Cuenta Simple,
  Sip Crédito) y saldo que se cuadra una vez.
- Aviso honesto en la pantalla de conexión de lo que no se capta por vía.
- Importar los últimos 30 días al conectar.

## Privacidad

Nada de datos personales en el repo, en logs ni en tests: los tests usan
ejemplos inventados con esta forma. El secreto de la Edge Function va en
variables de entorno de Supabase, nunca en el código.

## Análisis de Monedita (15-dic-2026)

Fuentes públicas: la web moneditaapp.com (incluidas `/privacidad` y
`/terminos`), su ficha de Google Play (`com.monedita.app`) y la de App Store.
No hay reseñas escritas ni prensa: la app tiene 10+ descargas en Play y una
sola calificación en App Store, así que esto describe lo que la app dice
hacer, no lo que está probado que funciona.

### Qué es

App peruana de finanzas en soles, hecha por una persona natural. Es una PWA
en React empaquetada para Android, iOS y web, con una asistente con IA
("Moni"). Plan gratis (registro a mano y por voz, presupuestos, metas, 2
cuentas) y Pro a S/ 9.90 al mes o S/ 89.90 al año. **La captura automática
por correo es solo Pro.**

### Flujo de conexión

- **Correo, tres caminos**: OAuth a Gmail (pasa por un tercero, Composio, que
  pide acceso completo y guarda registros hasta un año), OAuth a Outlook, o
  reenvío a una dirección propia con un filtro por dominio del banco. Detecta
  si el reenvío no llega ("Esperando el primer correo") y avisa que el correo
  del trabajo o la universidad puede bloquearlo. Si luego conectas por OAuth,
  ofrece apagar el reenvío para no duplicar.
- **Después de conectar**: lee correos recientes para detectar qué tarjetas
  tienes y a qué tarjeta va cada gasto (por los últimos 4 dígitos), muestra
  "Importando tus movimientos" con barra de avance y te deja seguir usando la
  app. El saldo arranca en cero.
- **Notificaciones (solo Android)**: viene apagado. Una pantalla "que tus
  yapeos y plines se anoten solos" explica qué lee y qué no, y guía el
  permiso paso a paso (en Xiaomi, la pantalla roja de "Peligro"). Botón
  "Quitar el ahorro de batería". Si en 3 días no llega ningún aviso y no está
  exenta, sugiere quitar el ahorro. Si Android revoca el acceso, lo dice y
  ofrece volver a darlo. Muestra el estado en vivo: "el último llegó hace X"
  o "vi un aviso pero no pude mandarlo, revisa tu internet".
- **iPhone**: un Atajo que filtra en el teléfono y borra el código de
  seguridad de Yape antes de enviar.

### Qué capta y qué no (lo dice la propia app)

- Correo: BCP, Interbank, BBVA, Scotiabank, Agora, Falabella, Ripley, BanBif,
  Banco de la Nación, Pichincha, Mibanco, Pibank, cajas, iO, Yape y Plin.
  **Sip no aparece.**
- Lo que el correo no capta: Yape solo manda correo desde S/ 10; Yape y Plin
  avisan cuando pagas, no cuando te pagan; el banco no avisa los depósitos.
  Los correos de Yape y Plin no traen tarjeta: pide asociarlos a una cuenta.
- Lector de notificaciones: solo la app Yape, solo los Plin de Interbank,
  BBVA y Scotiabank, y las compras de iO. Lo demás (claves, códigos) se
  descarta en el teléfono.
- No cuenta dos veces el pago de la tarjeta de crédito.

### Revisión, categorías y duplicados

- "Guardar al instante" o "revisar antes"; si revisas, confirma en el chat.
- Tarjetas "N sin categoría" y "N sin cuenta"; "No hay nada pendiente".
- Reglas por palabra ("cuando el nombre diga esto, va a esta categoría") en
  una pantalla de reglas. Además usa IA (Gemini y un respaldo) para leer el
  correo.
- Guarda el id de cada aviso para no procesarlo dos veces y detecta "cargo
  doble".
- Transferencias entre cuentas propias: a mano. No encontré detección
  automática.

### Avisos y resúmenes

"Tu número en la mañana" (cuánto puedes gastar hoy), aviso por cada gasto
registrado con lo que te queda, pagos fijos 2 días antes y el día, pago de
tarjeta, gastos fuera de lo normal ("Rappi 3 veces esta semana"), cierre del
día, racha y resúmenes semanal y mensual tipo "stories".

### Privacidad

Dice guardar solo monto, comercio, fecha y últimos 4 dígitos, no el correo.
Pero el texto completo pasa por un LLM externo y por Composio (logs hasta un
año en EE. UU.).

### Qué copiamos

1. Filtro en el teléfono: lista blanca de paquetes **y** que el texto tenga
   un monto en soles. Lo demás nunca sale del teléfono.
2. Borrar el código de seguridad de Yape y cualquier clave antes de subir.
3. Panel de salud del lector: "último aviso hace X", alerta si pasan 3 días
   sin avisos, detectar que Android apagó el acceso y ofrecer reactivarlo.
4. Guía de permisos con botones directos a "acceso a notificaciones" y a
   "batería sin restricciones", con pasos para Honor.
5. Aviso honesto de qué cubre cada vía (tabla de abajo).
6. Interruptor "Guardar al instante / Revisar antes" y tarjetas "N por
   revisar / N sin categoría" en Plata.
7. Reglas por palabra editables, y que al corregir una categoría la próxima
   vez del mismo comercio ya salga bien.
8. Asociar cada fuente (Yape, BCP débito, Sip crédito…) a una cuenta una vez.
9. El pago de la tarjeta no es gasto.
10. Dedupe doble: id del correo o notificación, más monto, ±3 min y comercio
    parecido entre vías.

### Qué hacemos mejor

1. **Gratis y sin terceros**: Apps Script corre en la cuenta de Google del
   dueño, sin OAuth de una app no verificada, sin Composio, sin LLM. Todo es
   regex auditable.
2. **Sip y agora sí** (Monedita no los lista).
3. **Transferencias propias automáticas**: wardadito, yapeo a ti mismo (por
   tus nombres guardados en la config, nunca en el repo) y pago de tarjeta.
4. **Lo que no se entendió no se pierde**: queda en "No entendido" con su
   texto para revisarlo; lo entendido guarda solo los campos y se borra el
   texto crudo.
5. **Aprende de ti sin IA**: la categoría del último uso de ese comercio.
6. Sin rachas ni "stories" que presionan.
7. Pedir el saldo inicial de cada cuenta en vez de arrancar en cero (ya lo
   hace el asistente de Plata).

### Qué no copiamos

Pasar el correo por terceros, mandar el texto bancario a una IA, la captura
detrás de pago o cupos, la gamificación de rachas y arrancar el saldo en cero.

### Qué capta cada vía (para mostrar en la app)

| Movimiento | Correo (Apps Script) | Notificación (Android) |
|---|---|---|
| Consumo con tarjeta BCP, Sip | Sí | Si la app del banco avisa |
| Yapeo que envías desde BCP | Sí (desde el mínimo que elegiste) | Sí |
| Yapeo que **recibes** | No | Sí |
| Plin que envías (Interbank) | Sí | Sí |
| Plin que recibes | No | Sí |
| Wardadito, pago de tarjeta | Sí (como transferencia) | Depende del banco |
| iPhone | Sí | No existe |

### Diseño elegido

- **Un solo parser, en SQL** (`0081`): las dos vías dejan el texto en
  `fin_capturas` y un trigger parsea, deduplica, deduce cuenta y categoría,
  y guarda al instante si ese es el modo. Un formato nuevo se arregla en un
  solo lugar y se prueba con `tools/test-sql.sh`.
- Correo: Apps Script → Edge Function `plata-captura` (secreto en variables
  de Supabase) → `fin_capturas`.
- Notificación: servicio nativo → `fin_capturas` con la anon key de la app
  (como todo lo demás, ver 0051), con cola local si no hay internet.

### Boceto de la bandeja

```
┌ Plata ─────────────────────────────┐
│ 3 por revisar · 1 sin categoría  > │   ← tarjeta en Plata
└────────────────────────────────────┘

┌ Por revisar ──────────────────────────┐
│ Hoy                                   │
│ ─ S/ 29.90  SPOTIFY      Suscripciones│
│   BCP débito · correo   [Guardar] [x] │
│ ─ S/ 12.50  Maria        Ingreso      │
│   Yape · aviso          [Guardar] [x] │
│ ─ S/ 50.00  A ti mismo   Transferencia│
│   BCP → ?               [Elegir cuenta]│
│ [Guardar todo lo que tiene categoría] │
│                                       │
│ No entendido (1)                     >│
└───────────────────────────────────────┘
```

## Hoja de ruta de Plata después de la captura (aprobada por Gian, 16-dic-2026)

Sale del análisis de Monedita y de apps parecidas (Mobills, Goodbudget,
Copilot, Rocket Money, Emma, PocketGuard). Todo sin IA, gratis y sin repetir
lo que Matix ya hace.

| Bloque | Qué incluye |
|---|---|
| 1. Lo que más te salva | Tarjetas de crédito con cierre, pago, línea y deuda (soles y dólares), aviso antes del vencimiento, sin contar dos veces la compra y su pago; mejor día para comprar con la tarjeta (idea de Mobills). Número "disponible hoy" en Hoy y en Plata (lo que queda tras pagos fijos, idea de Emma/PocketGuard). Día de cobro con "te faltan S/ X antes del sueldo" y calendario de pagos e ingresos de los próximos 30 días. |
| 2. Mejoras a lo que entra solo | Revisar lo que entró solo dentro del Cierre del día. Si entra un gasto parecido a un pago por hacer: "¿esto es tu luz?" y marcarlo pagado. Cuadrar el saldo de una cuenta con un toque. Apartar plata para metas. |
| 3. Avisos inteligentes sin IA | Suscripción nueva, subida de precio o cobro duplicado. Gastos anuales repartidos en cuotas (SOAT, regalos de diciembre, idea de Goodbudget). Resumen del domingo: gastos hormiga, fines de semana, lo que se disparó contra el mes pasado. |
| 4. Después | Dólares como moneda completa con el tipo de cambio del día. Widget con el disponible de hoy y el próximo pago. |

No se copia: chat con IA y predicciones (regla de cero IA), cancelar
suscripciones o conectarse directo al banco (no hay cómo en Perú),
presupuesto base cero (demasiado trabajo), dividir cuentas con amigos
(Matix es solo para ti) ni más lectura de recibos con cámara.

## Dólares (bloque 4, migración 0121)

Plata ya maneja dólares: cuentas y tarjetas en USD, y cada movimiento guarda
su monto en soles más el monto en dólares y el tipo de cambio de ese día
(`moneda`, `monto_original`, `tipo_cambio`). El tipo de cambio lo baja la app
(open.er-api.com, con respaldo en currency-api de jsDelivr) y lo guarda en el
teléfono; sin internet usa el último y lo avisa.

La captura automática todavía NO convierte: un aviso o correo en US$ sin
"S/" sigue cayendo en "No entendido" (`fin_parsear_aviso`, 0081) para que lo
anotes a mano en el editor, donde eliges dólares y el tipo de cambio viene
puesto. Pasarlo a automático necesita el tipo de cambio en SQL; queda para
después.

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

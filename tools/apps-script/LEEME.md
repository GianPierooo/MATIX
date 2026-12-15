# Plata: que tus gastos del correo entren solos

Este script lee **solo** los correos de tus bancos (BCP, Interbank, Sip y
agora) desde tu propia cuenta de Google y se los pasa a Matix cada 5
minutos. Funciona con la PC apagada y sirve para el iPhone y el Android.
No usa IA ni servidores de terceros, y es gratis.

Lo pegas una sola vez (unos 5 minutos).

## Paso a paso

1. Entra a <https://script.google.com> con la cuenta de Gmail donde te
   llegan los correos del banco y toca **Nuevo proyecto**.
2. Ponle de nombre `Matix Plata` (arriba a la izquierda).
3. Borra lo que trae el editor y pega todo el contenido de
   `plata_captura.gs` (está en esta misma carpeta). Guarda con el ícono del
   disquete o Ctrl + S.
4. Pon la clave:
   - En la barra izquierda toca el engranaje **Configuración del proyecto**.
   - Baja a **Propiedades de la secuencia de comandos** → **Agregar
     propiedad de la secuencia de comandos**.
   - Propiedad: `PLATA_SECRETO`.
   - Valor: la clave `PLATA_CAPTURA_SECRETO` que está en
     `tools/.env.prod.local` de la PC (cópiala tal cual, sin comillas).
   - Toca **Guardar propiedades de la secuencia de comandos**.
5. Vuelve al editor (el ícono `< >`), elige la función **instalar** en el
   menú de arriba y toca **Ejecutar**.
6. Google te pedirá permiso:
   - **Revisar permisos** → elige tu cuenta.
   - Saldrá "Google no ha verificado esta app": es normal, porque la app
     eres tú. Toca **Configuración avanzada** → **Ir a Matix Plata (no
     seguro)** → **Permitir**.
7. Espera a que termine: en el **Registro de ejecución** verás cuántos
   correos de los últimos 30 días importó. Ya está: desde ahora revisa tu
   correo cada 5 minutos.

Abre Plata en Matix: lo importado te espera en **Por revisar**.

## Qué capta y qué no

- **Sí**: consumos con tu tarjeta de débito BCP, yapeos que envías desde
  BCP (desde el mínimo que elegiste para los correos de Yape), movimientos
  del wardadito, Plin e Interbank, consumos con la tarjeta Sip y envíos
  desde agora.
- **No**: lo que te yapean o plinean (el banco no manda correo de eso) ni
  los yapeos por debajo de tu mínimo. Para eso está el lector de avisos del
  Android.
- Lo que va entre tus propias cuentas (wardadito, pago de la tarjeta, yapeo
  a ti mismo) entra como transferencia, no como gasto.

## Si algo falla

- **"Falta la clave PLATA_SECRETO"**: repite el paso 4.
- **"Matix respondió 401"**: la clave está mal copiada.
- Para apagarlo: elige la función **desinstalar** y toca **Ejecutar**.
- Si tu banco usa otro remitente, agrégalo a la lista `REMITENTES` del
  inicio del script.

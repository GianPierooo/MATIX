# Matix más dinámico: recorrido (23-dic-2026)

Pedido de Gian: "mucho más dinámico, lo máximo posible". En dos sentidos:
que se sienta viva al tocarla y que cambie sola según su día. Se usan las
piezas que ya existen, sin otro sistema:

- `Aparecer` (entrada escalonada), `rutaDesdeTarjeta` y `TransicionMatix`
  (`core/movimiento.dart`);
- `AnilloAnimado`, `BarraAnimada`, `ContadorAnimado`, `Rebote`, `Pulso` y
  `celebrar` (`widgets/animados.dart`);
- `Esqueleto` y `EstadoVacio` (`widgets/estados.dart`), `CheckMatix` y
  `MatixAnimado`;
- `Tacto` para los hápticos;
- nuevo: `relojMinutoProvider` (`core/reloj.dart`), la hora que avanza sola
  cada minuto.

Todo respeta "reducir movimiento" (`menosMovimiento` / `duracionMov`).

## Qué estaba estático o brusco, y cómo quedó

| Sección | Antes | Ahora |
|---|---|---|
| Agenda | La línea de Ahora quedaba fija en la hora a la que abriste | Baja sola cada minuto, en Hoy y en Semana (`relojMinutoProvider`) |
| Agenda | Sin nada con hora, solo un texto | El vacío ofrece "Agregar algo con hora" |
| Tareas | Vacío sin acción | "Nueva tarea" en Hoy, Próximo, Algún día y Todas |
| Universidad (cursos, detalle, horario) | Rueda de carga | Esqueleto |
| Archivadas, Revisión de vencidas | Rueda de carga | Esqueleto |
| Categorías de Plata, Sobre mí, Briefing | Rueda de carga | Esqueleto |
| Cuerpo, pestaña Comida | Solo totales; la lista de lo comido quedaba en la pantalla completa | "Lo que comiste hoy" por comida con sus kcal, y sin nada, una línea que invita a registrar |
| Nutrición (día completo) | Cuatro "Nada registrado." con la mascota dormida | "Anotar desayuno / almuerzo / cena / entre comidas" en un toque |
| Ejercicio, Historial | Vacío sin acción | "Entrenar o anotar uno" (empezar lo de hoy o anotar uno ya hecho) |

## Ya estaba bien (no se tocó)

| Qué | Dónde |
|---|---|
| La tarea marcada se desvanece y se cierra | Tareas (TAREAS, 1963047) |
| Números, anillos y barras que avanzan hasta el valor nuevo | Vida, Cuerpo, Plata, Metas, Sueño, Ejercicio |
| Tarjeta que crece al detalle | Vida, Proyectos, Metas, Comida |
| Cambio suave entre pestañas | Barra inferior (fundido) y vistas de Agenda (AnimatedSwitcher) |
| Celebración al cumplir una meta | Metas generales y de Plata, Entreno, Cierre del día |
| Esqueleto al cargar | Hoy, Vida, Agenda, Tareas, Apuntes, Plata, Comida |
| Matix con gesto según lo que pasa | Hoy (feliz, sorpresa, celebra, duerme) |
| Vacíos de "todo al día" sin botón (a propósito) | Avisos, Papelera, Búsqueda, Bandeja de Plata |

## Pendiente

- **Hoy**: el orden y la acción principal según mañana, tarde y noche, y
  "Ahora" que avanza solo. Se hace cuando APP publique sus cambios en
  `hoy_screen.dart` y `home_shell.dart`, para no chocar.

-- 0124_asistente_habitos.sql: lo que Matix aprende de las respuestas de Gian.
--
-- Una fila por respuesta contada. NO guarda la frase dicha, solo el dato:
--
--   asunto   qué clase de cosa era (tramite, entrega, compra...)
--   que      la pregunta (cuando, duracion, tope...), 'dia', 'franja',
--            'minutos' (lo que de verdad tomó), 'categoria' o 'seguimiento'
--   como     dato, no_se, salto, corte... o cómo le fue (listo, no_pude...)
--   valor    el dato contado: minutos, 'tarde', 'manana'
--
-- La app cuenta con reglas simples (sin IA) sobre los últimos 90 días y todo
-- se ve y se borra en "Lo que Matix aprendió". Queda fuera de la bitácora
-- (0072) a propósito: si él lo borra, se borra. `tarea_id` va sin llave
-- foránea para que vaciar la papelera no choque con esto.
--
-- Aditiva: solo crea la tabla. Acceso como en 0110.

create table if not exists public.asistente_habitos (
  id         uuid primary key default gen_random_uuid(),
  asunto     text not null check (length(trim(asunto)) > 0),
  que        text not null check (length(trim(que)) > 0),
  como       text not null check (length(trim(como)) > 0),
  valor      text check (length(valor) <= 60),
  tarea_id   uuid,
  creado_en  timestamptz not null default now()
);

create index if not exists asistente_habitos_creado_idx
  on public.asistente_habitos (creado_en desc);

alter table public.asistente_habitos enable row level security;
drop policy if exists app_anon_todo on public.asistente_habitos;
create policy app_anon_todo on public.asistente_habitos for all to anon, authenticated
  using (true) with check (true);
grant select, insert, update, delete on table public.asistente_habitos to anon, authenticated;

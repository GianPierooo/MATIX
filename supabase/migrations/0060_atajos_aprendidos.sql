-- 0060_atajos_aprendidos.sql — Matix aprende de Gian SIN IA.
--
-- Cuando el chat local no entiende una frase, pregunta qué quiso decir y
-- guarda la respuesta como atajo: frase normalizada → comando + parámetros.
-- La próxima vez la reconoce directo. Todo determinista.
--
--   comando = 'frase'        parametros = {"frase": "qué tareas tengo hoy"}
--             (se reescribe a una frase que el chat ya entiende)
--   comando = 'crear_tarea'  parametros = {"titulo": "..."}
--   comando = 'crear_apunte' parametros = {"titulo": "..."}
--
-- Aditiva: solo crea la tabla (if not exists). Acceso de la app como en 0051.

create table if not exists public.atajos_aprendidos (
  id             uuid primary key default gen_random_uuid(),
  frase          text not null unique check (length(trim(frase)) > 0),
  frase_original text not null default '',
  comando        text not null check (length(trim(comando)) > 0),
  parametros     jsonb not null default '{}'::jsonb,
  usos           int not null default 0,
  creado_en      timestamptz not null default now(),
  actualizado_en timestamptz not null default now()
);

drop trigger if exists atajos_aprendidos_tocar on public.atajos_aprendidos;
create trigger atajos_aprendidos_tocar before update on public.atajos_aprendidos
  for each row execute function public.tocar_actualizado();

alter table public.atajos_aprendidos enable row level security;
drop policy if exists app_anon_todo on public.atajos_aprendidos;
create policy app_anon_todo on public.atajos_aprendidos for all to anon, authenticated
  using (true) with check (true);
grant select, insert, update, delete on table public.atajos_aprendidos to anon, authenticated;

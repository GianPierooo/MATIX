-- 0110_asistente_alias.sql — el asistente sin IA aprende de las correcciones.
--
-- Cada vez que Gian corrige o confirma algo, se guarda un alias:
--
--   tipo = 'termino'  clave = cómo lo dijo ("dentsta")
--                     valor = la tarea que era ("llamar al dentista")
--   tipo = 'hora'     clave = la hora dicha sin a. m./p. m. ("h5")
--                     valor = 'am' o 'pm' (lo que eligió con el chip)
--   tipo = 'empate'   clave = la frase que se pudo entender de dos formas
--                     valor = el comando que eligió
--
-- La app consulta una copia local (offline-first) y sube los cambios cuando
-- hay red. Aditiva: solo crea la tabla (if not exists). Acceso como en 0060.

create table if not exists public.asistente_alias (
  id             uuid primary key default gen_random_uuid(),
  tipo           text not null check (tipo in ('termino', 'hora', 'empate')),
  clave          text not null check (length(trim(clave)) > 0),
  valor          text not null check (length(trim(valor)) > 0),
  usos           int not null default 0,
  creado_en      timestamptz not null default now(),
  actualizado_en timestamptz not null default now(),
  unique (tipo, clave)
);

drop trigger if exists asistente_alias_tocar on public.asistente_alias;
create trigger asistente_alias_tocar before update on public.asistente_alias
  for each row execute function public.tocar_actualizado();

alter table public.asistente_alias enable row level security;
drop policy if exists app_anon_todo on public.asistente_alias;
create policy app_anon_todo on public.asistente_alias for all to anon, authenticated
  using (true) with check (true);
grant select, insert, update, delete on table public.asistente_alias to anon, authenticated;

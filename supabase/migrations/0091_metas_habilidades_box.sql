-- 0091 · Habilidades como metas de hábito + meta de box (sesión METAS).
-- Aditiva: no borra ni cambia proyectos. Idempotente.
--
-- - metas.clave: identificador fijo para que otras áreas encuentren una meta
--   (EJERCICIO busca clave = 'box' para sumar un avance al registrar box).
-- - metas.proyecto_id: de qué proyecto/habilidad salió la meta.
-- - Cada proyecto con es_skill = true (salvo Calistenia, que toma EJERCICIO)
--   pasa a "Practicar <nombre>" 3 veces por semana. Activa si la habilidad
--   estaba activa; en pausa si estaba aparcada o terminada.

alter table public.metas add column if not exists clave text;
alter table public.metas
  add column if not exists proyecto_id uuid
  references public.proyectos(id) on delete set null;

create unique index if not exists metas_clave_uk
  on public.metas (clave) where clave is not null;
create unique index if not exists metas_proyecto_uk
  on public.metas (proyecto_id) where proyecto_id is not null;

insert into public.metas (titulo, tipo, veces_semana, estado, porque, proyecto_id)
select
  'Practicar ' || p.nombre,
  'habito',
  3,
  case when p.estado = 'activo' then 'activa' else 'pausada' end,
  nullif(trim(coalesce(p.descripcion, '')), ''),
  p.id
from public.proyectos p
where p.es_skill
  and p.id <> '336cb202-dc18-43cf-82fa-70f87b58b1dc'
  and lower(p.nombre) <> 'calistenia'
  and not exists (select 1 from public.metas m where m.proyecto_id = p.id);

insert into public.metas (titulo, tipo, veces_semana, clave, porque)
select 'Volver al box', 'habito', 2, 'box', null
where not exists (select 1 from public.metas where clave = 'box');

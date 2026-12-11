-- Rediseño: fecha meta opcional del proyecto. "En riesgo" ahora exige 14 días
-- sin actividad Y una fecha meta; sin fecha meta, el proyecto quieto se ve en
-- gris ("Sin actividad"), no en rojo.
alter table public.proyectos add column if not exists fecha_meta date;

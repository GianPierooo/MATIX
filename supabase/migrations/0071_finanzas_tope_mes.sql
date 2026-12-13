-- 0071 · Tope general del mes (Finanzas, ronda "más simple").
--
-- Un presupuesto SIN categoría es el tope de TODO el gasto del periodo
-- ("Gastaste S/ 1 240 de S/ 2 000"). Solo se relaja el NOT NULL de
-- categoria_id (no se pierde ningún dato) y se garantiza un único tope
-- general por periodo. Los presupuestos por categoría no cambian.

alter table public.fin_presupuestos
  alter column categoria_id drop not null;

create unique index if not exists uq_fin_presupuestos_general
  on public.fin_presupuestos (periodo)
  where categoria_id is null;

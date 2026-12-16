-- 0120: "¿Esto es tu luz?" (bloque 2 de Plata).
--
-- Cuando entra solo (o anotas a mano) un gasto que se parece a un pago por
-- hacer, la app pregunta si es ese pago. Si dices que sí, este RPC enlaza el
-- gasto que YA existe con el programado y avanza su próxima fecha, sin crear
-- otro movimiento: así el pago no cuenta dos veces.
--
-- ADITIVA: solo una función nueva. No toca datos existentes.

create or replace function public.fin_enlazar_programado(
  p_mov_id uuid,
  p_id uuid,
  p_fecha_esperada date,
  p_categoria_texto text default null
) returns boolean
language plpgsql
set search_path = public
as $$
declare
  p public.fin_programados;
  m public.movimientos;
begin
  select * into p from public.fin_programados where id = p_id for update;
  if not found or not p.activo or p.proxima_fecha <> p_fecha_esperada then
    return false;
  end if;
  select * into m from public.movimientos where id = p_mov_id for update;
  if not found or m.programado_id is not null or m.tipo <> p.tipo then
    return false;
  end if;
  update public.movimientos set
    programado_id = p.id,
    -- La categoría del pago solo entra si el gasto no tenía una.
    categoria_id = coalesce(m.categoria_id, p.categoria_id),
    categoria = case
      when m.categoria_id is null and p.categoria_id is not null
           and nullif(trim(p_categoria_texto), '') is not null
        then trim(p_categoria_texto)
      else m.categoria end,
    nota = case when trim(m.nota) = '' then p.nombre else m.nota end
  where id = m.id;
  perform public._fin_avanzar_programado(p);
  return true;
end;
$$;

grant execute on function public.fin_enlazar_programado(uuid, uuid, date, text)
  to anon, authenticated;

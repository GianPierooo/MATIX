-- 0058_nutricion.sql — Nutrición, fase N1 (docs/Nutricion.md).
--
-- Sección NUEVA (decidida por Gian el 10-dic-2026): comidas, calorías y macros,
-- agua y peso. Sin IA: el resumen del día y las metas se calculan en Dart.
--
-- Aditiva: solo crea tablas (if not exists) y carga el catálogo semilla con
-- `on conflict do nothing`. Acceso de la app con la anon key, igual que
-- 0051_acceso_anon.sql (RLS activo + política app_anon_todo).
--
-- El perfil NO trae datos personales en la semilla: peso, talla y fecha de
-- nacimiento los carga Gian desde la app (el repo es público).

-- 1) Catálogo de alimentos y platos. Valores POR 100 g.
create table if not exists public.nutri_alimentos (
  id             uuid primary key default gen_random_uuid(),
  nombre         text not null unique,
  sinonimos      text[] not null default '{}',
  kcal           numeric(7,2) not null check (kcal >= 0),
  proteina       numeric(6,2) not null default 0 check (proteina >= 0),
  carbos         numeric(6,2) not null default 0 check (carbos >= 0),
  grasa          numeric(6,2) not null default 0 check (grasa >= 0),
  fibra          numeric(6,2) not null default 0 check (fibra >= 0),
  etiquetas      text[] not null default '{}',
  fuente         text not null default 'propio'
                   check (fuente in ('INS', 'estimado', 'propio', 'etiqueta')),
  favorito       boolean not null default false,
  activo         boolean not null default true,
  creado_en      timestamptz not null default now(),
  actualizado_en timestamptz not null default now()
);

-- 2) Porciones con nombre ("1 plato", "1 taza") y sus gramos.
create table if not exists public.nutri_porciones (
  id          uuid primary key default gen_random_uuid(),
  alimento_id uuid not null references public.nutri_alimentos(id) on delete cascade,
  nombre      text not null,
  gramos      numeric(7,2) not null check (gramos > 0),
  orden       int not null default 0,
  unique (alimento_id, nombre)
);

-- 3) Lo que comiste. Guarda COPIA de kcal y macros: editar el catálogo no
--    cambia el historial.
create table if not exists public.nutri_registros (
  id          uuid primary key default gen_random_uuid(),
  comido_en   timestamptz not null default now(),
  comida      text not null check (comida in ('desayuno', 'almuerzo', 'cena', 'snack')),
  alimento_id uuid references public.nutri_alimentos(id) on delete set null,
  nombre      text not null,
  porcion     text not null default '',
  cantidad    numeric(6,2) not null default 1 check (cantidad > 0),
  gramos      numeric(7,2),
  kcal        numeric(7,2) not null check (kcal >= 0),
  proteina    numeric(6,2) not null default 0,
  carbos      numeric(6,2) not null default 0,
  grasa       numeric(6,2) not null default 0,
  nota        text not null default '',
  creado_en   timestamptz not null default now()
);
create index if not exists nutri_registros_comido_en_idx
  on public.nutri_registros (comido_en desc);

-- 4) Agua.
create table if not exists public.nutri_agua (
  id            uuid primary key default gen_random_uuid(),
  registrado_en timestamptz not null default now(),
  ml            int not null check (ml > 0 and ml <= 5000)
);
create index if not exists nutri_agua_registrado_en_idx
  on public.nutri_agua (registrado_en desc);

-- 5) Peso: uno por día (fecha de Lima); registrar de nuevo el mismo día lo
--    reemplaza.
create table if not exists public.nutri_peso (
  id             uuid primary key default gen_random_uuid(),
  fecha          date not null unique,
  kg             numeric(5,2) not null check (kg > 20 and kg < 400),
  creado_en      timestamptz not null default now(),
  actualizado_en timestamptz not null default now()
);

-- 6) Perfil y metas: una sola fila (id = 1).
create table if not exists public.nutri_perfil (
  id                   int primary key default 1 check (id = 1),
  sexo                 text check (sexo in ('hombre', 'mujer')),
  nacimiento           date,
  talla_cm             numeric(5,1) check (talla_cm is null or (talla_cm > 100 and talla_cm < 250)),
  actividad            text not null default 'ligero'
                         check (actividad in ('sedentario', 'ligero', 'moderado', 'alto')),
  objetivo             text not null default 'ganar'
                         check (objetivo in ('bajar', 'mantener', 'ganar')),
  ajuste_kcal          int not null default 300 check (ajuste_kcal between -1000 and 1000),
  proteina_g_kg        numeric(3,1) not null default 1.8 check (proteina_g_kg between 0.8 and 3),
  grasa_pct            numeric(4,1) not null default 25 check (grasa_pct between 15 and 45),
  meta_kcal_manual     int check (meta_kcal_manual is null or meta_kcal_manual between 1000 and 6000),
  meta_proteina_manual int check (meta_proteina_manual is null or meta_proteina_manual between 30 and 400),
  meta_agua_ml_manual  int check (meta_agua_ml_manual is null or meta_agua_ml_manual between 500 and 6000),
  vaso_ml              int not null default 250 check (vaso_ml between 100 and 1000),
  actualizado_en       timestamptz not null default now()
);
insert into public.nutri_perfil (id) values (1) on conflict (id) do nothing;

-- 7) actualizado_en automático (trigger de 0001).
drop trigger if exists nutri_alimentos_tocar on public.nutri_alimentos;
create trigger nutri_alimentos_tocar before update on public.nutri_alimentos
  for each row execute function public.tocar_actualizado();
drop trigger if exists nutri_peso_tocar on public.nutri_peso;
create trigger nutri_peso_tocar before update on public.nutri_peso
  for each row execute function public.tocar_actualizado();
drop trigger if exists nutri_perfil_tocar on public.nutri_perfil;
create trigger nutri_perfil_tocar before update on public.nutri_perfil
  for each row execute function public.tocar_actualizado();

-- 8) Acceso de la app (sin login, ver 0051).
do $$
declare
  t text;
begin
  foreach t in array array['nutri_alimentos', 'nutri_porciones', 'nutri_registros',
                           'nutri_agua', 'nutri_peso', 'nutri_perfil'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('drop policy if exists app_anon_todo on public.%I', t);
    execute format(
      'create policy app_anon_todo on public.%I for all to anon, authenticated '
      'using (true) with check (true)', t);
    execute format(
      'grant select, insert, update, delete on table public.%I to anon, authenticated', t);
  end loop;
end $$;

-- 9) Catálogo semilla. Por 100 g. fuente:
--    INS      = Tablas Peruanas de Composición de Alimentos (CENAN/INS), valor
--               tomado de extractos; confirmar en tablasperuanas.ins.gob.pe.
--    estimado = valor típico de referencia (USDA u otras), corregible en la app.
insert into public.nutri_alimentos
  (nombre, sinonimos, kcal, proteina, carbos, grasa, fibra, etiquetas, fuente)
values
  -- Platos peruanos
  ('Lomo saltado con arroz', '{lomo}', 147, 5.1, 19.3, 5.4, 0.8, '{plato,frito}', 'INS'),
  ('Seco de pollo con arroz', '{seco}', 129, 7.6, 17, 3.4, 1, '{plato}', 'INS'),
  ('Pollo a la olla con arroz', '{}', 150, 7.3, 20, 4.5, 0.8, '{plato}', 'INS'),
  ('Arroz chaufa de pollo', '{chaufa,chaufa de pollo}', 176, 7, 24, 5.8, 0.8, '{plato,frito}', 'INS'),
  ('Arroz con pollo', '{}', 137, 6.5, 20, 3.5, 1.2, '{plato}', 'estimado'),
  ('Ají de gallina con arroz', '{aji de gallina,aji de pollo}', 147, 6.5, 16, 6.3, 0.6, '{plato}', 'INS'),
  ('Papa a la huancaína', '{huancaina}', 120, 3, 14, 6, 1.2, '{plato}', 'INS'),
  ('Papa rellena', '{}', 133, 5, 17, 5, 1.3, '{plato,frito}', 'INS'),
  ('Tallarines verdes con pollo', '{tallarines verdes}', 160, 7, 20, 6, 1.2, '{plato}', 'estimado'),
  ('Tallarín saltado de pollo', '{tallarin saltado}', 140, 7, 17, 4.5, 1, '{plato}', 'estimado'),
  ('Ceviche de pescado', '{cebiche,ceviche}', 110, 18.7, 3, 1.5, 0.5, '{plato,proteina_alta}', 'estimado'),
  ('Pollo a la brasa cuarto pecho', '{pollo a la brasa,brasa pecho}', 202, 26.7, 0, 10.7, 0, '{proteina_alta}', 'estimado'),
  ('Pollo a la brasa cuarto pierna', '{brasa pierna}', 225, 24.6, 0, 14.8, 0, '{proteina_alta}', 'estimado'),
  ('Papas fritas', '{papitas fritas}', 312, 3.4, 41, 15, 3.8, '{frito}', 'estimado'),
  ('Causa de pollo', '{causa}', 190, 7.6, 22, 8.5, 1.5, '{plato}', 'estimado'),
  ('Menú típico (segundo con arroz)', '{menu,menu del dia}', 143, 6, 20, 4.5, 1.5, '{plato}', 'estimado'),
  ('Estofado de pollo con arroz', '{estofado}', 125, 7, 16, 3.5, 1, '{plato}', 'estimado'),
  ('Frejoles con arroz', '{frijoles con arroz,frejoles}', 140, 5, 25, 2, 4, '{plato}', 'estimado'),
  ('Lentejas con arroz', '{lentejas}', 130, 5.5, 24, 1.5, 3.5, '{plato}', 'estimado'),
  ('Sopa de pollo', '{caldo de gallina,caldo,sopa}', 50, 4, 5, 1.5, 0.5, '{plato}', 'estimado'),
  ('Pan con chicharrón', '{}', 250, 11, 24, 12, 1.5, '{frito}', 'estimado'),
  ('Tamal', '{tamal de pollo}', 200, 6, 22, 10, 2, '{}', 'estimado'),
  ('Salchipapa', '{salchipapas}', 290, 7, 28, 17, 2.5, '{frito,ultraprocesado}', 'estimado'),
  ('Hamburguesa', '{}', 250, 13, 24, 11, 1.5, '{ultraprocesado}', 'estimado'),
  ('Pizza', '{}', 266, 11, 33, 10, 2.3, '{ultraprocesado}', 'estimado'),
  ('Anticuchos de corazón', '{anticucho,anticuchos}', 160, 22, 3, 7, 0, '{proteina_alta}', 'estimado'),
  ('Chicharrón de cerdo', '{chicharron}', 400, 27, 0, 32, 0, '{frito}', 'estimado'),
  ('Empanada de carne', '{empanada}', 300, 9, 30, 16, 1.5, '{}', 'estimado'),
  ('Sándwich de pollo', '{sanguche de pollo,pan con pollo}', 230, 13, 24, 9, 1.5, '{}', 'estimado'),
  ('Batido de avena con plátano y leche', '{batido,batido de avena}', 100, 4.5, 15, 2.6, 1.5, '{bebida}', 'estimado'),
  -- Carbohidratos y tubérculos
  ('Arroz blanco cocido', '{arroz}', 115, 2.5, 25.4, 0.3, 0.4, '{}', 'INS'),
  ('Arroz integral cocido', '{}', 112, 2.6, 23.5, 0.9, 1.8, '{integral}', 'estimado'),
  ('Quinua cocida', '{quinoa}', 120, 4.4, 21.3, 1.9, 2.8, '{integral}', 'estimado'),
  ('Avena en hojuelas', '{avena,quaker}', 389, 16.9, 66, 6.9, 10.6, '{integral}', 'estimado'),
  ('Fideos cocidos', '{fideos,tallarines,pasta}', 158, 5.8, 31, 0.9, 1.8, '{}', 'estimado'),
  ('Papa sancochada', '{papa,patata}', 87, 1.9, 20, 0.1, 1.8, '{}', 'estimado'),
  ('Camote sancochado', '{camote,batata}', 76, 1.4, 17.7, 0.1, 2.5, '{}', 'estimado'),
  ('Choclo sancochado', '{choclo,maiz}', 96, 3.4, 21, 1.5, 2.4, '{}', 'estimado'),
  ('Yuca sancochada', '{yuca}', 125, 1, 30, 0.3, 1.5, '{}', 'estimado'),
  ('Pan francés', '{pan,pan de mesa}', 290, 9, 57, 2.5, 2.5, '{}', 'estimado'),
  ('Pan integral', '{pan de molde integral}', 250, 10, 43, 3.5, 6, '{integral}', 'estimado'),
  ('Galletas de soda', '{galletas,soda}', 430, 9, 70, 13, 2.5, '{ultraprocesado}', 'estimado'),
  -- Proteínas
  ('Huevo', '{huevo sancochado,huevo frito,huevos}', 143, 12.6, 0.7, 9.5, 0, '{proteina_alta}', 'estimado'),
  ('Clara de huevo', '{claras}', 52, 10.9, 0.7, 0.2, 0, '{proteina_alta}', 'estimado'),
  ('Pechuga de pollo cocida', '{pechuga,pollo}', 165, 31, 0, 3.6, 0, '{proteina_alta}', 'estimado'),
  ('Carne de res cocida', '{bistec,carne,res}', 200, 26, 0, 10, 0, '{proteina_alta}', 'estimado'),
  ('Pescado cocido', '{pescado,bonito,jurel}', 128, 26, 0, 2.5, 0, '{proteina_alta}', 'estimado'),
  ('Atún en agua', '{atun,lata de atun}', 116, 25.5, 0, 0.8, 0, '{proteina_alta}', 'estimado'),
  ('Hígado de res cocido', '{higado}', 175, 26.5, 5, 4.7, 0, '{proteina_alta}', 'estimado'),
  ('Lentejas cocidas', '{menestra}', 116, 9, 20, 0.4, 7.9, '{integral}', 'estimado'),
  ('Frejol canario cocido', '{frejol,frijol}', 127, 8.7, 22.8, 0.5, 6.4, '{integral}', 'estimado'),
  ('Queso fresco', '{queso}', 264, 17.5, 2.7, 20.8, 0, '{proteina_alta}', 'estimado'),
  ('Yogur griego natural', '{yogur griego}', 97, 9, 4, 5, 0, '{proteina_alta}', 'estimado'),
  ('Proteína en polvo', '{whey,proteina,scoop}', 400, 80, 8, 6, 0, '{proteina_alta}', 'estimado'),
  -- Lácteos y bebidas
  ('Leche entera', '{leche}', 61, 3.2, 4.8, 3.3, 0, '{bebida}', 'estimado'),
  ('Leche evaporada', '{leche de tarro}', 134, 6.8, 10, 7.6, 0, '{}', 'estimado'),
  ('Yogur bebible', '{yogur,yogurt}', 80, 3, 13, 1.8, 0, '{bebida}', 'estimado'),
  ('Jugo de naranja', '{jugo}', 45, 0.7, 10.4, 0.2, 0.2, '{bebida}', 'estimado'),
  ('Chicha morada', '{chicha}', 50, 0.2, 12.5, 0, 0, '{bebida}', 'estimado'),
  ('Gaseosa', '{coca cola,inca kola,refresco}', 42, 0, 10.6, 0, 0, '{bebida,ultraprocesado}', 'estimado'),
  ('Café negro', '{cafe}', 2, 0.1, 0, 0, 0, '{bebida}', 'estimado'),
  -- Frutas y verduras
  ('Plátano de seda', '{platano,banana,guineo}', 89, 1.1, 22.8, 0.3, 2.6, '{fruta}', 'estimado'),
  ('Manzana', '{}', 52, 0.3, 13.8, 0.2, 2.4, '{fruta}', 'estimado'),
  ('Mandarina', '{}', 53, 0.8, 13.3, 0.3, 1.8, '{fruta}', 'estimado'),
  ('Papaya', '{}', 43, 0.5, 10.8, 0.3, 1.7, '{fruta}', 'estimado'),
  ('Palta', '{aguacate}', 160, 2, 8.5, 14.7, 6.7, '{grasa_buena}', 'estimado'),
  ('Ensalada mixta', '{ensalada,lechuga y tomate}', 18, 0.9, 3.5, 0.2, 1.2, '{verduras}', 'estimado'),
  ('Brócoli sancochado', '{brocoli}', 35, 2.4, 7.2, 0.4, 3.3, '{verduras}', 'estimado'),
  ('Verduras salteadas', '{verduras}', 50, 2, 6, 2.5, 2, '{verduras}', 'estimado'),
  -- Grasas y extras
  ('Maní tostado', '{mani,cacahuate}', 585, 24, 21, 50, 8.5, '{grasa_buena}', 'estimado'),
  ('Mantequilla de maní', '{crema de mani}', 588, 25, 20, 50, 6, '{grasa_buena}', 'estimado'),
  ('Aceite vegetal', '{aceite}', 884, 0, 0, 100, 0, '{}', 'estimado'),
  ('Mantequilla', '{}', 717, 0.9, 0.1, 81, 0, '{}', 'estimado'),
  ('Azúcar', '{}', 387, 0, 100, 0, 0, '{}', 'estimado'),
  ('Mermelada', '{}', 250, 0.4, 63, 0.1, 1, '{}', 'estimado'),
  ('Chocolate de leche', '{chocolate,sublime}', 535, 7.7, 59, 30, 3.4, '{ultraprocesado}', 'estimado')
on conflict (nombre) do nothing;

insert into public.nutri_porciones (alimento_id, nombre, gramos, orden)
select a.id, p.nombre, p.gramos, p.orden
from (values
  ('Lomo saltado con arroz', '1 plato', 450, 0),
  ('Seco de pollo con arroz', '1 plato', 450, 0),
  ('Pollo a la olla con arroz', '1 plato', 450, 0),
  ('Arroz chaufa de pollo', '1 plato', 400, 0),
  ('Arroz con pollo', '1 plato', 450, 0),
  ('Ají de gallina con arroz', '1 plato', 400, 0),
  ('Papa a la huancaína', '1 porción', 250, 0),
  ('Papa rellena', '1 unidad', 200, 0),
  ('Tallarines verdes con pollo', '1 plato', 400, 0),
  ('Tallarín saltado de pollo', '1 plato', 394, 0),
  ('Ceviche de pescado', '1 plato', 250, 0),
  ('Pollo a la brasa cuarto pecho', '1 cuarto', 225, 0),
  ('Pollo a la brasa cuarto pierna', '1 cuarto', 142, 0),
  ('Papas fritas', '1 porción', 150, 0),
  ('Causa de pollo', '1 tajada', 250, 0),
  ('Menú típico (segundo con arroz)', '1 plato', 500, 0),
  ('Estofado de pollo con arroz', '1 plato', 450, 0),
  ('Frejoles con arroz', '1 plato', 400, 0),
  ('Lentejas con arroz', '1 plato', 400, 0),
  ('Sopa de pollo', '1 plato', 500, 0),
  ('Pan con chicharrón', '1 unidad', 200, 0),
  ('Tamal', '1 unidad', 200, 0),
  ('Salchipapa', '1 porción', 350, 0),
  ('Hamburguesa', '1 unidad', 200, 0),
  ('Pizza', '1 tajada', 107, 0),
  ('Anticuchos de corazón', '1 palito', 100, 0),
  ('Chicharrón de cerdo', '1 porción', 100, 0),
  ('Empanada de carne', '1 unidad', 130, 0),
  ('Sándwich de pollo', '1 unidad', 150, 0),
  ('Batido de avena con plátano y leche', '1 vaso', 400, 0),
  ('Arroz blanco cocido', '1 taza', 170, 0),
  ('Arroz blanco cocido', '1 plato', 250, 1),
  ('Arroz integral cocido', '1 taza', 195, 0),
  ('Quinua cocida', '1 taza', 185, 0),
  ('Avena en hojuelas', '1/2 taza', 40, 0),
  ('Avena en hojuelas', '1 cda', 10, 1),
  ('Fideos cocidos', '1 taza', 140, 0),
  ('Papa sancochada', '1 unidad', 150, 0),
  ('Camote sancochado', '1 unidad', 150, 0),
  ('Choclo sancochado', '1 mazorca', 150, 0),
  ('Yuca sancochada', '1 trozo', 150, 0),
  ('Pan francés', '1 unidad', 35, 0),
  ('Pan integral', '1 tajada', 30, 0),
  ('Galletas de soda', '1 paquete', 34, 0),
  ('Huevo', '1 unidad', 50, 0),
  ('Clara de huevo', '1 unidad', 33, 0),
  ('Pechuga de pollo cocida', '1 filete', 150, 0),
  ('Carne de res cocida', '1 bistec', 120, 0),
  ('Pescado cocido', '1 filete', 150, 0),
  ('Atún en agua', '1 lata', 120, 0),
  ('Hígado de res cocido', '1 porción', 100, 0),
  ('Lentejas cocidas', '1 taza', 200, 0),
  ('Frejol canario cocido', '1 taza', 180, 0),
  ('Queso fresco', '1 tajada', 30, 0),
  ('Yogur griego natural', '1 pote', 150, 0),
  ('Proteína en polvo', '1 scoop', 30, 0),
  ('Leche entera', '1 vaso', 250, 0),
  ('Leche entera', '1 taza', 245, 1),
  ('Leche evaporada', '1 cda', 15, 0),
  ('Yogur bebible', '1 vaso', 250, 0),
  ('Jugo de naranja', '1 vaso', 250, 0),
  ('Chicha morada', '1 vaso', 250, 0),
  ('Gaseosa', '1 vaso', 250, 0),
  ('Gaseosa', '1 botella', 500, 1),
  ('Café negro', '1 taza', 240, 0),
  ('Plátano de seda', '1 unidad', 120, 0),
  ('Manzana', '1 unidad', 180, 0),
  ('Mandarina', '1 unidad', 90, 0),
  ('Papaya', '1 taza', 145, 0),
  ('Palta', '1/4 unidad', 50, 0),
  ('Palta', '1 cda', 15, 1),
  ('Ensalada mixta', '1 plato', 150, 0),
  ('Brócoli sancochado', '1 taza', 155, 0),
  ('Verduras salteadas', '1 taza', 150, 0),
  ('Maní tostado', '1 puñado', 30, 0),
  ('Mantequilla de maní', '1 cda', 16, 0),
  ('Aceite vegetal', '1 cda', 13, 0),
  ('Mantequilla', '1 cdta', 5, 0),
  ('Azúcar', '1 cdta', 5, 0),
  ('Mermelada', '1 cda', 20, 0),
  ('Chocolate de leche', '1 barra', 30, 0)
) as p(alimento, nombre, gramos, orden)
join public.nutri_alimentos a on a.nombre = p.alimento
on conflict (alimento_id, nombre) do nothing;

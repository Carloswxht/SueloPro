-- SueloPro v1.29 · Material previsto de cada obra (Carlos, 8 dic).
-- El panel calcula el material que necesita cada obra con los datos del presupuesto (m², tipo de suelo,
-- colocación recta o en espiga, metros de rodapié y puertas) y los consumos de cada empresa.
-- 1) ajustes_suelos.merma_espiga_pct (15 %): merma del suelo cuando va en espiga (la recta sigue con merma_pct).
-- 2) ajustes_suelos.consumos (jsonb): consumos de material de cada empresa (Ajustes → «Consumos de material»).
--    Vacío = los valores de La Giralda que trae el panel.
-- 3) proyectos_suelos.material_previsto (jsonb): el material previsto ajustado a mano en la obra
--    (vacío = el calculado del presupuesto).
-- Solo añade columnas: se guardan con las funciones de siempre (actualizar_suelos: Ajustes con
-- editar_ajustes; la obra, quien la ve). La web anterior sigue igual.
-- Se aplica con el «aplícalo» de Carlos. Sin DELETE ni DROP. Se puede aplicar dos veces.

begin;

alter table suelos.ajustes_suelos add column if not exists merma_espiga_pct numeric default 15
  check (merma_espiga_pct is null or (merma_espiga_pct >= 0 and merma_espiga_pct <= 100));

alter table suelos.ajustes_suelos add column if not exists consumos jsonb
  check (consumos is null or (jsonb_typeof(consumos) = 'object' and pg_column_size(consumos) < 4000));

alter table suelos.proyectos_suelos add column if not exists material_previsto jsonb
  check (material_previsto is null or (jsonb_typeof(material_previsto) = 'object' and pg_column_size(material_previsto) < 20000));

commit;

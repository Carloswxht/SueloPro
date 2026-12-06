-- SueloPro · combinaciones de diseño (6 dic 2026)
-- PASO OBLIGATORIO antes de publicar SueloPro v1.5.
-- Rehace una función y cambia el diseño guardado de Suelos La Giralda (sin borrar nada). Se puede pasar dos veces seguidas.
--
-- Desde la v1.5, una empresa que no elige nada tiene la combinación «Original SueloPro» (acero, antracita,
-- gris claro y blanco, letra Moderna, esquinas suaves). Antes era el café y crema de La Giralda.
-- 1) El tema admite «guardadas»: hasta 8 combinaciones guardadas por la empresa, cada una con
--    nombre (hasta 30 letras), acento y, si quiere, oscuro, fondo, tarjeta, letra, esquinas y sombras.
-- 2) Suelos La Giralda queda con su café y crema escrito en su tema, para que se vea igual que hoy.

create or replace function privado.combinacion_limpia_suelos(p jsonb)
returns jsonb
language plpgsql
immutable
set search_path to ''
as $function$
declare r jsonb; k text; v_nombre text;
begin
  if p is null or jsonb_typeof(p) <> 'object' then return null; end if;
  v_nombre := left(btrim(regexp_replace(regexp_replace(coalesce(p->>'nombre', ''), '[[:cntrl:]<>]', '', 'g'), '\s+', ' ', 'g')), 30);
  if v_nombre = '' or coalesce(p->>'acento', '') !~ '^#[0-9A-Fa-f]{6}$' then return null; end if;
  r := jsonb_build_object('nombre', v_nombre, 'acento', upper(p->>'acento'));
  foreach k in array array['oscuro', 'fondo', 'tarjeta'] loop
    if coalesce(p->>k, '') ~ '^#[0-9A-Fa-f]{6}$' then r := r || jsonb_build_object(k, upper(p->>k)); end if;
  end loop;
  if p->>'letra' in ('clasica', 'elegante', 'moderna', 'geometrica', 'artesana', 'robusta', 'serena', 'tecnica') then
    r := r || jsonb_build_object('letra', p->>'letra');
  end if;
  if p->>'esquinas' in ('rectas', 'suaves', 'redondas') then r := r || jsonb_build_object('esquinas', p->>'esquinas'); end if;
  if p->>'sombras' in ('sin', 'suaves', 'marcadas') then r := r || jsonb_build_object('sombras', p->>'sombras'); end if;
  return r;
end $function$;
revoke all on function privado.combinacion_limpia_suelos(jsonb) from public, anon, authenticated;

create or replace function privado.tema_limpio_suelos(p jsonb)
returns jsonb
language plpgsql
immutable
set search_path to ''
as $function$
declare r jsonb := '{}'::jsonb; k text; g jsonb;
begin
  if p is null or jsonb_typeof(p) <> 'object' then return '{}'::jsonb; end if;
  if p->>'tema' in ('clasico') then r := r || jsonb_build_object('tema', p->>'tema'); end if;
  foreach k in array array['oscuro', 'fondo', 'tarjeta'] loop
    if coalesce(p->>k, '') ~ '^#[0-9A-Fa-f]{6}$' then r := r || jsonb_build_object(k, upper(p->>k)); end if;
  end loop;
  if p->>'letra' in ('clasica', 'elegante', 'moderna', 'geometrica', 'artesana', 'robusta', 'serena', 'tecnica') then
    r := r || jsonb_build_object('letra', p->>'letra');
  end if;
  if p->>'esquinas' in ('rectas', 'suaves', 'redondas') then
    r := r || jsonb_build_object('esquinas', p->>'esquinas');
  end if;
  if p->>'sombras' in ('sin', 'suaves', 'marcadas') then
    r := r || jsonb_build_object('sombras', p->>'sombras');
  end if;
  if coalesce(p->>'portada', '') ~ '^https://[^[:space:]"''()<>\\]+$' and length(p->>'portada') <= 500 then
    r := r || jsonb_build_object('portada', p->>'portada');
  end if;
  if jsonb_typeof(p->'app') = 'boolean' and (p->>'app')::boolean then
    r := r || jsonb_build_object('app', true);
  end if;
  -- Combinaciones guardadas: las 8 primeras que valgan, en su orden.
  if jsonb_typeof(p->'guardadas') = 'array' then
    select jsonb_agg(c order by n) into g
      from (select privado.combinacion_limpia_suelos(e) c, n
              from jsonb_array_elements(p->'guardadas') with ordinality a(e, n)) s
     where c is not null;
    if g is not null then
      select jsonb_agg(c order by n) into g
        from jsonb_array_elements(g) with ordinality a(c, n) where n <= 8;
      r := r || jsonb_build_object('guardadas', g);
    end if;
  end if;
  return r;
end $function$;
revoke all on function privado.tema_limpio_suelos(jsonb) from public, anon, authenticated;

-- Suelos La Giralda: su café y crema, escrito (solo si aún no tiene colores propios elegidos).
insert into suelos.ajustes_suelos (negocio_id)
select n.id from comun.negocios n
 where n.slug = 'suelos-la-giralda' and n.tipo = 'suelos'
   and not exists (select 1 from suelos.ajustes_suelos a where a.negocio_id = n.id);
update suelos.ajustes_suelos a
   set color_marca = '#C0932E',
       tema = a.tema || '{"tema":"clasico","oscuro":"#2A2118","fondo":"#E7E0D2","tarjeta":"#FBF8F1","letra":"clasica","esquinas":"rectas","sombras":"suaves"}'::jsonb
  from comun.negocios n
 where n.id = a.negocio_id and n.slug = 'suelos-la-giralda' and n.tipo = 'suelos'
   and a.color_marca is null and not (a.tema ? 'oscuro' or a.tema ? 'fondo' or a.tema ? 'tarjeta');

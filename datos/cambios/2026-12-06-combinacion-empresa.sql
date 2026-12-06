-- SueloPro · combinación de la empresa (6 dic 2026)
-- PASO OBLIGATORIO antes de publicar SueloPro v1.6.
-- Rehace dos funciones y pone los colores de las dos empresas que hay (sin borrar nada). Se puede pasar dos veces seguidas.
--
-- Cada empresa ve dos combinaciones fijas: «Original» (de SueloPro) y la suya, con el nombre de la empresa
-- (ajustes_suelos.tema.marca: acento, oscuro, fondo, tarjeta, letra, esquinas, sombras). La pone la plataforma
-- (Carlos) al darla de alta; el dueño la usa pero no la cambia (como «app»). Después, las que guarde ella (tema.guardadas).

-- 1) La limpieza del tema admite «marca».
create or replace function privado.tema_limpio_suelos(p jsonb)
returns jsonb
language plpgsql
immutable
set search_path to ''
as $function$
declare r jsonb := '{}'::jsonb; k text; g jsonb; m jsonb;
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
  -- Combinación de la empresa (sin nombre: lleva el de la empresa).
  if jsonb_typeof(p->'marca') = 'object' then
    m := privado.combinacion_limpia_suelos((p->'marca') || '{"nombre":"marca"}'::jsonb);
    if m is not null then r := r || jsonb_build_object('marca', m - 'nombre'); end if;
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

-- 2) Al guardar Ajustes: «app» y «marca» solo las cambia la plataforma (el dueño conserva las que tenga).
create or replace function privado.ajustes_tema_suelos()
returns trigger
language plpgsql
security definer
set search_path to ''
as $function$
declare k text;
begin
  new.tema := privado.tema_limpio_suelos(new.tema);
  if not coalesce(privado.es_plataforma(), false) then
    foreach k in array array['app', 'marca'] loop
      new.tema := (new.tema - k)
        || case when tg_op = 'UPDATE' and old.tema ? k then jsonb_build_object(k, old.tema -> k) else '{}'::jsonb end;
    end loop;
  end if;
  return new;
end $function$;
revoke all on function privado.ajustes_tema_suelos() from public, anon, authenticated;

-- 3) y 4) Las dos empresas que hay. El disparador no deja poner «marca» fuera de la plataforma,
--    así que se aparta solo mientras se escriben estas dos filas.
alter table suelos.ajustes_suelos disable trigger ajustes_tema;

-- 3) Suelos La Giralda: su combinación es el café y crema de siempre.
update suelos.ajustes_suelos a
   set tema = a.tema || '{"marca":{"acento":"#C0932E","oscuro":"#2A2118","fondo":"#E7E0D2","tarjeta":"#FBF8F1","letra":"clasica","esquinas":"rectas","sombras":"suaves"}}'::jsonb
  from comun.negocios n
 where n.id = a.negocio_id and n.slug = 'suelos-la-giralda' and n.tipo = 'suelos' and not (a.tema ? 'marca');

-- 4) Suelos El Roble [Prueba]: «Roble y salvia» (roble, verde muy oscuro, salvia claro, blanco, letra Artesana), puesta.
update suelos.ajustes_suelos a
   set color_marca = '#B07D45',
       tema = (a.tema - 'oscuro' - 'fondo' - 'tarjeta' - 'letra' - 'esquinas' - 'sombras')
              || '{"tema":"clasico","oscuro":"#23302A","fondo":"#E9EDE6","tarjeta":"#FFFFFF","letra":"artesana","esquinas":"suaves","sombras":"suaves","marca":{"acento":"#B07D45","oscuro":"#23302A","fondo":"#E9EDE6","tarjeta":"#FFFFFF","letra":"artesana","esquinas":"suaves","sombras":"suaves"}}'::jsonb
  from comun.negocios n
 where n.id = a.negocio_id and n.slug = 'suelos-el-roble-prueba' and n.tipo = 'suelos' and not (a.tema ? 'marca');

alter table suelos.ajustes_suelos enable trigger ajustes_tema;

-- SueloPro v1.12 · Almacén (primera entrega): artículos, compras a mano, salidas a obra,
-- sobrantes que vuelven y recuentos. Opción de cada empresa, apagada por defecto.
-- Solo añade cosas nuevas (columna, tablas y funciones): la web anterior sigue funcionando igual.
-- Se aplica con el «aplícalo» de Carlos. Sin DELETE ni DROP.

begin;

-- 1) Interruptor de la empresa (Ajustes → Almacén). Apagado por defecto.
alter table suelos.ajustes_suelos add column if not exists almacen boolean not null default false;

-- 2) Artículos del almacén de cada empresa
create table if not exists suelos.articulos_suelos (
  id bigint generated always as identity primary key,
  negocio_id integer not null references comun.negocios(id),
  created_at timestamptz not null default now(),
  nombre text not null check (length(btrim(nombre)) between 1 and 60),
  unidad text not null default 'uds' check (length(btrim(unidad)) between 1 and 12),
  categoria_gasto text not null default 'Material' check (length(btrim(categoria_gasto)) between 1 and 30),
  stock numeric not null default 0,                                   -- lo cambian solo los movimientos
  minimo numeric check (minimo is null or minimo >= 0),               -- avisa al bajar de aquí
  precio numeric check (precio is null or precio >= 0),               -- último precio por unidad (compras)
  foto_url text check (foto_url is null or foto_url ~ '^https://'),
  activo boolean not null default true,
  orden integer not null default 0
);
create unique index if not exists articulos_suelos_nombre_unico on suelos.articulos_suelos (negocio_id, lower(btrim(nombre)));
alter table suelos.articulos_suelos enable row level security;
revoke all on suelos.articulos_suelos from public, anon, authenticated;

-- 3) Movimientos: cada entrada o salida queda apuntada (quién, cuándo, cuánto y para qué obra)
create table if not exists suelos.movimientos_almacen_suelos (
  id bigint generated always as identity primary key,
  negocio_id integer not null references comun.negocios(id),
  created_at timestamptz not null default now(),
  articulo_id bigint not null references suelos.articulos_suelos(id),
  tipo text not null check (tipo in ('compra', 'salida', 'devolucion', 'recuento', 'anulacion')),
  cantidad numeric not null,              -- con signo: + entra al almacén, - sale
  stock_despues numeric not null,
  importe numeric check (importe is null or importe >= 0),   -- solo compras: lo pagado por esta línea
  fecha date not null default current_date,
  proveedor text check (proveedor is null or length(proveedor) <= 80),
  compra uuid,                            -- agrupa las líneas de una misma compra (un ticket)
  gasto_id bigint references suelos.gastos_suelos(id) on delete set null,
  proyecto_id bigint references suelos.proyectos_suelos(id),
  proyecto text,
  ticket_url text check (ticket_url is null or ticket_url ~ '^https://'),
  foto_url text check (foto_url is null or foto_url ~ '^https://'),
  nota text check (nota is null or length(nota) <= 300),
  autor_id integer,
  autor_nombre text
);
create index if not exists movimientos_almacen_suelos_articulo on suelos.movimientos_almacen_suelos (negocio_id, articulo_id, created_at desc);
create index if not exists movimientos_almacen_suelos_compra on suelos.movimientos_almacen_suelos (compra) where compra is not null;
alter table suelos.movimientos_almacen_suelos enable row level security;
revoke all on suelos.movimientos_almacen_suelos from public, anon, authenticated;

-- 4) Ayudas
-- Quién compra: el dueño o quien tenga el permiso «comprar_material».
create or replace function privado.puede_comprar_suelos(y suelos.yo_suelos)
returns boolean language sql immutable set search_path = '' as $$
  select privado.puede_suelos(y, array['comprar_material']);
$$;
-- Quién ve precios del almacén: quien compra y quien ve el dinero.
create or replace function privado.ve_precios_almacen_suelos(y suelos.yo_suelos)
returns boolean language sql immutable set search_path = '' as $$
  select privado.puede_suelos(y, array['comprar_material', 'ver_finanzas', 'registrar_dinero']);
$$;
create or replace function privado.almacen_activo_suelos(p_negocio integer)
returns boolean language sql stable security definer set search_path = '' as $$
  select coalesce((select a.almacen from suelos.ajustes_suelos a where a.negocio_id = p_negocio limit 1), false);
$$;
-- La obra es de la empresa y quien entra puede verla (todas, o las que tiene asignadas). Devuelve su nombre.
create or replace function privado.obra_visible_suelos(y suelos.yo_suelos, p_proyecto bigint)
returns text language plpgsql stable security definer set search_path = '' as $$
declare v_nombre text;
begin
  select p.nombre into v_nombre from suelos.proyectos_suelos p
   where p.id = p_proyecto and p.negocio_id = y.negocio_id
     and (privado.puede_suelos(y, array['ver_todos_proyectos']) or y.auth_id = any(p.instaladores_ids) or p.instalador_id = y.auth_id);
  if not found then raise exception 'PROYECTO_NO_VALIDO'; end if;
  return v_nombre;
end $$;
-- Una cantidad para leer: 2 → «2», 2.5 → «2,5».
create or replace function privado.num_texto_suelos(p numeric)
returns text language sql immutable set search_path = '' as $$
  select replace(rtrim(rtrim(to_char(p, 'FM9999999990.999'), '0'), '.'), '.', ',');
$$;
-- Un artículo como lo ve el panel (sin precio para quien no lo debe ver).
create or replace function privado.articulo_json_suelos(a suelos.articulos_suelos, p_precios boolean)
returns jsonb language sql immutable set search_path = '' as $$
  select case when p_precios then to_jsonb(a) - 'negocio_id' else to_jsonb(a) - 'negocio_id' - 'precio' end;
$$;
-- Apunta un movimiento y cambia la cantidad que queda (bloquea el artículo mientras tanto).
create or replace function privado.mover_articulo_suelos(y suelos.yo_suelos, p_articulo bigint, p_tipo text, p_cantidad numeric, p_extra jsonb)
returns suelos.movimientos_almacen_suelos language plpgsql security definer set search_path = '' as $$
declare
  a suelos.articulos_suelos;
  m suelos.movimientos_almacen_suelos;
  v_usu integer; v_nom text;
begin
  select * into a from suelos.articulos_suelos where id = p_articulo and negocio_id = y.negocio_id for update;
  if not found then raise exception 'ARTICULO_NO_VALIDO'; end if;
  update suelos.articulos_suelos set stock = stock + p_cantidad where id = a.id returning * into a;
  select u.id, u.name into v_usu, v_nom from comun.usuarios u where u.auth_id = y.auth_id;
  insert into suelos.movimientos_almacen_suelos
    (negocio_id, articulo_id, tipo, cantidad, stock_despues, importe, fecha, proveedor, compra, gasto_id,
     proyecto_id, proyecto, ticket_url, foto_url, nota, autor_id, autor_nombre)
  values
    (y.negocio_id, a.id, p_tipo, p_cantidad, a.stock, (p_extra->>'importe')::numeric,
     coalesce((p_extra->>'fecha')::date, current_date), nullif(btrim(p_extra->>'proveedor'), ''),
     (p_extra->>'compra')::uuid, (p_extra->>'gasto_id')::bigint,
     (p_extra->>'proyecto_id')::bigint, p_extra->>'proyecto',
     nullif(p_extra->>'ticket_url', ''), nullif(p_extra->>'foto_url', ''), nullif(btrim(p_extra->>'nota'), ''),
     v_usu, v_nom)
  returning * into m;
  return m;
end $$;

-- 5) Lo que ve el panel: si el almacén está encendido, qué puede hacer quien entra y los artículos.
create or replace function public.almacen_suelos()
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare
  y suelos.yo_suelos := privado.yo_suelos();
  v_precios boolean := privado.ve_precios_almacen_suelos(y);
  v_activo boolean := privado.almacen_activo_suelos(y.negocio_id);
begin
  return jsonb_build_object(
    'activo', v_activo,
    'puede_comprar', privado.puede_comprar_suelos(y),
    've_precios', v_precios,
    'articulos', case when v_activo then coalesce((
       select jsonb_agg(privado.articulo_json_suelos(a, v_precios) order by a.orden, lower(a.nombre))
         from suelos.articulos_suelos a where a.negocio_id = y.negocio_id and a.activo), '[]'::jsonb)
      else '[]'::jsonb end);
end $$;

-- 6) Encender o apagar el almacén (quien edita Ajustes). La primera vez crea los 8 artículos de siempre.
create or replace function public.activar_almacen_suelos(p_activo boolean)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare y suelos.yo_suelos := privado.yo_suelos();
begin
  if p_activo is null then raise exception 'DATOS_NO_VALIDOS'; end if;
  if not privado.puede_suelos(y, array['editar_ajustes']) then raise exception 'SIN_PERMISO'; end if;
  update suelos.ajustes_suelos set almacen = p_activo where negocio_id = y.negocio_id;
  if not found then raise exception 'DATOS_NO_VALIDOS'; end if;
  if p_activo and not exists (select 1 from suelos.articulos_suelos where negocio_id = y.negocio_id) then
    insert into suelos.articulos_suelos (negocio_id, nombre, unidad, categoria_gasto, orden)
    select y.negocio_id, x.nombre, x.unidad, x.categoria, x.orden
      from (values ('Pegante', 'cubos', 'Pegante', 1),
                   ('Autonivelante', 'sacos', 'Material', 2),
                   ('Imprimación', 'l', 'Material', 3),
                   ('Manta aislante', 'm²', 'Material', 4),
                   ('Plástico antihumedad', 'm²', 'Material', 5),
                   ('Rodapié', 'ml', 'Material', 6),
                   ('Perfiles / platinas', 'uds', 'Platinas', 7),
                   ('Silicona / masilla', 'uds', 'Masilla', 8)) as x(nombre, unidad, categoria, orden);
  end if;
  return public.almacen_suelos();
end $$;

-- 7) Crear o cambiar un artículo (quien compra). No cambia la cantidad: eso solo con movimientos.
create or replace function public.guardar_articulo_suelos(p_datos jsonb)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  y suelos.yo_suelos := privado.yo_suelos();
  a suelos.articulos_suelos;
  v_id bigint;
begin
  if p_datos is null or jsonb_typeof(p_datos) <> 'object' then raise exception 'DATOS_NO_VALIDOS'; end if;
  if not privado.puede_comprar_suelos(y) then raise exception 'SIN_PERMISO'; end if;
  if not privado.almacen_activo_suelos(y.negocio_id) then raise exception 'ALMACEN_APAGADO'; end if;
  if exists (select 1 from jsonb_object_keys(p_datos) k
              where k not in ('id', 'nombre', 'unidad', 'categoria_gasto', 'minimo', 'foto_url', 'activo', 'orden')) then
    raise exception 'CAMPO_NO_VALIDO';
  end if;
  v_id := (p_datos->>'id')::bigint;
  begin
    if v_id is null then
      insert into suelos.articulos_suelos (negocio_id, nombre, unidad, categoria_gasto, minimo, foto_url, orden)
      values (y.negocio_id, btrim(p_datos->>'nombre'), coalesce(nullif(btrim(p_datos->>'unidad'), ''), 'uds'),
              coalesce(nullif(btrim(p_datos->>'categoria_gasto'), ''), 'Material'), (p_datos->>'minimo')::numeric,
              nullif(p_datos->>'foto_url', ''),
              coalesce((p_datos->>'orden')::integer, (select coalesce(max(orden), 0) + 1 from suelos.articulos_suelos where negocio_id = y.negocio_id)))
      returning * into a;
    else
      update suelos.articulos_suelos t set
        nombre = case when p_datos ? 'nombre' then btrim(p_datos->>'nombre') else t.nombre end,
        unidad = case when p_datos ? 'unidad' then coalesce(nullif(btrim(p_datos->>'unidad'), ''), 'uds') else t.unidad end,
        categoria_gasto = case when p_datos ? 'categoria_gasto' then coalesce(nullif(btrim(p_datos->>'categoria_gasto'), ''), 'Material') else t.categoria_gasto end,
        minimo = case when p_datos ? 'minimo' then (p_datos->>'minimo')::numeric else t.minimo end,
        foto_url = case when p_datos ? 'foto_url' then nullif(p_datos->>'foto_url', '') else t.foto_url end,
        activo = case when p_datos ? 'activo' then coalesce((p_datos->>'activo')::boolean, true) else t.activo end,
        orden = case when p_datos ? 'orden' then coalesce((p_datos->>'orden')::integer, t.orden) else t.orden end
      where t.id = v_id and t.negocio_id = y.negocio_id
      returning * into a;
      if not found then raise exception 'ARTICULO_NO_VALIDO'; end if;
    end if;
  exception
    when unique_violation then raise exception 'YA_EXISTE';
    when check_violation or not_null_violation or invalid_text_representation then raise exception 'DATOS_NO_VALIDOS';
  end;
  return privado.articulo_json_suelos(a, true);
end $$;

-- 8) Una compra (quien compra): suma al almacén, apunta un gasto por artículo y guarda ticket y fotos.
--    p_datos = { fecha, proveedor, ticket_url, proyecto_id (si va directa a una obra), nota,
--                lineas: [ { articulo_id, cantidad, importe, foto_url } ] }
--    Si va directa a una obra: el gasto es de esa obra y el material sale a la obra en el mismo momento.
create or replace function public.compra_almacen_suelos(p_datos jsonb)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  y suelos.yo_suelos := privado.yo_suelos();
  v_compra uuid := gen_random_uuid();
  v_fecha date;
  v_proveedor text;
  v_ticket text;
  v_obra bigint;
  v_obra_nombre text;
  v_nota text;
  l jsonb;
  a suelos.articulos_suelos;
  v_cant numeric; v_importe numeric; v_foto text;
  v_gasto bigint;
  v_extra jsonb;
  v_n integer := 0;
  v_total numeric := 0;
begin
  if p_datos is null or jsonb_typeof(p_datos) <> 'object' or jsonb_typeof(p_datos->'lineas') <> 'array' then raise exception 'DATOS_NO_VALIDOS'; end if;
  if not privado.puede_comprar_suelos(y) then raise exception 'SIN_PERMISO'; end if;
  if not privado.almacen_activo_suelos(y.negocio_id) then raise exception 'ALMACEN_APAGADO'; end if;
  if jsonb_array_length(p_datos->'lineas') not between 1 and 30 then raise exception 'DATOS_NO_VALIDOS'; end if;
  begin
    v_fecha := coalesce((p_datos->>'fecha')::date, current_date);
  exception when others then raise exception 'DATOS_NO_VALIDOS';
  end;
  if v_fecha > current_date + 1 then raise exception 'DATOS_NO_VALIDOS'; end if;
  v_proveedor := left(nullif(btrim(p_datos->>'proveedor'), ''), 80);
  v_ticket := nullif(p_datos->>'ticket_url', '');
  if v_ticket is not null and v_ticket !~ '^https://' then raise exception 'DATOS_NO_VALIDOS'; end if;
  v_nota := left(nullif(btrim(p_datos->>'nota'), ''), 300);
  v_obra := (p_datos->>'proyecto_id')::bigint;
  if v_obra is not null then v_obra_nombre := privado.obra_visible_suelos(y, v_obra); end if;

  for l in select * from jsonb_array_elements(p_datos->'lineas') loop
    begin
      v_cant := (l->>'cantidad')::numeric;
      v_importe := coalesce((l->>'importe')::numeric, 0);
    exception when others then raise exception 'DATOS_NO_VALIDOS';
    end;
    v_foto := nullif(l->>'foto_url', '');
    if v_cant is null or v_cant <= 0 or v_cant > 1000000 or v_importe < 0 or v_importe > 1000000 then raise exception 'DATOS_NO_VALIDOS'; end if;
    if v_foto is not null and v_foto !~ '^https://' then raise exception 'DATOS_NO_VALIDOS'; end if;
    select * into a from suelos.articulos_suelos where id = (l->>'articulo_id')::bigint and negocio_id = y.negocio_id and activo for update;
    if not found then raise exception 'ARTICULO_NO_VALIDO'; end if;

    -- El gasto: cuenta en Finanzas de la empresa (y en la obra si va directa a una)
    insert into suelos.gastos_suelos (negocio_id, proyecto_id, concepto, categoria, importe, fecha)
    values (y.negocio_id, v_obra,
            left('🏬 ' || a.nombre || ' · ' || privado.num_texto_suelos(v_cant) || ' ' || a.unidad
                 || coalesce(' · ' || v_proveedor, ''), 200),
            a.categoria_gasto, v_importe, v_fecha)
    returning id into v_gasto;

    v_extra := jsonb_build_object('importe', v_importe, 'fecha', v_fecha, 'proveedor', v_proveedor, 'compra', v_compra,
                                  'gasto_id', v_gasto, 'ticket_url', v_ticket, 'foto_url', v_foto, 'nota', v_nota);
    perform privado.mover_articulo_suelos(y, a.id, 'compra', v_cant, v_extra);
    update suelos.articulos_suelos set
      precio = case when v_importe > 0 then round(v_importe / v_cant, 4) else precio end,
      foto_url = coalesce(v_foto, foto_url)
     where id = a.id;
    if v_obra is not null then
      perform privado.mover_articulo_suelos(y, a.id, 'salida', -v_cant,
        jsonb_build_object('fecha', v_fecha, 'compra', v_compra, 'proyecto_id', v_obra, 'proyecto', v_obra_nombre,
                           'nota', 'Compra directa para la obra'));
    end if;
    v_n := v_n + 1;
    v_total := v_total + v_importe;
  end loop;

  if v_obra is not null then
    insert into suelos.proyecto_historial_suelos (negocio_id, proyecto_id, tipo, concepto)
    values (y.negocio_id, v_obra, 'material', left('🏬 Compra para la obra: ' || v_n || ' artículo' || case when v_n = 1 then '' else 's' end
            || coalesce(' en ' || v_proveedor, ''), 300));
  end if;
  return jsonb_build_object('compra', v_compra, 'lineas', v_n, 'total', v_total);
end $$;

-- 9) Sacar material a una obra o devolver lo que sobró (cualquiera que vea esa obra).
create or replace function public.mover_almacen_suelos(p_articulo bigint, p_tipo text, p_cantidad numeric, p_proyecto bigint, p_nota text default null)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  y suelos.yo_suelos := privado.yo_suelos();
  v_nombre text;
  m suelos.movimientos_almacen_suelos;
  a suelos.articulos_suelos;
begin
  if p_tipo not in ('salida', 'devolucion') or p_cantidad is null or p_cantidad <= 0 or p_cantidad > 1000000 or p_proyecto is null then
    raise exception 'DATOS_NO_VALIDOS';
  end if;
  if not privado.almacen_activo_suelos(y.negocio_id) then raise exception 'ALMACEN_APAGADO'; end if;
  v_nombre := privado.obra_visible_suelos(y, p_proyecto);
  m := privado.mover_articulo_suelos(y, p_articulo, p_tipo, case when p_tipo = 'salida' then -p_cantidad else p_cantidad end,
         jsonb_build_object('proyecto_id', p_proyecto, 'proyecto', v_nombre, 'nota', left(p_nota, 300)));
  select * into a from suelos.articulos_suelos where id = m.articulo_id;
  insert into suelos.proyecto_historial_suelos (negocio_id, proyecto_id, tipo, concepto)
  values (y.negocio_id, p_proyecto, 'material',
          left(case when p_tipo = 'salida' then '🏬 Sale del almacén: ' else '🏬 Vuelve al almacén: ' end || a.nombre || ' · '
               || privado.num_texto_suelos(p_cantidad) || ' ' || a.unidad, 300));
  return jsonb_build_object('articulo', privado.articulo_json_suelos(a, privado.ve_precios_almacen_suelos(y)), 'movimiento', to_jsonb(m) - 'negocio_id' - 'importe');
end $$;

-- 10) Recuento: lo que hay de verdad en el almacén (quien compra). Apunta la diferencia.
create or replace function public.recuento_almacen_suelos(p_articulo bigint, p_hay numeric, p_nota text default null)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  y suelos.yo_suelos := privado.yo_suelos();
  a suelos.articulos_suelos;
begin
  if p_hay is null or p_hay < 0 or p_hay > 1000000 then raise exception 'DATOS_NO_VALIDOS'; end if;
  if not privado.puede_comprar_suelos(y) then raise exception 'SIN_PERMISO'; end if;
  if not privado.almacen_activo_suelos(y.negocio_id) then raise exception 'ALMACEN_APAGADO'; end if;
  select * into a from suelos.articulos_suelos where id = p_articulo and negocio_id = y.negocio_id;
  if not found then raise exception 'ARTICULO_NO_VALIDO'; end if;
  perform privado.mover_articulo_suelos(y, a.id, 'recuento', p_hay - a.stock, jsonb_build_object('nota', left(p_nota, 300)));
  select * into a from suelos.articulos_suelos where id = p_articulo;
  return privado.articulo_json_suelos(a, true);
end $$;

-- 11) Historial de un artículo (o de todo el almacén). Sin importes para quien no ve precios.
--     El instalador solo ve los movimientos de sus obras y los que no son de ninguna obra.
create or replace function public.movimientos_almacen_suelos(p_articulo bigint default null, p_limite integer default 60)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare
  y suelos.yo_suelos := privado.yo_suelos();
  v_precios boolean := privado.ve_precios_almacen_suelos(y);
  v_todos boolean := privado.puede_suelos(y, array['ver_todos_proyectos']);
begin
  return coalesce((
    select jsonb_agg(x.j order by x.created_at desc, x.id desc) from (
      select m.id, m.created_at,
             (case when v_precios then to_jsonb(m) else to_jsonb(m) - 'importe' - 'gasto_id' end) - 'negocio_id'
               || jsonb_build_object('articulo', a.nombre, 'unidad', a.unidad) as j
        from suelos.movimientos_almacen_suelos m
        join suelos.articulos_suelos a on a.id = m.articulo_id
       where m.negocio_id = y.negocio_id
         and (p_articulo is null or m.articulo_id = p_articulo)
         and (v_todos or m.proyecto_id is null or exists (
               select 1 from suelos.proyectos_suelos p where p.id = m.proyecto_id
                  and (y.auth_id = any(p.instaladores_ids) or p.instalador_id = y.auth_id)))
       order by m.created_at desc, m.id desc
       limit least(greatest(coalesce(p_limite, 60), 1), 200)) x), '[]'::jsonb);
end $$;

-- 12) Si se borra en Finanzas el gasto de una compra, la compra se anula sola: el almacén quita lo que
--     entró (si fue directa a una obra, lo que entró ya había salido: la cantidad no cambia) y queda
--     apuntado «Compra anulada» en el historial del artículo. Va antes del borrado (el gasto aún existe).
create or replace function privado.anular_compra_gasto_suelos()
returns trigger language plpgsql security definer set search_path = '' as $$
declare
  m suelos.movimientos_almacen_suelos;
  a suelos.articulos_suelos;
  v_salio numeric;
  v_cambio numeric;
  v_usu integer; v_nom text;
begin
  select u.id, u.name into v_usu, v_nom from comun.usuarios u where u.auth_id = auth.uid();
  for m in select * from suelos.movimientos_almacen_suelos
            where gasto_id = old.id and negocio_id = old.negocio_id and tipo = 'compra' loop
    select coalesce(sum(-s.cantidad), 0) into v_salio from suelos.movimientos_almacen_suelos s
     where s.compra = m.compra and s.articulo_id = m.articulo_id and s.tipo = 'salida' and s.negocio_id = m.negocio_id;
    v_cambio := -m.cantidad + least(v_salio, m.cantidad);
    update suelos.articulos_suelos set stock = stock + v_cambio where id = m.articulo_id returning * into a;
    insert into suelos.movimientos_almacen_suelos
      (negocio_id, articulo_id, tipo, cantidad, stock_despues, importe, fecha, proveedor, compra,
       proyecto_id, proyecto, nota, autor_id, autor_nombre)
    values
      (m.negocio_id, m.articulo_id, 'anulacion', v_cambio, a.stock, m.importe, current_date, m.proveedor, m.compra,
       m.proyecto_id, m.proyecto, 'Se borró su gasto en Finanzas', v_usu, v_nom);
  end loop;
  return old;
end $$;
do $$ begin
  if not exists (select 1 from pg_trigger where tgname = 'gasto_compra_anulada' and tgrelid = 'suelos.gastos_suelos'::regclass) then
    create trigger gasto_compra_anulada before delete on suelos.gastos_suelos
      for each row execute function privado.anular_compra_gasto_suelos();
  end if;
end $$;

-- Permisos: solo la web con sesión; las ayudas, nadie de fuera.
revoke all on function privado.puede_comprar_suelos(suelos.yo_suelos) from public, anon, authenticated;
revoke all on function privado.ve_precios_almacen_suelos(suelos.yo_suelos) from public, anon, authenticated;
revoke all on function privado.almacen_activo_suelos(integer) from public, anon, authenticated;
revoke all on function privado.obra_visible_suelos(suelos.yo_suelos, bigint) from public, anon, authenticated;
revoke all on function privado.num_texto_suelos(numeric) from public, anon, authenticated;
revoke all on function privado.articulo_json_suelos(suelos.articulos_suelos, boolean) from public, anon, authenticated;
revoke all on function privado.mover_articulo_suelos(suelos.yo_suelos, bigint, text, numeric, jsonb) from public, anon, authenticated;
revoke all on function privado.anular_compra_gasto_suelos() from public, anon, authenticated;
revoke all on function public.almacen_suelos() from public, anon;
revoke all on function public.activar_almacen_suelos(boolean) from public, anon;
revoke all on function public.guardar_articulo_suelos(jsonb) from public, anon;
revoke all on function public.compra_almacen_suelos(jsonb) from public, anon;
revoke all on function public.mover_almacen_suelos(bigint, text, numeric, bigint, text) from public, anon;
revoke all on function public.recuento_almacen_suelos(bigint, numeric, text) from public, anon;
revoke all on function public.movimientos_almacen_suelos(bigint, integer) from public, anon;
grant execute on function public.almacen_suelos() to authenticated;
grant execute on function public.activar_almacen_suelos(boolean) to authenticated;
grant execute on function public.guardar_articulo_suelos(jsonb) to authenticated;
grant execute on function public.compra_almacen_suelos(jsonb) to authenticated;
grant execute on function public.mover_almacen_suelos(bigint, text, numeric, bigint, text) to authenticated;
grant execute on function public.recuento_almacen_suelos(bigint, numeric, text) to authenticated;
grant execute on function public.movimientos_almacen_suelos(bigint, integer) to authenticated;

commit;

-- SueloPro v1.16 · Ganancia real de cada obra (almacén, segunda entrega).
-- El material que sale del almacén a una obra cuenta como coste de esa obra, a su precio.
-- Las compras «directo a la obra» ya son gasto de la obra: no se cuentan otra vez.
-- Solo añade cosas (una columna, un disparador y una función nueva) y rehace dos funciones con la
-- misma firma para que el instalador no vea el precio nuevo: la web anterior sigue funcionando igual.
-- Se aplica con el «aplícalo» de Carlos. Sin DELETE ni DROP.

begin;

-- 1) El precio por unidad con que salió (o volvió) cada material. Se guarda al moverlo:
--    si mañana el precio de compra cambia, lo que ya salió a una obra no cambia.
alter table suelos.movimientos_almacen_suelos add column if not exists coste_unitario numeric
  check (coste_unitario is null or coste_unitario >= 0);

create or replace function privado.coste_movimiento_suelos()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if new.tipo in ('salida', 'devolucion') and new.compra is null and new.coste_unitario is null then
    -- Lo que vuelve de una obra, al precio con que salió a esa obra (la última vez).
    if new.tipo = 'devolucion' then
      select m.coste_unitario into new.coste_unitario from suelos.movimientos_almacen_suelos m
       where m.articulo_id = new.articulo_id and m.proyecto_id = new.proyecto_id and m.tipo = 'salida'
         and m.compra is null and m.coste_unitario is not null
       order by m.created_at desc, m.id desc limit 1;
    end if;
    if new.coste_unitario is null then
      select a.precio into new.coste_unitario from suelos.articulos_suelos a where a.id = new.articulo_id;
    end if;
  end if;
  return new;
end $$;
revoke all on function privado.coste_movimiento_suelos() from public, anon, authenticated;

do $$
begin
  if not exists (select 1 from pg_trigger where tgname = 'movimiento_con_coste'
                  and tgrelid = 'suelos.movimientos_almacen_suelos'::regclass) then
    create trigger movimiento_con_coste before insert on suelos.movimientos_almacen_suelos
      for each row execute function privado.coste_movimiento_suelos();
  end if;
end $$;

-- 2) Sacar o devolver material: igual que antes, sin enseñar el precio con que salió.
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
  return jsonb_build_object('articulo', privado.articulo_json_suelos(a, privado.ve_precios_almacen_suelos(y)),
                            'movimiento', to_jsonb(m) - 'negocio_id' - 'importe' - 'coste_unitario');
end $$;

-- 3) Historial del almacén: igual que antes; el precio con que salió solo para quien ve precios.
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
             (case when v_precios then to_jsonb(m) else to_jsonb(m) - 'importe' - 'gasto_id' - 'coste_unitario' end) - 'negocio_id'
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

-- 4) Material del almacén que se llevó cada obra (o una sola), con su coste. Solo quien ve el dinero.
--    cantidad: lo que se llevó la obra (+ sale, - vuelve). coste: cantidad × precio con que salió.
--    Si salió antes de guardar el precio (o el artículo no tenía precio), se usa el de hoy y va con «aprox».
--    Sin las compras directas a la obra: esas ya son gasto de la obra.
create or replace function public.coste_almacen_obras_suelos(p_proyecto bigint default null)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare
  y suelos.yo_suelos := privado.yo_suelos();
begin
  if not privado.puede_suelos(y, array['ver_finanzas', 'registrar_dinero']) then raise exception 'SIN_PERMISO'; end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object(
             'id', x.id, 'proyecto_id', x.proyecto_id, 'proyecto', x.proyecto, 'tipo', x.tipo,
             'articulo', x.articulo, 'unidad', x.unidad, 'cantidad', x.cantidad,
             'coste_unitario', x.precio, 'aprox', x.aprox,
             'coste', case when x.precio is null then null else round(x.cantidad * x.precio, 2) end,
             'fecha', x.fecha, 'created_at', x.created_at, 'autor_nombre', x.autor_nombre)
           order by x.created_at desc, x.id desc)
      from (
        select m.id, m.proyecto_id, coalesce(p.nombre, m.proyecto) as proyecto, m.tipo, a.nombre as articulo, a.unidad,
               -m.cantidad as cantidad, coalesce(m.coste_unitario, a.precio) as precio,
               (m.coste_unitario is null) as aprox, m.fecha, m.created_at, m.autor_nombre
          from suelos.movimientos_almacen_suelos m
          join suelos.articulos_suelos a on a.id = m.articulo_id
          left join suelos.proyectos_suelos p on p.id = m.proyecto_id and p.negocio_id = m.negocio_id
         where m.negocio_id = y.negocio_id
           and m.proyecto_id is not null
           and m.tipo in ('salida', 'devolucion')
           and m.compra is null
           and (p_proyecto is null or m.proyecto_id = p_proyecto)
         limit 5000) x), '[]'::jsonb);
end $$;
revoke all on function public.coste_almacen_obras_suelos(bigint) from public, anon;
grant execute on function public.coste_almacen_obras_suelos(bigint) to authenticated;

commit;

-- SueloPro v1.17 · «Poner precio» a un artículo del almacén desde la obra (Dinero).
-- Si un material salió a una obra sin precio, su coste contaba como 0. Ahora se le pone precio a mano
-- y lo que ya salió sin precio pasa a contar con él.
-- Solo añade una función y rehace otra con la misma firma (devuelve además el número del artículo):
-- la web anterior sigue funcionando igual. Se aplica con el «aplícalo» de Carlos. Sin DELETE ni DROP.

begin;

-- 1) Poner el precio por unidad de un artículo (quien ve precios del almacén: el dueño, quien compra
--    y quien ve el dinero). Lo que salió a obras sin precio se queda con este precio.
create or replace function public.precio_articulo_suelos(p_articulo bigint, p_precio numeric)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  y suelos.yo_suelos := privado.yo_suelos();
  a suelos.articulos_suelos;
  v_n integer;
begin
  if p_precio is null or p_precio < 0 or p_precio > 1000000 then raise exception 'DATOS_NO_VALIDOS'; end if;
  if not privado.ve_precios_almacen_suelos(y) then raise exception 'SIN_PERMISO'; end if;
  if not privado.almacen_activo_suelos(y.negocio_id) then raise exception 'ALMACEN_APAGADO'; end if;
  update suelos.articulos_suelos set precio = round(p_precio, 4)
   where id = p_articulo and negocio_id = y.negocio_id
  returning * into a;
  if not found then raise exception 'ARTICULO_NO_VALIDO'; end if;
  update suelos.movimientos_almacen_suelos m set coste_unitario = a.precio
   where m.articulo_id = a.id and m.negocio_id = y.negocio_id
     and m.tipo in ('salida', 'devolucion') and m.compra is null and m.coste_unitario is null;
  get diagnostics v_n = row_count;
  return jsonb_build_object('articulo', privado.articulo_json_suelos(a, true), 'movimientos', v_n);
end $$;
revoke all on function public.precio_articulo_suelos(bigint, numeric) from public, anon;
grant execute on function public.precio_articulo_suelos(bigint, numeric) to authenticated;

-- 2) Material de cada obra: igual que en la v1.16, con el número del artículo (para «Poner precio»).
create or replace function public.coste_almacen_obras_suelos(p_proyecto bigint default null)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare
  y suelos.yo_suelos := privado.yo_suelos();
begin
  if not privado.puede_suelos(y, array['ver_finanzas', 'registrar_dinero']) then raise exception 'SIN_PERMISO'; end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object(
             'id', x.id, 'proyecto_id', x.proyecto_id, 'proyecto', x.proyecto, 'tipo', x.tipo,
             'articulo_id', x.articulo_id, 'articulo', x.articulo, 'unidad', x.unidad, 'cantidad', x.cantidad,
             'coste_unitario', x.precio, 'aprox', x.aprox,
             'coste', case when x.precio is null then null else round(x.cantidad * x.precio, 2) end,
             'fecha', x.fecha, 'created_at', x.created_at, 'autor_nombre', x.autor_nombre)
           order by x.created_at desc, x.id desc)
      from (
        select m.id, m.proyecto_id, coalesce(p.nombre, m.proyecto) as proyecto, m.tipo, m.articulo_id, a.nombre as articulo, a.unidad,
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

commit;

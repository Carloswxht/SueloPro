-- SueloPro v1.28 · «↩️ Devolver sobrante» desde la obra (Carlos, 8 dic).
-- En la ficha de la obra (pestaña Material) se ve lo que se llevó del almacén y, de una vez, se devuelve
-- lo que sobró de varios artículos, con una foto opcional como prueba. Al terminar la obra, «Ahora toca»
-- pregunta si sobró material (o «No sobró nada»).
-- Solo añade dos funciones nuevas (no cambia tablas ni funciones que ya existen): la web anterior sigue igual.
-- La foto va en movimientos_almacen_suelos.foto_url (columna que ya existe), así sale también en el
-- historial de cada artículo. Lo que vuelve baja el coste de la obra como siempre (disparador movimiento_con_coste).
-- Quién puede: cualquiera que vea esa obra (como «Devolver sobrante» del artículo). Sin precios.
-- Se aplica con el «aplícalo» de Carlos. Sin DELETE ni DROP. Se puede aplicar dos veces.

begin;

-- Lo que hay de un artículo en una obra (salió − volvió). No cuenta las compras directas anuladas.
create or replace function privado.en_obra_articulo_suelos(p_negocio integer, p_proyecto bigint, p_articulo bigint)
returns numeric language sql stable security definer set search_path = '' as $$
  select coalesce(sum(-m.cantidad), 0)   -- salida: cantidad negativa (suma); devolución: positiva (resta)
    from suelos.movimientos_almacen_suelos m
   where m.negocio_id = p_negocio and m.proyecto_id = p_proyecto and m.articulo_id = p_articulo
     and m.tipo in ('salida', 'devolucion')
     and not (m.compra is not null and exists (
           select 1 from suelos.movimientos_almacen_suelos z
            where z.compra = m.compra and z.articulo_id = m.articulo_id and z.tipo = 'anulacion'));
$$;
revoke all on function privado.en_obra_articulo_suelos(integer, bigint, bigint) from public, anon, authenticated;

-- 1) Lo que se llevó la obra del almacén, por artículo (sin precios).
--    { activo, articulos: [{ articulo_id, articulo, unidad, foto_url, salio, volvio, en_obra }],
--      ultima_salida, revisado }  · revisado = la última devolución (o «No sobró nada») después de la última salida.
create or replace function public.material_obra_suelos(p_proyecto bigint)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare
  y suelos.yo_suelos := privado.yo_suelos();
  v_salida timestamptz;
  v_revision timestamptz;
begin
  if not privado.almacen_activo_suelos(y.negocio_id) then
    return jsonb_build_object('activo', false, 'articulos', '[]'::jsonb);
  end if;
  perform privado.obra_visible_suelos(y, p_proyecto);
  select max(m.created_at) filter (where m.tipo = 'salida'), max(m.created_at) filter (where m.tipo = 'devolucion')
    into v_salida, v_revision
    from suelos.movimientos_almacen_suelos m
   where m.negocio_id = y.negocio_id and m.proyecto_id = p_proyecto;
  v_revision := greatest(v_revision, (select max(h.created_at) from suelos.proyecto_historial_suelos h
                 where h.negocio_id = y.negocio_id and h.proyecto_id = p_proyecto and h.tipo = 'material'
                   and h.concepto like '↩️ No sobró material%'));
  return jsonb_build_object(
    'activo', true,
    'ultima_salida', v_salida,
    'revisado', v_salida is null or (v_revision is not null and v_revision >= v_salida),
    'articulos', coalesce((
      select jsonb_agg(jsonb_build_object('articulo_id', x.id, 'articulo', x.nombre, 'unidad', x.unidad,
               'foto_url', x.foto_url, 'salio', x.salio, 'volvio', x.volvio, 'en_obra', x.salio - x.volvio)
             order by x.orden, lower(x.nombre))
        from (select a.id, a.nombre, a.unidad, a.foto_url, a.orden,
                     coalesce(sum(-m.cantidad) filter (where m.tipo = 'salida'), 0) as salio,
                     coalesce(sum(m.cantidad) filter (where m.tipo = 'devolucion'), 0) as volvio
                from suelos.movimientos_almacen_suelos m
                join suelos.articulos_suelos a on a.id = m.articulo_id
               where m.negocio_id = y.negocio_id and m.proyecto_id = p_proyecto
                 and m.tipo in ('salida', 'devolucion')
                 and not (m.compra is not null and exists (
                       select 1 from suelos.movimientos_almacen_suelos z
                        where z.compra = m.compra and z.articulo_id = m.articulo_id and z.tipo = 'anulacion'))
               group by a.id) x
       where x.salio <> 0 or x.volvio <> 0), '[]'::jsonb));
end $$;
revoke all on function public.material_obra_suelos(bigint) from public, anon;
grant execute on function public.material_obra_suelos(bigint) to authenticated;

-- 2) Devolver de una vez lo que sobró de una obra. p_lineas = [{ articulo_id, cantidad }] (0 a 30 líneas).
--    Sin líneas = «No sobró nada» (queda apuntado en el historial de la obra y «Ahora toca» deja de preguntar).
--    No deja devolver más de lo que hay en la obra (DEVUELVE_DE_MAS). La foto (https) va en cada movimiento.
create or replace function public.devolver_obra_suelos(p_proyecto bigint, p_lineas jsonb, p_foto text default null, p_nota text default null)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  y suelos.yo_suelos := privado.yo_suelos();
  v_nombre text;
  v_foto text := nullif(btrim(p_foto), '');
  v_nota text := left(nullif(btrim(p_nota), ''), 300);
  l jsonb;
  a suelos.articulos_suelos;
  v_cant numeric;
  v_partes text[] := '{}';
begin
  if p_proyecto is null or p_lineas is null or jsonb_typeof(p_lineas) <> 'array' or jsonb_array_length(p_lineas) > 30 then
    raise exception 'DATOS_NO_VALIDOS';
  end if;
  if v_foto is not null and v_foto !~ '^https://' then raise exception 'DATOS_NO_VALIDOS'; end if;
  if not privado.almacen_activo_suelos(y.negocio_id) then raise exception 'ALMACEN_APAGADO'; end if;
  v_nombre := privado.obra_visible_suelos(y, p_proyecto);

  for l in select * from jsonb_array_elements(p_lineas) loop
    begin
      v_cant := (l->>'cantidad')::numeric;
    exception when others then raise exception 'DATOS_NO_VALIDOS';
    end;
    if v_cant is null or v_cant <= 0 or v_cant > 1000000 then raise exception 'DATOS_NO_VALIDOS'; end if;
    select * into a from suelos.articulos_suelos
     where id = (l->>'articulo_id')::bigint and negocio_id = y.negocio_id;
    if not found then raise exception 'ARTICULO_NO_VALIDO'; end if;
    if v_cant > privado.en_obra_articulo_suelos(y.negocio_id, p_proyecto, a.id) + 0.0001 then
      raise exception 'DEVUELVE_DE_MAS';
    end if;
    perform privado.mover_articulo_suelos(y, a.id, 'devolucion', v_cant,
      jsonb_build_object('proyecto_id', p_proyecto, 'proyecto', v_nombre, 'foto_url', v_foto,
                         'nota', coalesce(v_nota, 'Sobrante de la obra')));
    v_partes := v_partes || (a.nombre || ' · ' || privado.num_texto_suelos(v_cant) || ' ' || a.unidad);
  end loop;

  insert into suelos.proyecto_historial_suelos (negocio_id, proyecto_id, tipo, concepto)
  values (y.negocio_id, p_proyecto, 'material',
          left(case when cardinality(v_partes) = 0 then '↩️ No sobró material del almacén'
                    else '↩️ Vuelve al almacén: ' || array_to_string(v_partes, ', ') || case when v_foto is not null then ' (con foto)' else '' end
               end, 300));
  return public.material_obra_suelos(p_proyecto);
end $$;
revoke all on function public.devolver_obra_suelos(bigint, jsonb, text, text) from public, anon;
grant execute on function public.devolver_obra_suelos(bigint, jsonb, text, text) to authenticated;

commit;

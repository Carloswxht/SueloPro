-- SueloPro v1.31 · «📦 Material de la obra» y el instalador compra lo que necesita (Carlos, 8 dic).
-- 1) «🧾 Compré material» desde la obra: quien ve esa obra (el instalador también) apunta una compra para ella
--    (foto del ticket, «✨ Leer ticket» si la empresa lo tiene encendido). La compra suma al almacén y sale a la
--    obra en el mismo momento (como «Directo a la obra»), y su gasto queda en la obra.
--    Comprar para el almacén (sin obra) sigue siendo solo de quien tiene «comprar_material».
-- 2) Una línea de compra puede crear un artículo nuevo («＋ Crear artículo»): { nuevo: { nombre, unidad, categoria } }.
--    Si ya hay uno con ese nombre, se usa ese (y se vuelve a activar si estaba quitado).
-- 3) «✨ Leer ticket» también para quien ve alguna obra aceptada o en obra (mismos topes: 30 al día y 300 al mes).
-- 4) material_de_obra_suelos(p_proyecto): todo el material que llegó a la obra, sin precios:
--    por artículo, lo que salió del almacén, lo comprado para la obra, lo que volvió y lo que queda;
--    y las compras para la obra (fecha, tienda, ticket, quién y sus líneas).
-- Mismas firmas: la web anterior sigue igual. Se aplica con el «aplícalo» de Carlos. Sin DELETE ni DROP.
-- Se puede aplicar dos veces.

begin;

-- 1) y 2) Compra: para una obra visible, sin «comprar_material»; líneas con artículo nuevo.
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
  v_art bigint;
  v_nnom text; v_nuni text; v_ncat text;
  v_gasto bigint;
  v_extra jsonb;
  v_n integer := 0;
  v_total numeric := 0;
begin
  if p_datos is null or jsonb_typeof(p_datos) <> 'object' or jsonb_typeof(p_datos->'lineas') <> 'array' then raise exception 'DATOS_NO_VALIDOS'; end if;
  begin
    v_obra := (p_datos->>'proyecto_id')::bigint;
  exception when others then raise exception 'DATOS_NO_VALIDOS';
  end;
  -- Sin obra (al almacén): solo quien compra material. Para una obra: quien la ve (se comprueba abajo).
  if v_obra is null and not privado.puede_comprar_suelos(y) then raise exception 'SIN_PERMISO'; end if;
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
  if v_obra is not null then v_obra_nombre := privado.obra_visible_suelos(y, v_obra); end if;

  for l in select * from jsonb_array_elements(p_datos->'lineas') loop
    if jsonb_typeof(l) <> 'object' then raise exception 'DATOS_NO_VALIDOS'; end if;
    begin
      v_cant := (l->>'cantidad')::numeric;
      v_importe := coalesce((l->>'importe')::numeric, 0);
      v_art := (l->>'articulo_id')::bigint;
    exception when others then raise exception 'DATOS_NO_VALIDOS';
    end;
    v_foto := nullif(l->>'foto_url', '');
    if v_cant is null or v_cant <= 0 or v_cant > 1000000 or v_importe < 0 or v_importe > 1000000 then raise exception 'DATOS_NO_VALIDOS'; end if;
    if v_foto is not null and v_foto !~ '^https://' then raise exception 'DATOS_NO_VALIDOS'; end if;

    if v_art is null then
      -- Artículo nuevo: { nuevo: { nombre, unidad, categoria } }
      if coalesce(jsonb_typeof(l->'nuevo'), '') <> 'object' then raise exception 'ARTICULO_NO_VALIDO'; end if;
      v_nnom := left(regexp_replace(btrim(coalesce(l->'nuevo'->>'nombre', '')), '\s+', ' ', 'g'), 60);
      v_nuni := left(coalesce(nullif(btrim(l->'nuevo'->>'unidad'), ''), 'uds'), 12);
      v_ncat := btrim(coalesce(l->'nuevo'->>'categoria', ''));
      if v_ncat not in ('Material', 'Pegante', 'Platinas', 'Masilla') then v_ncat := 'Material'; end if;
      if length(v_nnom) < 1 then raise exception 'DATOS_NO_VALIDOS'; end if;
      select x.id into v_art from suelos.articulos_suelos x
       where x.negocio_id = y.negocio_id and lower(btrim(x.nombre)) = lower(v_nnom);
      if v_art is null then
        insert into suelos.articulos_suelos (negocio_id, nombre, unidad, categoria_gasto, orden)
        values (y.negocio_id, v_nnom, v_nuni, v_ncat,
                coalesce((select max(x.orden) + 1 from suelos.articulos_suelos x where x.negocio_id = y.negocio_id), 0))
        returning id into v_art;
      else
        update suelos.articulos_suelos set activo = true where id = v_art and not activo;
      end if;
    end if;

    select * into a from suelos.articulos_suelos where id = v_art and negocio_id = y.negocio_id and activo for update;
    if not found then raise exception 'ARTICULO_NO_VALIDO'; end if;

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
                           'proveedor', v_proveedor, 'ticket_url', v_ticket,
                           'nota', 'Compra directa para la obra'));
    end if;
    v_n := v_n + 1;
    v_total := v_total + v_importe;
  end loop;

  if v_obra is not null then
    insert into suelos.proyecto_historial_suelos (negocio_id, proyecto_id, tipo, concepto)
    values (y.negocio_id, v_obra, 'material', left('🧾 Compra para la obra: ' || v_n || ' artículo' || case when v_n = 1 then '' else 's' end
            || coalesce(' en ' || v_proveedor, ''), 300));
  end if;
  return jsonb_build_object('compra', v_compra, 'lineas', v_n, 'total', v_total);
end $$;
revoke all on function public.compra_almacen_suelos(jsonb) from public, anon;
grant execute on function public.compra_almacen_suelos(jsonb) to authenticated;

-- 3) «✨ Leer ticket»: quien compra material o quien ve alguna obra aceptada o en obra.
create or replace function public.leer_ticket_permiso_suelos()
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  y suelos.yo_suelos := privado.yo_suelos();
  v_id bigint;
begin
  if not exists (select 1 from suelos.ajustes_suelos a
                  where a.negocio_id = y.negocio_id and a.leer_tickets and a.almacen) then
    raise exception 'OPCION_APAGADA';
  end if;
  if not privado.puede_comprar_suelos(y)
     and not exists (select 1 from suelos.proyectos_suelos p
                      where p.negocio_id = y.negocio_id and p.estado in ('aceptado', 'en_proceso')
                        and (privado.puede_suelos(y, array['ver_todos_proyectos'])
                             or y.auth_id = any(p.instaladores_ids) or p.instalador_id = y.auth_id)) then
    raise exception 'SIN_PERMISO';
  end if;
  if (select count(*) from suelos.lecturas_ticket_suelos l
       where l.negocio_id = y.negocio_id and l.created_at > now() - interval '1 day') >= 30
     or (select count(*) from suelos.lecturas_ticket_suelos l
       where l.negocio_id = y.negocio_id and l.created_at > now() - interval '31 days') >= 300 then
    raise exception 'DEMASIADAS_LECTURAS';
  end if;
  insert into suelos.lecturas_ticket_suelos (negocio_id, usuario_id)
  values (y.negocio_id, y.usuario_id) returning id into v_id;
  return jsonb_build_object('lectura', v_id);
end $$;
revoke all on function public.leer_ticket_permiso_suelos() from public, anon;
grant execute on function public.leer_ticket_permiso_suelos() to authenticated;

-- 4) Todo el material que llegó a la obra (sin precios).
--    { activo, articulos: [{ articulo_id, articulo, unidad, foto_url, del_almacen, comprado, volvio, en_obra }],
--      compras: [{ compra, fecha, proveedor, ticket_url, autor, lineas: [{ articulo, cantidad, unidad, foto_url }] }] }
--    No cuenta las compras anuladas.
create or replace function public.material_de_obra_suelos(p_proyecto bigint)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare
  y suelos.yo_suelos := privado.yo_suelos();
begin
  perform privado.obra_visible_suelos(y, p_proyecto);
  if not privado.almacen_activo_suelos(y.negocio_id) then
    return jsonb_build_object('activo', false, 'articulos', '[]'::jsonb, 'compras', '[]'::jsonb);
  end if;
  return jsonb_build_object(
    'activo', true,
    'articulos', coalesce((
      select jsonb_agg(jsonb_build_object('articulo_id', x.id, 'articulo', x.nombre, 'unidad', x.unidad, 'foto_url', x.foto_url,
               'del_almacen', x.del_almacen, 'comprado', x.comprado, 'volvio', x.volvio,
               'en_obra', x.del_almacen + x.comprado - x.volvio)
             order by x.orden, lower(x.nombre))
        from (select a.id, a.nombre, a.unidad, a.foto_url, a.orden,
                     coalesce(sum(-m.cantidad) filter (where m.tipo = 'salida' and m.compra is null), 0) as del_almacen,
                     coalesce(sum(-m.cantidad) filter (where m.tipo = 'salida' and m.compra is not null), 0) as comprado,
                     coalesce(sum(m.cantidad) filter (where m.tipo = 'devolucion'), 0) as volvio
                from suelos.movimientos_almacen_suelos m
                join suelos.articulos_suelos a on a.id = m.articulo_id
               where m.negocio_id = y.negocio_id and m.proyecto_id = p_proyecto
                 and m.tipo in ('salida', 'devolucion')
                 and not (m.compra is not null and exists (
                       select 1 from suelos.movimientos_almacen_suelos z
                        where z.compra = m.compra and z.articulo_id = m.articulo_id and z.tipo = 'anulacion'))
               group by a.id) x
       where x.del_almacen <> 0 or x.comprado <> 0 or x.volvio <> 0), '[]'::jsonb),
    'compras', coalesce((
      select jsonb_agg(c.j order by c.creada)
        from (select min(m.created_at) as creada,
                     jsonb_build_object('compra', m.compra, 'fecha', min(k.fecha), 'proveedor', max(k.proveedor),
                       'ticket_url', max(k.ticket_url), 'autor', max(m.autor_nombre),
                       'lineas', jsonb_agg(jsonb_build_object('articulo', a.nombre, 'cantidad', -m.cantidad,
                                   'unidad', a.unidad, 'foto_url', k.foto_url) order by m.id)) as j
                from suelos.movimientos_almacen_suelos m
                join suelos.articulos_suelos a on a.id = m.articulo_id
                join suelos.movimientos_almacen_suelos k
                  on k.compra = m.compra and k.articulo_id = m.articulo_id and k.tipo = 'compra' and k.negocio_id = m.negocio_id
               where m.negocio_id = y.negocio_id and m.proyecto_id = p_proyecto
                 and m.tipo = 'salida' and m.compra is not null
                 and not exists (select 1 from suelos.movimientos_almacen_suelos z
                                  where z.compra = m.compra and z.articulo_id = m.articulo_id and z.tipo = 'anulacion')
               group by m.compra) c), '[]'::jsonb));
end $$;
revoke all on function public.material_de_obra_suelos(bigint) from public, anon;
grant execute on function public.material_de_obra_suelos(bigint) to authenticated;

commit;

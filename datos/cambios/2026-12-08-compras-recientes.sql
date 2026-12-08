-- SueloPro v1.35 · 8 dic 2026 (Carlos): aviso al dueño de lo que compra su equipo.
-- «Comprar» deja de ser un pendiente: quien compra lo apunta con «🧾 Compré material» y el dueño
-- ve en «Lo que toca hoy» «🧾 Juan compró 14 € en Leroy · obra Roble 2».
-- Solo una función nueva, de lectura. Sin DELETE ni DROP. Se puede aplicar dos veces.
--
-- compras_recientes_suelos(p_dias): las compras de los últimos p_dias días (1 a 30; por defecto 3)
-- hechas por otras personas de la empresa (no las de quien la llama), sin las anuladas.
-- Solo para quien ve los precios del almacén (dueño, comprar_material, ver_finanzas, registrar_dinero);
-- los demás reciben una lista vacía. Con el almacén apagado, lista vacía.
--   [{ compra, creada, fecha, proveedor, ticket_url, autor, proyecto_id, proyecto, total,
--      lineas: [{ articulo, cantidad, unidad }] }]   (la más nueva primero, como mucho 30)

begin;

create or replace function public.compras_recientes_suelos(p_dias integer default 3)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare
  y suelos.yo_suelos := privado.yo_suelos();
  v_dias integer := least(greatest(coalesce(p_dias, 3), 1), 30);
begin
  if not privado.ve_precios_almacen_suelos(y) or not privado.almacen_activo_suelos(y.negocio_id) then
    return '[]'::jsonb;
  end if;
  return coalesce((
    select jsonb_agg(c.j order by c.creada desc)
      from (select min(m.created_at) as creada,
                   jsonb_build_object(
                     'compra', m.compra,
                     'creada', min(m.created_at),
                     'fecha', min(m.fecha),
                     'proveedor', max(m.proveedor),
                     'ticket_url', max(m.ticket_url),
                     'autor', max(m.autor_nombre),
                     'proyecto_id', max(s.proyecto_id),
                     'proyecto', max(p.nombre),
                     'total', coalesce(sum(m.importe), 0),
                     'lineas', jsonb_agg(jsonb_build_object('articulo', a.nombre, 'cantidad', m.cantidad, 'unidad', a.unidad)
                                         order by m.id)) as j
              from suelos.movimientos_almacen_suelos m
              join suelos.articulos_suelos a on a.id = m.articulo_id
              left join suelos.movimientos_almacen_suelos s
                on s.compra = m.compra and s.articulo_id = m.articulo_id and s.tipo = 'salida' and s.negocio_id = m.negocio_id
              left join suelos.proyectos_suelos p on p.id = s.proyecto_id and p.negocio_id = m.negocio_id
             where m.negocio_id = y.negocio_id
               and m.tipo = 'compra' and m.compra is not null
               and m.created_at >= now() - make_interval(days => v_dias)
               and m.autor_id is distinct from y.usuario_id
               and not exists (select 1 from suelos.movimientos_almacen_suelos z
                                where z.compra = m.compra and z.articulo_id = m.articulo_id and z.tipo = 'anulacion')
             group by m.compra
             order by min(m.created_at) desc
             limit 30) c), '[]'::jsonb);
end $$;
revoke all on function public.compras_recientes_suelos(integer) from public, anon;
grant execute on function public.compras_recientes_suelos(integer) to authenticated;

commit;

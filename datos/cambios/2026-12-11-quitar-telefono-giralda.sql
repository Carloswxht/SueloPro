-- 2026-12-11 · Quitar un teléfono de Suelos La Giralda (17), El Roble [Prueba] (21) y Parquet Mix (23), a petición de Carlos.
-- El número no se escribe aquí: se reconoce por su huella md5 (solo cifras), para no dejarlo en el repositorio.
-- Solo UPDATE, sin borrar filas. Solo esos tres negocios. Se puede aplicar dos veces (la segunda no cambia nada).
begin;

-- 1) Teléfono de la empresa (sale en el simulador, el PDF, la página legal y los formularios).
update comun.negocios set telefono_legal = null
 where id in (17, 21, 23) and md5(regexp_replace(coalesce(telefono_legal,''), '\D', '', 'g')) = '80958e942d9484d18e73c0df04137183';
update suelos.ajustes_suelos set negocio_telefono = null
 where negocio_id in (17, 21, 23) and md5(regexp_replace(coalesce(negocio_telefono,''), '\D', '', 'g')) = '80958e942d9484d18e73c0df04137183';

-- 2) Leads de prueba que lo llevan como teléfono del cliente.
update suelos.leads_suelos set telefono = null
 where negocio_id in (17, 21, 23) and md5(right(regexp_replace(coalesce(telefono,''), '\D', '', 'g'), 9)) = '80958e942d9484d18e73c0df04137183';

-- 3) Obras de prueba: teléfono del cliente y el que va dentro del presupuesto.
update suelos.proyectos_suelos set telefono_cliente = null
 where negocio_id in (17, 21, 23) and md5(right(regexp_replace(coalesce(telefono_cliente,''), '\D', '', 'g'), 9)) = '80958e942d9484d18e73c0df04137183';
update suelos.proyectos_suelos set presupuesto_datos = presupuesto_datos - 'telefonoCliente'
 where negocio_id in (17, 21, 23) and md5(right(regexp_replace(coalesce(presupuesto_datos->>'telefonoCliente',''), '\D', '', 'g'), 9)) = '80958e942d9484d18e73c0df04137183';

-- 4) Ficha de cliente de prueba («Prueba»): el teléfono no puede quedar vacío en la tabla, se deja en blanco.
update suelos.clientes_suelos set telefono = '', telefono_normalizado = ''
 where negocio_id in (17, 21, 23) and md5(right(regexp_replace(coalesce(telefono_normalizado,''), '\D', '', 'g'), 9)) = '80958e942d9484d18e73c0df04137183';

commit;

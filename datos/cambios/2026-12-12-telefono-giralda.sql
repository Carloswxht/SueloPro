-- 2026-12-12 · Teléfono oficial de Suelos La Giralda (negocio 17), dado por Carlos.
-- Sale en el simulador, la simulación, los formularios, la página legal, el PDF y la ficha de la plataforma.
-- Solo UPDATE. Se puede aplicar dos veces.
begin;
update comun.negocios set telefono_legal = '665322336' where id = 17 and slug = 'suelos-la-giralda';
update suelos.ajustes_suelos set negocio_telefono = '665322336' where negocio_id = 17;
commit;

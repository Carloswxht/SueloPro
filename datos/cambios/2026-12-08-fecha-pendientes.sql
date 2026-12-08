-- SueloPro v1.33 · Pendientes con fecha (Carlos, 8 dic).
-- El «Próximo paso» escrito a mano se deja de usar en las obras: lo que pide cada estado lo da «Ahora toca» solo,
-- y lo demás se apunta como pendiente, ahora con fecha opcional («📅 Llamar al cliente · jueves 10»).
-- Si se pasa la fecha, el pendiente sale en rojo («Atrasado») en la obra y en «Lo que toca hoy».
-- Solo añade una columna (vacía en los pendientes que ya hay). Las funciones de siempre (crear_suelos,
-- actualizar_suelos, listar_suelos) ya la usan solas. La web anterior sigue igual.
-- Se aplica con el «aplícalo» de Carlos. Sin DELETE ni DROP. Se puede aplicar dos veces.

begin;
alter table suelos.pendientes_suelos add column if not exists fecha date;
commit;

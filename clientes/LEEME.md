# Carpetas de las empresas

Una carpeta por empresa, con su `slug` como nombre (`clientes/<slug>/`). Lo que hay aquí se publica con el panel.

- `NOTAS.md`: qué pidió, de dónde salen sus colores y su letra, y pendientes.
- `logo.png`, `portada.jpg`: su logo y su foto de portada (la portada se ve en Inicio, en la pantalla de entrar y en el simulador).
- `manifest.json` e iconos: su app propia (icono y nombre al instalarla). Se crean con `herramientas/app-empresa.py`.

El diseño en sí (colores, letra, esquinas, portada y `app`) se guarda en la base, en `suelos.temas_suelos`,
con `public.plataforma_tema_empresa_suelos` y siempre con el «sí» de Carlos. Nunca código propio de una empresa:
todo lo que la hace distinta es su diseño guardado y los archivos de su carpeta.

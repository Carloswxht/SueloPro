# Carpetas de las empresas

Una carpeta por empresa, con su `slug` como nombre (`clientes/<slug>/`). Lo que hay aquí se publica con el panel.
Solo hace falta si la empresa tiene **app propia** (icono y nombre suyos al instalar el panel).

- `manifest.json` e iconos: su app propia. Se crean con `herramientas/app-empresa.py`.
- `NOTAS.md` (opcional): qué pidió y pendientes.

Después, en la plataforma (ficha de la empresa → «Diseño · tema Clásico»), marcar «App propia».

El diseño en sí (tema y sus opciones: colores, letra, esquinas, sombras y portada) se guarda en la base,
en `suelos.ajustes_suelos` (`color_marca` y `tema`); lo cambian el dueño en Ajustes y Carlos en la plataforma.
Nunca código propio de una empresa: lo que la hace distinta son sus opciones guardadas y los archivos de su carpeta.

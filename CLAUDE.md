# CLAUDE.md — SueloPro
@PLATAFORMA.md

Las bases comunes están en PLATAFORMA.md (copia de la maestra de Carloswxht/AutonomIA-Lab; no se cambia aquí). Si este archivo contradice a PLATAFORMA.md, gana PLATAFORMA.md.

- **Al empezar cada sesión:** comparar la versión de `PLATAFORMA.md` (hoy: **15, 25 oct 2026**) con la maestra. Si la de aquí es más vieja, avisar a Carlos y copiar la maestra tal cual antes de trabajar.
- **Nunca editar `PLATAFORMA.md` aquí.** Lo que afecte a todos los productos se apunta en «Para llevar a las bases».
- **Al terminar cada bloque de trabajo:** actualizar este archivo («Hecho», «Pendiente» y «Dónde lo dejamos»).

## Qué es
- **SueloPro** es el producto de autonomIA Lab para **empresas de suelos** (instaladores de tarima, laminado, vinílico…): un panel para el día a día (leads, presupuestos con PDF, obras, agenda, cobros y gastos, fotos de obra, pendientes, equipo y roles). Se vende con cuota mensual.
- Nace del panel de Suelos La Giralda (el negocio de Carlos), que es su **primer cliente**. Decidido por Carlos el 6 dic 2026: solo suelos; nombre SueloPro (junto, P mayúscula); dirección `suelos.autonomialab.es`; **el producto es el panel**: la web pública de cada cliente (portada, simulador) va aparte, como servicio aparte (la de La Giralda sigue en `Carloswxht/Sueloslagiralda-web`).
- **Nunca código propio de un cliente:** el nombre, la web, los precios y las opciones de cada empresa salen de la base (`comun.negocios` y `suelos.ajustes_suelos`).
- Público: el dueño de la empresa y su equipo, desde el móvil (Samsung Android y iPhone). Rapidez, claridad y control.

## Base de datos (la misma que el panel de La Giralda)
- `autonomialab-db` (`dorunbacwnkwdatfscri`), carpeta `suelos`, sufijo `_suelos`. Tablas cerradas; todo por funciones `public.*_suelos` que comprueban sesión, empresa y permiso. Detalle de tablas y funciones: `CLAUDE.md` de `Carloswxht/Sueloslagiralda-web` (apartado «Su carpeta en la base y sus funciones»).
- La empresa sale de la cuenta que entra (`yo_suelos`, por `auth.uid()`): cada cuenta es de una sola empresa.
- **Simulador (Carlos, 6 dic):** la simulación es un servicio de SueloPro que se vende con el panel, no de la web de cada empresa. Páginas (sin sesión, `noindex`):
  - `simulador.html?empresa=<slug>`: el cliente sube la foto y deja su WhatsApp; entra como lead «Simulador» de esa empresa (`crear_lead_suelos` y Edge Function `archivos-suelos` con su slug). Cabecera, pie, casilla de privacidad y WhatsApp con los datos de la empresa (`empresa_publica_suelos`); sin teléfono no sale el botón de WhatsApp y sin web no sale «Mientras tanto». Sin slug o con uno que no existe: «Este enlace no funciona».
  - `simulacion.html?id=<código>`: el antes y después; `simulacion_suelos` devuelve también `empresa` (nombre, teléfono, web).
  - `legal.html?empresa=<slug>`: aviso legal y privacidad del simulador con los datos de la empresa (responsable) y autonomIA Lab como encargado (SueloPro).
  - En el panel, Ajustes → Enlaces: «📷 Enlace de tu simulador» con Compartir y Ver (`negocio_slug` de `datos_negocio_suelos`).
  - La simulación la sigue haciendo cada empresa a mano en Gemini desde la ficha del lead (como en La Giralda).
- **Entrada por invitación:** para crear una cuenta hace falta el enlace de su empresa, `https://suelos.autonomialab.es/panel.html?unirse=<slug>` (el slug de `comun.negocios`). Sin enlace no se ofrece «Crear cuenta». La cuenta nueva queda sin rol hasta que el dueño se lo da (sale en «Lo que toca hoy»).
- Cambios en la base: archivo en `datos/cambios/AAAA-MM-DD-nombre.sql`, explicado a Carlos como **PASO OBLIGATORIO** y aplicado solo con su «aplícalo»; primero la base y después el PR. Nada de DELETE ni DROP desde la sesión.

## Diseño
- Un solo archivo `panel.html` con su CSS y JS; sin frameworks ni build (solo jsPDF desde cdnjs). `index.html` solo lleva a `panel.html`.
- Nogal `#2A2118` fijo; el color de acento (`--ocre`, por defecto `#C0932E`) es el de cada empresa: Ajustes → «Color de tu marca» (Ocre, Terracota, Verde, Azul, Turquesa, Gris; todos se leen sobre el nogal), guardado en `ajustes_suelos.color_marca`. Se aplica en el panel, el PDF (`colorMarcaRGB`), el simulador, la simulación y la página legal. Fraunces, Work Sans, IBM Plex Mono. Iconos provisionales «SP» (`icons/`).
- La cabecera enseña el logo (si `comun.negocios.logo` es https) y el nombre de la empresa (primera palabra en claro y el resto en el color de la marca, igual en el PDF); sin nombre, «SueloPro». Nombre, logo, slug y color llegan a todo el equipo en `yo_suelos().empresa` (no solo a quien abre Ajustes).
- Equipo → «📨 Invitar» (solo con `gestionar_usuarios`): comparte el enlace `panel.html?unirse=<slug>`.

## Dónde se publica
- GitHub Pages desde `main` de `Carloswxht/suelopro`, dominio `suelos.autonomialab.es` (archivo `CNAME`, `.nojekyll`). DNS: CNAME `suelos` → `carloswxht.github.io` en DonDominio (zona de autonomialab.es; ojo con el comodín `*.autonomialab.es` → parking si no sale el HTTPS). `https://suelos.autonomialab.es/**` está en las Redirect URLs de Supabase.
- **Nunca subir a `main` sin el «fusiónalo» de Carlos:** rama aparte y PR.

## Cómo se prueba
Igual que en `Sueloslagiralda-web`: sintaxis del JS, ids, etiquetas, Chromium a 390 px con la base simulada (service worker bloqueado) y llamadas reales dentro de una transacción que se deshace.

## Plan (aprobado el 6 dic 2026)
- Fase 0 hecha (marca comprobada en TMview, repositorio, DNS, Redirect URL).
- **Fase 1 (en curso):** panel para cualquier empresa de suelos. Parte 1 (sin base): copia del panel v2.76 sin nada fijo de La Giralda, entrada por enlace de invitación. Parte 2 (con base, v1.2): que todo el equipo vea el nombre y el logo de su empresa (hoy el nombre solo llega a quien puede ver Ajustes), enlace de invitación desde Equipo y colores por empresa.
- Fase 2: panel de plataforma `/plataforma/` (alta y baja de empresas, aspecto, opciones).
- Fase 3: pruebas con dos empresas.
- Fase 4: La Giralda pasa a `suelos.autonomialab.es` (su `panel.html` viejo redirige; reinstalar la app y volver a activar los avisos).
- Fase 5: plan Pro, copias, contrato y precio.

## Hecho
- 6 dic: Fase 1, parte 1 (SueloPro v1.0, PR #1 fusionado).
- 6 dic: SueloPro v1.2: nombre y logo para todo el equipo, «Invitar» en Equipo y color por empresa. Base: `datos/cambios/2026-12-06-marca-empresa.sql` (columna `color_marca`, `yo_suelos` con `empresa`, color en `empresa_publica_suelos` y `simulacion_suelos`; probada en un Postgres local dos veces y en la base real en una transacción deshecha). Arreglo: el botón «Guardar ajustes» no estaba enlazado (no hacía nada; pasa igual en el panel de La Giralda).
- 6 dic: simulador de SueloPro (v1.1): `simulador.html`, `simulacion.html`, `legal.html` y enlace en Ajustes. Base: `datos/cambios/2026-12-06-simulador-suelopro.sql` (probada en un Postgres local dos veces seguidas y en la base real dentro de una transacción deshecha).

## Pendiente
- Edge Function de avisos (`aviso-lead-suelos`) abre `panel.html#leads` en el origen del aviso: revisar en la Fase 4.
- `public.marca_correo_suelos` y `public.es_dueno_suelos` ya existen (de La Giralda).

## Para llevar a las bases (desde `autonomialab`)
- Ver el mismo apartado en `Sueloslagiralda-web` (registro del producto SueloPro).

## Dónde lo dejamos (6 dic 2026)
- Simulador (v1.1): base aplicada el 6 dic con el «aplícalo» de Carlos y comprobada (empresa como anon, otro gremio null, simulación con su empresa, Ajustes de Carlos con el slug) y PR #2 fusionado. Domicilio de La Giralda con CP 41013 (confirmado por Carlos).
- v1.2 (marca, Invitar, color): base aplicada el 6 dic con el «aplícalo» de Carlos y comprobada; PR #3 fusionado. Siguiente: Fase 2 (`/plataforma/`). Pendiente de Carlos: activar GitHub Pages de SueloPro.

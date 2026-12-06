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
- **Fase 1 (hecha):** panel para cualquier empresa de suelos. Parte 1 (sin base): copia del panel v2.76 sin nada fijo de La Giralda, entrada por enlace de invitación. Parte 2 (con base, v1.2): que todo el equipo vea el nombre y el logo de su empresa (hoy el nombre solo llega a quien puede ver Ajustes), enlace de invitación desde Equipo y colores por empresa.
- **Fase 2 (en curso):** panel de plataforma `/plataforma/` (alta y baja de empresas, sus datos y su aspecto).
- Fase 3: pruebas con dos empresas.
- Fase 4: La Giralda pasa a `suelos.autonomialab.es` (su `panel.html` viejo redirige; reinstalar la app y volver a activar los avisos).
- Fase 5: plan Pro, copias, contrato y precio.

## Hecho
- 6 dic: Fase 1, parte 1 (SueloPro v1.0, PR #1 fusionado).
- 6 dic: SueloPro v1.4: **tema Clásico con opciones** (Carlos: los temas se diseñan entre los dos, paso a paso; se descartó el «diseño a medida hecho por Claude» de la primera v1.4, PR #7 cerrado sin fusionar). El tema Clásico es el diseño original de Suelos La Giralda; cada empresa cambia sus opciones: color principal (`ajustes_suelos.color_marca`, como en la v1.2) y en `ajustes_suelos.tema` (jsonb): `oscuro` (barra de arriba y textos), `fondo`, `tarjeta` (listas `OSCUROS_TEMA`, `FONDOS_TEMA`, `TARJETAS_TEMA` o «Otro» con el selector de color), `letra` (8 parejas, `LETRAS_TEMA`), `esquinas` (rectas/suaves/redondas), `sombras` (sin/suaves/marcadas, clases `sombras-sin`/`sombras-marcadas` en `body`) y `portada` (foto subida desde el móvil con `subirArchivo('foto_obra')`). Sin elegir = el original. Lo cambian **el dueño** en Ajustes → «Diseño — tema Clásico» (permiso `editar_ajustes`; se ve al momento en todo el panel, se guarda con «Guardar ajustes», al salir sin guardar vuelve lo guardado; «↺ Volver al diseño original» con Deshacer) y **Carlos** en la plataforma (v1.2: «Diseño · tema Clásico» con muestra, «Guardar diseño» con `plataforma_tema_empresa_suelos(id, color, tema)`, «Volver al diseño original»). `app` (app propia: icono y nombre de la empresa al instalar, carpeta `clientes/<slug>/` hecha con `herramientas/app-empresa.py`) solo la pone la plataforma (el disparador `ajustes_tema` conserva la que haya si guarda otro). La base limpia el tema (`privado.tema_limpio_suelos`) y lo da en `yo_suelos`, `empresa_publica_suelos`, `simulacion_suelos` y la ficha de la plataforma. El panel (`aplicarTema`) corrige solo los colores que no se lean (contraste) y pinta barra del móvil, PDF, portada en Inicio y en la pantalla de entrar; simulador, simulación y legal igual (`aplicarColorEmpresa(color, tema)`). La pantalla de entrar sale con la marca de la empresa (la última de ese móvil, `sueloproMarca`, o la del enlace de invitación). Base: `datos/cambios/2026-12-06-tema-clasico.sql` (probada en la base real en una transacción deshecha: dueño guarda y se limpian valores malos, `app` solo de la plataforma, dueño y web sin acceso a la función de plataforma, otras empresas sin tocar). Probado en Chromium a 390 px (editor del panel con y sin la columna, plataforma, tres empresas inventadas en entrar, invitación, simulador y legal) y barrido completo; sin errores. Más temas (minimalista…) y más opciones: diseñarlos con Carlos paso a paso.
- 6 dic: SueloPro v1.3: tema completo por empresa (Carlos: «el color solo cambia la letra»). Cada color de Ajustes lleva su tono oscuro (`TONOS_OSCUROS`: ocre→nogal, terracota→marrón rojizo, verde→verde bosque, azul→azul marino, turquesa→petróleo, gris→grafito; un color propio saca el suyo con `tonoOscuroDe`): barra de arriba, tarjetas y botones oscuros, textos, barra del móvil (`theme-color`), cabecera del PDF y, en el simulador y la simulación, cabecera, pie y botones. Muestras de Ajustes en dos tonos. El fondo claro no cambia. Sin cambios en la base. Probado en Chromium a 390 px con los 6 colores y uno propio; sin errores.
- 6 dic: SueloPro v1.2: nombre y logo para todo el equipo, «Invitar» en Equipo y color por empresa. Base: `datos/cambios/2026-12-06-marca-empresa.sql` (columna `color_marca`, `yo_suelos` con `empresa`, color en `empresa_publica_suelos` y `simulacion_suelos`; probada en un Postgres local dos veces y en la base real en una transacción deshecha). Arreglo: el botón «Guardar ajustes» no estaba enlazado (no hacía nada; pasa igual en el panel de La Giralda).
- 6 dic: simulador de SueloPro (v1.1): `simulador.html`, `simulacion.html`, `legal.html` y enlace en Ajustes. Base: `datos/cambios/2026-12-06-simulador-suelopro.sql` (probada en un Postgres local dos veces seguidas y en la base real dentro de una transacción deshecha).

- 6 dic: Fase 2, plataforma v1.0 (`plataforma/index.html`): entra solo la cuenta de plataforma de Carlos (`carloswxht+plataforma@gmail.com`, login de Supabase; recuperar contraseña vuelve a `/plataforma/`). Lista de empresas con cifras (equipo, sin rol, leads 30 días, obras, último lead), «Nueva empresa» (nombre, identificador que sale solo del nombre, correo y nombre del dueño, teléfono, web), ficha con mensaje de bienvenida para el dueño (Enviar / Copiar: entra con «¿Olvidaste tu contraseña?»), enlaces (panel, invitación, simulador, legal), datos y aspecto (nombre, teléfono, correo, web, logo https, color, titular, NIF, domicilio) y dar de baja / volver a activar (no borra nada). Base: `datos/cambios/2026-12-06-plataforma-suelopro.sql` (solo funciones nuevas `plataforma_*_suelos` y `privado.exigir_plataforma_suelos`/`ficha_empresa_suelos`; probada en la base real en una transacción deshecha: alta con usuario de Supabase y dueño, cambios, baja, errores, la cuenta de dueño de Carlos y la web sin sesión rechazadas).

## Pendiente
- Edge Function de avisos (`aviso-lead-suelos`) abre `panel.html#leads` en el origen del aviso: revisar en la Fase 4.
- `public.marca_correo_suelos` y `public.es_dueno_suelos` ya existen (de La Giralda).

## Para llevar a las bases (desde `autonomialab`)
- Ver el mismo apartado en `Sueloslagiralda-web` (registro del producto SueloPro).

## Dónde lo dejamos (6 dic 2026)
- v1.3 publicada (PR #5). v1.4 (tema Clásico con opciones; plataforma v1.2) publicada: base `2026-12-06-tema-clasico.sql` aplicada el 6 dic con el «aplícalo» de Carlos y comprobada (columna y disparador puestos, ninguna empresa con tema todavía, Carlos guarda su tema y la web lo lee, la web sin acceso a la función de plataforma) y PR #8 fusionado. Siguiente en diseño: crear con Carlos el tema Minimalista. Pendiente: enlace a SueloPro en `autonomialab.es` (llevarlo desde la sesión de autonomialab).
- Simulador (v1.1): base aplicada el 6 dic con el «aplícalo» de Carlos y comprobada (empresa como anon, otro gremio null, simulación con su empresa, Ajustes de Carlos con el slug) y PR #2 fusionado. Domicilio de La Giralda con CP 41013 (confirmado por Carlos).
- v1.2 (marca, Invitar, color): base aplicada el 6 dic con el «aplícalo» de Carlos y comprobada; PR #3 fusionado. GitHub Pages activado por Carlos.
- Plataforma v1.0 (Fase 2): base aplicada el 6 dic con el «sí» de Carlos y comprobada; PR #4 fusionado. «Enforce HTTPS» marcado (6 dic).
- Fase 3 en marcha (6 dic): Carlos da de alta «Suelos Prueba» (`carloswxht+prueba@gmail.com`) y comprueba panel y simulador. Arreglo: en el simulador con un enlace que no vale, «SueloPro» de la cabecera salía oscuro sobre oscuro.

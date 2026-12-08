// SueloPro · formularios de cada empresa (v1.58, 8 dic 2026): presupuesto.html, visita.html y asesor.html.
// Lo común: la marca de la empresa (empresa_publica_suelos), su diseño, la cabecera y el pie,
// los enlaces a los demás formularios encendidos y el envío del lead (crear_lead_suelos).
// Cada página llama a SP.iniciar({ opcion, titulo, eyebrow, alListo }).
  // Diseño de la empresa (v1.4, igual que en el panel): su diseño a medida (tema) o, si no tiene, su color sencillo.
  function aplicarColorEmpresa(c, t){
    t = (t && typeof t === 'object' && !Array.isArray(t)) ? t : {};
    const hex = v => /^#[0-9A-Fa-f]{6}$/.test(String(v || '')) ? String(v).toUpperCase() : null;
    const rgb = v => [1, 3, 5].map(i => parseInt(v.slice(i, i + 2), 16));
    const aHex = a => '#' + a.map(v => Math.max(0, Math.min(255, Math.round(v))).toString(16).padStart(2, '0')).join('').toUpperCase();
    const mezclar = (a, b, p) => { const x = rgb(a), y = rgb(b); return aHex(x.map((v, i) => v + (y[i] - v) * p)); };
    const lum = v => rgb(v).map(x => { x /= 255; return x <= 0.03928 ? x / 12.92 : Math.pow((x + 0.055) / 1.055, 2.4); }).reduce((s, x, i) => s + x * [0.2126, 0.7152, 0.0722][i], 0);
    const contr = (a, b) => { const x = lum(a), y = lum(b); return (Math.max(x, y) + 0.05) / (Math.min(x, y) + 0.05); };
    const corregir = (v, fondo, min, hacia) => { let r = v; for(let k = 1; k <= 20 && contr(r, fondo) < min; k++) r = mezclar(v, hacia, k / 20); return r; };
    const TONOS = { '#6E8FAF':['#1E252D','#353F4A'], '#C0932E':['#2A2118','#453626'], '#D07A52':['#3A1F17','#5A3226'], '#8AA84F':['#1F2A1A','#34452B'],
                    '#5B93C7':['#172434','#2A3D54'], '#3FAEA5':['#132B2C','#244546'], '#A89D8E':['#232323','#3B3B3B'] };
    const LETRAS = {
      clasica: ["'Fraunces',serif", "'Work Sans',sans-serif", null],
      elegante: ["'Playfair Display',serif", "'Lato',sans-serif", 'Playfair+Display:wght@600;700&family=Lato:wght@400;700'],
      moderna: ["'Montserrat',sans-serif", "'Inter',sans-serif", 'Montserrat:wght@600;700&family=Inter:wght@400;500;600;700'],
      geometrica: ["'Poppins',sans-serif", "'Poppins',sans-serif", 'Poppins:wght@400;500;600;700'],
      artesana: ["'Lora',serif", "'Source Sans 3',sans-serif", 'Lora:wght@600;700&family=Source+Sans+3:wght@400;600;700'],
      robusta: ["'Oswald',sans-serif", "'Roboto',sans-serif", 'Oswald:wght@500;600&family=Roboto:wght@400;500;700'],
      serena: ["'Cormorant Garamond',serif", "'Nunito Sans',sans-serif", 'Cormorant+Garamond:wght@600;700&family=Nunito+Sans:wght@400;600;700'],
      tecnica: ["'Space Grotesk',sans-serif", "'IBM Plex Sans',sans-serif", 'Space+Grotesk:wght@500;700&family=IBM+Plex+Sans:wght@400;500;600;700']
    };
    // Lo que la empresa no eligió es como la combinación «Original SueloPro» (acero, antracita, gris claro y blanco).
    const base = hex(c) || '#6E8FAF';
    let oscuro = hex(t.oscuro) || (TONOS[base] || [mezclar('#101010', base, 0.16)])[0];
    let fondo = hex(t.fondo) || '#EDEFF2';
    let tarjeta = hex(t.tarjeta) || '#FFFFFF';
    for(let k = 1; k <= 10 && lum(fondo) < 0.6; k++) fondo = mezclar(fondo, '#FFFFFF', 0.15);
    for(let k = 1; k <= 10 && lum(tarjeta) < 0.8; k++) tarjeta = mezclar(tarjeta, '#FFFFFF', 0.15);
    oscuro = corregir(corregir(oscuro, fondo, 7, '#000000'), tarjeta, 7, '#000000');
    const acento = corregir(base, oscuro, 3, '#FFFFFF');
    const suave = (TONOS[base] && oscuro === TONOS[base][0]) ? TONOS[base][1] : mezclar(oscuro, '#FFFFFF', 0.14);
    const raiz = document.documentElement.style;
    raiz.setProperty('--ocre', acento);
    raiz.setProperty('--walnut', oscuro);
    raiz.setProperty('--walnut-soft', suave);
    if(base === '#C0932E' && oscuro === '#2A2118'){ // Café y crema: conserva su roble
      raiz.setProperty('--oak', '#8B5E34'); raiz.setProperty('--oak-deep', '#6E4626');
    } else { // botones y títulos en cursiva: del color de la empresa
      raiz.setProperty('--oak', suave);
      raiz.setProperty('--oak-deep', suave);
    }
    raiz.setProperty('--stone', fondo);
    raiz.setProperty('--stone-light', mezclar(fondo, '#FFFFFF', 0.5));
    raiz.setProperty('--line', 'rgba(' + rgb(oscuro).join(',') + ',0.14)');
    raiz.setProperty('--card', tarjeta);
    const letras = LETRAS[t.letra] || LETRAS.moderna;
    raiz.setProperty('--letra-titulo', letras[0]);
    raiz.setProperty('--letra-texto', letras[1]);
    if(letras[2]){
      const l = document.createElement('link');
      l.rel = 'stylesheet'; l.href = 'https://fonts.googleapis.com/css2?family=' + letras[2] + '&display=swap';
      document.head.appendChild(l);
    }
    const radios = { rectas: '2px', suaves: '8px', redondas: '22px' };
    raiz.setProperty('--radio-boton', radios[t.esquinas] || radios.suaves);
    const portada = /^https:\/\/[^\s"'()<>\\]+$/.test(String(t.portada || '')) && String(t.portada).length <= 500 ? String(t.portada) : '';
    if(portada){ raiz.setProperty('--portada', 'url("' + portada + '")'); document.body.classList.add('con-portada'); }
    const meta = document.querySelector('meta[name="theme-color"]');
    if(meta) meta.setAttribute('content', oscuro);
  }

const SUPABASE_URL = 'https://dorunbacwnkwdatfscri.supabase.co';
const SUPABASE_KEY = 'sb_publishable_PK12CcvGBEZsFT9lsLpSIA_IsP-v8iS';
const SLUG_EMPRESA = (new URLSearchParams(location.search).get('empresa') || '').trim().toLowerCase().replace(/[^a-z0-9-]/g, '').slice(0, 60);
let EMPRESA = null;

// Materiales que la empresa tiene con precio (empresa_publica_suelos → materiales). El texto es el que entiende el panel.
const MATERIALES_FORM = {
  laminada: { texto: 'Tarima laminada', sub: 'Resistente al uso diario y con buen precio' },
  vinilica: { texto: 'Tarima vinílica', sub: '100 % impermeable: cocinas, baños, mascotas' },
  multicapa: { texto: 'Tarima multicapa', sub: 'Madera real, estable y apta para suelo radiante' },
  maciza: { texto: 'Tarima madera maciza', sub: 'Madera de verdad de punta a punta' },
  wpc: { texto: 'Tarima exterior', sub: 'Terrazas y piscinas' }
};

function escapeHtml(texto){
  if(texto == null) return '';
  return String(texto).replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;');
}
function nombreEmpresa(){ return (EMPRESA && EMPRESA.nombre) || ''; }
function htmlMarca(nombre){
  const t = String(nombre || '').trim().replace(/\s+/g, ' ');
  const i = t.indexOf(' ');
  if(i < 1) return '<span class="word-cream">' + escapeHtml(t) + '</span>';
  return '<span class="word-cream">' + escapeHtml(t.slice(0, i)) + '</span> <span class="word-oak">' + escapeHtml(t.slice(i + 1)) + '</span>';
}
function telefonoWhatsapp(tel){
  let d = String(tel || '').replace(/\D/g, '');
  if(d.length === 9) d = '34' + d;
  return d.length >= 11 ? d : '';
}
function enlaceLegal(ancla){ return 'legal.html?empresa=' + encodeURIComponent(SLUG_EMPRESA) + (ancla || ''); }
function enlaceForm(pagina, extra){ return pagina + '?empresa=' + encodeURIComponent(SLUG_EMPRESA) + (extra || ''); }
function opcionEncendida(op){ return !!(EMPRESA && EMPRESA.opciones && EMPRESA.opciones[op]); }
function materialesEmpresa(){
  const lista = (EMPRESA && Array.isArray(EMPRESA.materiales) && EMPRESA.materiales.length) ? EMPRESA.materiales : Object.keys(MATERIALES_FORM);
  return lista.filter(k => MATERIALES_FORM[k]);
}

function tarjeta(){ return document.getElementById('fmCard'); }
function mostrarTitulo(mostrar){
  document.body.classList.toggle('sim-pasos', !mostrar);
  const t = document.getElementById('fmTitulo');
  if(t) t.style.display = mostrar ? '' : 'none';
}
function progreso(p){ return '<div class="fm-progreso"><span style="width:' + Math.max(4, Math.min(100, p)) + '%"></span></div>'; }

function pintarEmpresa(titulo){
  const nombre = nombreEmpresa();
  document.getElementById('marcaEmpresa').innerHTML = htmlMarca(nombre);
  document.getElementById('pieMarca').innerHTML = htmlMarca(nombre);
  document.getElementById('pieTexto').textContent = '© ' + new Date().getFullYear() + ' ' + nombre;
  document.getElementById('pieLegal').href = enlaceLegal();
  document.title = titulo + ' — ' + nombre;
}
function renderSinEmpresa(sinRed){
  document.getElementById('marcaEmpresa').innerHTML = '<span class="word-cream">Suelo</span><span class="word-oak">Pro</span>';
  document.getElementById('pieLegal').style.display = 'none';
  mostrarTitulo(true);
  tarjeta().innerHTML = sinRed
    ? '<h2 class="sim-step-title">No hay conexión</h2><p>Comprueba tu cobertura y vuelve a abrir el enlace.</p><button type="button" class="btn btn-primary" onclick="location.reload()">Intentar otra vez</button>'
    : '<h2 class="sim-step-title">Este enlace no funciona</h2><p>Pide a la empresa que te lo mandó su enlace.</p>';
}
// La empresa tiene este formulario apagado: se dice y se ofrecen los que sí tiene.
function renderApagado(){
  mostrarTitulo(true);
  const wa = telefonoWhatsapp(EMPRESA && EMPRESA.telefono);
  tarjeta().innerHTML = '<div class="fm-sin-servicio"><h2 class="sim-step-title">Este formulario no está disponible</h2>'
    + '<p>' + escapeHtml(nombreEmpresa()) + ' no lo tiene activo ahora mismo.</p>'
    + (wa ? '<a class="btn btn-wa" style="width:100%;justify-content:center" target="_blank" rel="noopener" href="https://wa.me/' + wa + '">💬 Escríbenos por WhatsApp</a>' : '')
    + '</div>';
  pintarOtros(null);
}

// «¿Qué más puedes hacer?»: los demás formularios encendidos de la empresa.
const FORMULARIOS = [
  { op: 'simulador', pagina: 'simulador.html', pregunta: '📷 ¿Cómo quedaría tu suelo?', sub: 'Manda una foto y te enseñamos tu suelo nuevo.' },
  { op: 'presupuesto', pagina: 'presupuesto.html', pregunta: '📋 Pide un presupuesto orientativo', sub: 'Material y metros: te lo mandamos por WhatsApp.' },
  { op: 'visita', pagina: 'visita.html', pregunta: '🏠 Pide una visita técnica', sub: 'Vamos a medir sin compromiso.' },
  { op: 'asesor', pagina: 'asesor.html', pregunta: '🧭 ¿Qué suelo te conviene?', sub: 'Unas preguntas rápidas y te lo decimos.' }
];
function pintarOtros(actual, titulo){
  const caja = document.getElementById('fmOtros');
  if(!caja) return;
  const filas = FORMULARIOS.filter(f => f.op !== actual && opcionEncendida(f.op));
  caja.innerHTML = filas.length ? '<div class="sim-avance-eyebrow">' + escapeHtml(titulo || 'También puedes') + '</div><div class="sim-avance-bloque">'
    + filas.map(f => '<a href="' + enlaceForm(f.pagina) + '" class="sim-avance-fila"><div class="sim-avance-texto"><span class="sim-avance-pregunta">'
      + escapeHtml(f.pregunta) + '</span><span class="sim-avance-sub">' + escapeHtml(f.sub) + '</span></div><span class="sim-avance-flecha">→</span></a>').join('')
    + '</div>' : '';
}

// Paso común: nombre, teléfono y privacidad. alEnviar(nombre, telefono, statusEl, boton) devuelve una promesa.
function htmlDatosContacto(o){
  return `${o.cabecera || ''}
    <h2 class="sim-step-title">${escapeHtml(o.pregunta)}</h2>
    <div class="sim-group"><label for="fmNombre">Tu nombre</label><input type="text" id="fmNombre" autocomplete="name" placeholder="Nombre" value="${escapeHtml(o.nombre || '')}"></div>
    <div class="sim-group"><label for="fmTelefono">${escapeHtml(o.etiquetaTelefono || 'WhatsApp')}</label><input type="tel" id="fmTelefono" autocomplete="tel" inputmode="tel" placeholder="600 000 000" value="${escapeHtml(o.telefono || '')}"></div>
    <label class="sim-consentimiento"><input type="checkbox" id="fmAcepto"><span>He leído y acepto la <a href="${enlaceLegal('#privacidad')}" target="_blank" rel="noopener" style="color:inherit;text-decoration:underline">política de privacidad</a>. ${escapeHtml(nombreEmpresa())} usará mis datos solo para responder a mi solicitud.</span></label>
    <button type="button" class="btn btn-primary sim-btn-enviar" id="fmEnviar">${escapeHtml(o.boton || 'Enviar')}</button>
    <p class="sim-status" id="fmStatus"></p>
    ${o.volver ? '<button type="button" class="sim-back" id="fmVolver">← Volver</button>' : ''}`;
}
function conectarDatosContacto(o){
  if(o.volver) document.getElementById('fmVolver').addEventListener('click', o.volver);
  document.getElementById('fmEnviar').addEventListener('click', async ()=>{
    const nombre = document.getElementById('fmNombre').value.trim();
    const telefono = document.getElementById('fmTelefono').value.trim();
    const st = document.getElementById('fmStatus');
    const btn = document.getElementById('fmEnviar');
    st.className = 'sim-status sim-status-error';
    if(String(telefono).replace(/\D/g, '').length < 9){ st.textContent = 'Escribe tu teléfono (9 cifras).'; return; }
    if(!document.getElementById('fmAcepto').checked){ st.textContent = 'Para enviarlo, marca la casilla de la política de privacidad.'; return; }
    st.textContent = ''; st.className = 'sim-status';
    const texto = btn.textContent;
    btn.disabled = true; btn.textContent = 'Enviando…';
    const ok = await enviarLead(Object.assign({ nombre: nombre || '(no indicado)', telefono }, o.datos()), st);
    if(ok) o.alEnviar(nombre);
    else { btn.disabled = false; btn.textContent = texto; }
  });
}

async function enviarLead(datos, st){
  try{
    const res = await fetch(SUPABASE_URL + '/rest/v1/rpc/crear_lead_suelos', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json', 'apikey': SUPABASE_KEY },
      body: JSON.stringify({ p_slug: SLUG_EMPRESA, p_datos: datos })
    });
    if(res.ok) return true;
    let codigo = '';
    try{ codigo = String((await res.json()).message || ''); } catch(e){}
    st.className = 'sim-status sim-status-error';
    st.textContent = codigo === 'DEMASIADOS_INTENTOS' ? 'Ya nos has escrito varias veces. Espera un rato y vuelve a probar.'
      : codigo === 'OPCION_APAGADA' ? 'Este formulario ya no está activo. Escríbenos por WhatsApp.'
      : codigo === 'DATOS_NO_VALIDOS' ? 'Revisa el teléfono: parece que no está bien.'
      : 'No se pudo enviar. Prueba de nuevo en un momento.';
    return false;
  } catch(err){
    st.className = 'sim-status sim-status-error';
    st.textContent = 'No hay conexión. Prueba de nuevo en un momento.';
    return false;
  }
}

// Al terminar: «¡Recibido!», WhatsApp de la empresa y los demás formularios.
function renderExito(o){
  window.scrollTo({ top: 0, behavior: 'smooth' });
  mostrarTitulo(false);
  const wa = telefonoWhatsapp(EMPRESA && EMPRESA.telefono);
  const n = (o.nombre || '').trim();
  const msj = (n ? 'Hola, soy ' + n + '. ' : 'Hola, ') + o.mensajeWa;
  tarjeta().innerHTML = `<div class="sim-exito">
      <div class="sim-exito-icon">${o.icono || '✅'}</div>
      <h3>¡Recibido!</h3>
      <p>${escapeHtml(o.texto)}</p>
      ${wa ? `<p class="sim-exito-wa-texto">¿Quieres contarnos algo mientras tanto?</p>
      <a href="https://wa.me/${wa}?text=${encodeURIComponent(msj)}" class="btn btn-wa sim-exito-wa" target="_blank" rel="noopener">💬 Escríbenos por WhatsApp</a>` : ''}
    </div>`;
  pintarOtros(o.actual, 'Mientras tanto');
}

const SP = {
  async iniciar(o){
    if(!SLUG_EMPRESA){ renderSinEmpresa(false); return; }
    try{
      const res = await fetch(SUPABASE_URL + '/rest/v1/rpc/empresa_publica_suelos', {
        method: 'POST', headers: { 'Content-Type': 'application/json', 'apikey': SUPABASE_KEY },
        body: JSON.stringify({ p_slug: SLUG_EMPRESA })
      });
      if(!res.ok) throw new Error('red');
      EMPRESA = await res.json();
    } catch(err){ renderSinEmpresa(true); return; }
    if(!EMPRESA || !EMPRESA.nombre){ renderSinEmpresa(false); return; }
    aplicarColorEmpresa(EMPRESA.color, EMPRESA.tema);
    pintarEmpresa(o.titulo);
    if(!opcionEncendida(o.opcion)){ renderApagado(); return; }
    o.alListo();
  }
};

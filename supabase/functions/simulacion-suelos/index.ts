// =====================================================================
// SueloPro · Edge Function «simulacion-suelos» (v1.58, 8 dic 2026)
// ---------------------------------------------------------------------
// «✨ Simular con IA»: Gemini cambia el suelo de la foto que mandó el cliente
// en el simulador y la simulación queda guardada en su lead, lista para enviar.
// Es una opción de pago de cada empresa, APAGADA por defecto, que solo enciende
// la plataforma (Carlos). Sin ella, la simulación se sigue haciendo a mano.
//
// 1. Pregunta a la base, con la sesión de quien la pide, si puede
//    (public.simulacion_ia_permiso_suelos: opción encendida, permiso gestionar_leads
//    o subir_simulaciones, lead de su empresa con foto, tope de 20 al día y 200 al mes).
//    La base apunta la simulación y devuelve la foto del cliente.
// 2. Manda la foto a Gemini con la instrucción de cambiar solo el suelo.
// 3. Guarda el resultado en el almacén «suelos» (carpeta simulaciones) y lo apunta
//    en el lead (public.simulacion_ia_hecha_suelos, solo con la clave de servicio).
//
// Petición: POST { lead, material } con Authorization: Bearer <sesión de Supabase>.
// Respuesta: { fotoResultadoUrl, token } · o { codigo } (SESION_CADUCADA, SIN_PERMISO,
//   OPCION_APAGADA, DEMASIADAS_SIMULACIONES, SIN_FOTO, LEAD_NO_VALIDO, IA_NO_DISPONIBLE,
//   IA_SIN_SALDO, NO_SE_PUDO_SIMULAR…).
//
// Secretos (Supabase → Edge Functions → Secrets; nunca en el repositorio):
//   GEMINI_API_KEY  llave de la API de Gemini (Google AI Studio). La pone Carlos a mano.
//   GEMINI_MODELO   opcional; por defecto gemini-3.1-flash-image-preview.
// SUPABASE_URL, SUPABASE_ANON_KEY y SUPABASE_SERVICE_ROLE_KEY los pone Supabase solo.
// Desplegar con verify_jwt = false: la sesión se comprueba aquí mismo.
// =====================================================================

const CORS = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
  'Access-Control-Allow-Headers': 'content-type, apikey, authorization, x-client-info',
  'Access-Control-Max-Age': '86400',
};
const BUCKET = 'suelos';
const MAX_FOTO = 8 * 1024 * 1024;
const MATERIALES = [
  'tarima laminada', 'tarima vinílica LVT', 'tarima vinílica SPC', 'tarima multicapa',
  'tarima de madera maciza', 'tarima exterior WPC',
];

function respuesta(status: number, cuerpo: unknown) {
  return new Response(JSON.stringify(cuerpo), { status, headers: { ...CORS, 'Content-Type': 'application/json' } });
}
function fallo(codigo: string, status = 400) { return respuesta(status, { codigo }); }

function aBase64(bytes: Uint8Array): string {
  let binario = '';
  for (let i = 0; i < bytes.length; i += 0x8000) binario += String.fromCharCode(...bytes.subarray(i, i + 0x8000));
  return btoa(binario);
}

// Código corto sin 0/O/1/l/i, igual que el panel (resultado_token del lead).
function codigoCorto(longitud: number): string {
  const letras = 'abcdefghjkmnpqrstuvwxyz23456789';
  const b = new Uint32Array(longitud);
  crypto.getRandomValues(b);
  return Array.from(b, (x) => letras[x % letras.length]).join('');
}

async function rpc(url: string, apikey: string, token: string, nombre: string, cuerpo: unknown): Promise<unknown> {
  const r = await fetch(`${url}/rest/v1/rpc/${nombre}`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json', apikey, Authorization: 'Bearer ' + token },
    body: JSON.stringify(cuerpo),
  });
  const texto = await r.text();
  if (!r.ok) {
    let codigo = 'ERROR_SERVIDOR';
    try { const m = String(JSON.parse(texto).message || ''); if (/^[A-Z_]+$/.test(m)) codigo = m; } catch (_) { /* sin JSON */ }
    if (r.status === 401) codigo = 'SESION_CADUCADA';
    if (codigo === 'ERROR_SERVIDOR') console.error(nombre, r.status, texto);
    throw new Error(codigo);
  }
  return texto ? JSON.parse(texto) : null;
}

export async function atender(req: Request): Promise<Response> {
  if (req.method === 'OPTIONS') return new Response(null, { status: 204, headers: CORS });
  if (req.method !== 'POST') return fallo('METODO', 405);

  const url = Deno.env.get('SUPABASE_URL');
  const anon = Deno.env.get('SUPABASE_ANON_KEY');
  const clave = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY');
  const gemini = Deno.env.get('GEMINI_API_KEY');
  const modelo = (Deno.env.get('GEMINI_MODELO') || 'gemini-3.1-flash-image-preview').trim();
  if (!url || !anon || !clave) { console.error('Faltan las variables de Supabase'); return fallo('ERROR_SERVIDOR', 500); }
  if (!gemini) { console.error('Falta el secreto GEMINI_API_KEY'); return fallo('IA_NO_DISPONIBLE', 503); }

  const m = (req.headers.get('authorization') || '').match(/^Bearer\s+(\S+)$/i);
  if (!m || m[1] === anon || m[1] === clave || m[1].startsWith('sb_')) return fallo('SESION_CADUCADA', 401);
  const sesion = m[1];

  let datos: { lead?: unknown; material?: unknown };
  try { datos = await req.json(); } catch (_) { return fallo('FALTAN_DATOS'); }
  const lead = Number(datos.lead);
  const material = typeof datos.material === 'string' ? datos.material : '';
  if (!Number.isInteger(lead) || lead <= 0 || !MATERIALES.includes(material)) return fallo('DATOS_NO_VALIDOS');

  // 1. Permiso (la base apunta la simulación y devuelve la foto del cliente)
  let simulacion: number, negocio: number, fotoUrl: string;
  try {
    const p = await rpc(url, anon, sesion, 'simulacion_ia_permiso_suelos', { p_lead: lead, p_material: material }) as
      { simulacion: number; negocio: number; foto_url: string };
    simulacion = Number(p.simulacion); negocio = Number(p.negocio); fotoUrl = String(p.foto_url || '');
  } catch (e) {
    const codigo = e instanceof Error ? e.message : 'ERROR_SERVIDOR';
    return fallo(codigo, codigo === 'ERROR_SERVIDOR' ? 500 : (codigo === 'SESION_CADUCADA' ? 401 : 403));
  }
  const prefijo = `${url}/storage/v1/object/public/${BUCKET}/`;
  if (!fotoUrl.startsWith(prefijo) || !/^[A-Za-z0-9:/._-]+$/.test(fotoUrl)) return fallo('SIN_FOTO');

  try {
    // 2. Foto del cliente
    const rf = await fetch(fotoUrl);
    if (!rf.ok) return fallo('SIN_FOTO');
    const foto = new Uint8Array(await rf.arrayBuffer());
    if (foto.length > MAX_FOTO) return fallo('ARCHIVO_GRANDE', 413);
    const mime = (rf.headers.get('content-type') || 'image/jpeg').split(';')[0];

    // 3. Gemini: cambiar solo el suelo (la misma instrucción que se usa a mano)
    const prompt = `Reemplaza únicamente el suelo de esta fotografía por ${material}, manteniendo exactamente iguales las paredes, los muebles, la iluminación, la perspectiva y todo lo demás de la habitación. El resultado debe ser fotorrealista. El suelo nuevo debe llenar por completo el área visible de suelo, sin bordes, marcos ni márgenes en blanco alrededor de la imagen generada.`;
    const rg = await fetch(`https://generativelanguage.googleapis.com/v1beta/models/${encodeURIComponent(modelo)}:generateContent`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json', 'x-goog-api-key': gemini },
      body: JSON.stringify({ contents: [{ role: 'user', parts: [{ inlineData: { mimeType: mime, data: aBase64(foto) } }, { text: prompt }] }] }),
    });
    if (!rg.ok) {
      console.error('Gemini', rg.status, await rg.text());
      return fallo(rg.status === 429 ? 'IA_SIN_SALDO' : 'NO_SE_PUDO_SIMULAR', 502);
    }
    const g = await rg.json();
    const partes = g?.candidates?.[0]?.content?.parts || [];
    const imagen = partes.find((p: { inlineData?: { data?: string } }) => p.inlineData?.data);
    if (!imagen) return fallo('NO_SE_PUDO_SIMULAR', 502);
    const salidaMime = String(imagen.inlineData.mimeType || 'image/png');
    const extension = salidaMime.includes('png') ? 'png' : salidaMime.includes('webp') ? 'webp' : 'jpg';
    const salida = Uint8Array.from(atob(imagen.inlineData.data), (c) => c.charCodeAt(0));

    // 4. Guardar y apuntarla en el lead
    const token = codigoCorto(10);
    const ruta = `simulaciones/${negocio}-${codigoCorto(16)}.${extension}`;
    const rs = await fetch(`${url}/storage/v1/object/${BUCKET}/${ruta}`, {
      method: 'POST',
      headers: { Authorization: 'Bearer ' + clave, apikey: clave, 'Content-Type': salidaMime, 'Cache-Control': '31536000', 'x-upsert': 'false' },
      body: salida,
    });
    if (!rs.ok) { console.error('Storage', rs.status, await rs.text()); return fallo('ERROR_SERVIDOR', 500); }
    const fotoResultadoUrl = `${url}/storage/v1/object/public/${BUCKET}/${ruta}`;
    await rpc(url, clave, clave, 'simulacion_ia_hecha_suelos', { p_simulacion: simulacion, p_url: fotoResultadoUrl, p_token: token });
    return respuesta(200, { fotoResultadoUrl, token });
  } catch (e) {
    console.error('simulacion-suelos', e);
    return fallo('ERROR_SERVIDOR', 500);
  }
}

Deno.serve(atender);

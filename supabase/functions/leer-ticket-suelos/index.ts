// =====================================================================
// SueloPro · Edge Function «leer-ticket-suelos» (v1.27, 7 dic 2026)
// ---------------------------------------------------------------------
// Lee con IA (Claude) la foto del ticket o la factura de una compra y devuelve
// la tienda, la fecha y las líneas (artículo del almacén, cantidad y lo pagado)
// para rellenar «🧾 Nueva compra». No guarda nada en el almacén: el panel
// enseña lo leído y la persona lo confirma con «Guardar compra».
//
// 1. Comprueba la sesión y pregunta a la base si puede leer (public.leer_ticket_permiso_suelos:
//    opción «leer_tickets» encendida por la plataforma, almacén encendido, permiso
//    comprar_material y tope de 30 al día / 300 al mes). La base apunta la lectura.
// 2. Pide a la base los artículos del almacén de la empresa (public.almacen_suelos),
//    para que la IA diga a cuál corresponde cada línea.
// 3. Manda la foto a Claude y devuelve el JSON. Apunta los tokens gastados
//    (public.ticket_leido_suelos, solo con la clave de servicio).
//
// Petición: POST con la foto en crudo (image/jpeg | png | webp, máx. 5 MB) y
//   Authorization: Bearer <sesión de Supabase>.
// Respuesta: { proveedor, nif, fecha, total, lineas: [{ descripcion, cantidad, importe,
//   articulo_id, seguro }] }  ·  o { codigo } (SESION_CADUCADA, SIN_PERMISO, OPCION_APAGADA,
//   DEMASIADAS_LECTURAS, NO_ES_TICKET, ARCHIVO_NO_VALIDO, IA_NO_DISPONIBLE…).
//
// Secretos (Supabase → Edge Functions → Secrets): ANTHROPIC_API_KEY (la llave de IA, la pone
// Carlos a mano; nunca en el repositorio). Opcional: MODELO_TICKETS para cambiar de modelo.
// SUPABASE_URL, SUPABASE_ANON_KEY y SUPABASE_SERVICE_ROLE_KEY los pone Supabase solo.
// Desplegar con verify_jwt = false: la sesión se comprueba aquí mismo.
// =====================================================================

import Anthropic from 'npm:@anthropic-ai/sdk@1.18.0';
import { encodeBase64 } from 'jsr:@std/encoding@1/base64';

const CORS = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
  'Access-Control-Allow-Headers': 'content-type, apikey, authorization, x-client-info',
  'Access-Control-Max-Age': '86400',
};
const MAX_BYTES = 5 * 1024 * 1024;
const MIMES = ['image/jpeg', 'image/png', 'image/webp'] as const;
type Mime = typeof MIMES[number];

function respuesta(status: number, cuerpo: unknown) {
  return new Response(JSON.stringify(cuerpo), { status, headers: { ...CORS, 'Content-Type': 'application/json' } });
}
function fallo(codigo: string, status = 400) { return respuesta(status, { codigo }); }

function esDelTipo(b: Uint8Array, mime: string): boolean {
  if (b.length < 16) return false;
  if (mime === 'image/jpeg') return b[0] === 0xFF && b[1] === 0xD8 && b[2] === 0xFF;
  if (mime === 'image/png') return b[0] === 0x89 && b[1] === 0x50 && b[2] === 0x4E && b[3] === 0x47;
  if (mime === 'image/webp') return b[0] === 0x52 && b[1] === 0x49 && b[2] === 0x46 && b[3] === 0x46 && b[8] === 0x57 && b[9] === 0x45;
  return false;
}

// Llama a una función de la base con la sesión de quien lee (así la base sabe quién es).
async function rpcComo(url: string, anon: string, token: string, nombre: string): Promise<unknown> {
  const r = await fetch(`${url}/rest/v1/rpc/${nombre}`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json', apikey: anon, Authorization: 'Bearer ' + token },
    body: '{}',
  });
  const texto = await r.text();
  if (!r.ok) {
    let codigo = 'ERROR_SERVIDOR';
    try { const m = String(JSON.parse(texto).message || ''); if (/^[A-Z_]+$/.test(m)) codigo = m; } catch (_) { /* sin JSON */ }
    if (r.status === 401) codigo = 'SESION_CADUCADA';
    if (codigo === 'ERROR_SERVIDOR') console.error(nombre, r.status, texto);
    throw new Error(codigo);
  }
  return JSON.parse(texto);
}

async function apuntarTokens(url: string, clave: string, lectura: number, entrada: number, salida: number, ok: boolean) {
  try {
    await fetch(`${url}/rest/v1/rpc/ticket_leido_suelos`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json', apikey: clave, Authorization: 'Bearer ' + clave },
      body: JSON.stringify({ p_lectura: lectura, p_entrada: entrada, p_salida: salida, p_ok: ok }),
    });
  } catch (e) { console.error('ticket_leido_suelos', e); }
}

// Lo que la IA debe devolver (salida estructurada: siempre este JSON).
const ESQUEMA = {
  type: 'object',
  additionalProperties: false,
  required: ['es_ticket', 'proveedor', 'nif', 'fecha', 'total', 'lineas'],
  properties: {
    es_ticket: { type: 'boolean' },
    proveedor: { type: ['string', 'null'] },
    nif: { type: ['string', 'null'] },
    fecha: { type: ['string', 'null'] },
    total: { type: ['number', 'null'] },
    lineas: {
      type: 'array',
      items: {
        type: 'object',
        additionalProperties: false,
        required: ['descripcion', 'cantidad', 'importe', 'articulo_id', 'seguro'],
        properties: {
          descripcion: { type: 'string' },
          cantidad: { type: 'number' },
          importe: { type: ['number', 'null'] },
          articulo_id: { type: ['integer', 'null'] },
          seguro: { type: 'boolean' },
        },
      },
    },
  },
};

const INSTRUCCIONES = `Lees fotos de tickets y facturas de compra de una empresa española de instalación de suelos (tarima, laminado, vinílico).
Devuelve:
- es_ticket: false si la foto no es un ticket ni una factura de compra (y el resto vacío).
- proveedor: el nombre de la tienda o empresa que vende, tal como sale (sin «S.L.» si sobra). nif: su NIF/CIF si se lee.
- fecha: la fecha de la compra en formato AAAA-MM-DD (los tickets españoles ponen día/mes/año). null si no se lee.
- total: el total pagado, IVA incluido.
- lineas: una por producto comprado (no las líneas de IVA, subtotal, cambio, forma de pago ni descuentos sueltos).
  · descripcion: el producto tal como sale, en limpio.
  · cantidad: las unidades compradas (1 si no se indica).
  · importe: lo pagado por esa línea CON IVA. Si el ticket da los precios sin IVA, súmale su IVA para que la suma
    de las líneas sea el total. Si un descuento afecta a una línea, réstaselo.
  · articulo_id: el id del artículo del almacén de la lista que es ese mismo producto (por ejemplo «Adhesivo MS» o
    «cartucho MS-55» → Adhesivo de rodapié; «cola blanca» → Cola de madera). null si ninguno lo es.
  · seguro: true solo si estás seguro de la cantidad, del importe y del artículo elegido (o de que no hay ninguno).
    false si algo se lee mal o el artículo es dudoso.
No inventes: si un dato no se lee, déjalo en null y pon seguro en false.`;

export async function atender(req: Request): Promise<Response> {
  if (req.method === 'OPTIONS') return new Response(null, { status: 204, headers: CORS });
  if (req.method !== 'POST') return fallo('METODO', 405);

  const url = Deno.env.get('SUPABASE_URL');
  const anon = Deno.env.get('SUPABASE_ANON_KEY');
  const clave = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY');
  const llaveIA = Deno.env.get('ANTHROPIC_API_KEY');
  if (!url || !anon || !clave) { console.error('Faltan las variables de Supabase'); return fallo('ERROR_SERVIDOR', 500); }
  if (!llaveIA) { console.error('Falta el secreto ANTHROPIC_API_KEY'); return fallo('IA_NO_DISPONIBLE', 503); }

  const m = (req.headers.get('authorization') || '').match(/^Bearer\s+(\S+)$/i);
  if (!m || m[1] === anon || m[1] === clave || m[1].startsWith('sb_')) return fallo('SESION_CADUCADA', 401);
  const token = m[1];

  const mime = (req.headers.get('content-type') || '').split(';')[0].trim().toLowerCase();
  if (!(MIMES as readonly string[]).includes(mime)) return fallo('ARCHIVO_NO_VALIDO');
  if (Number(req.headers.get('content-length') || '0') > MAX_BYTES) return fallo('ARCHIVO_GRANDE', 413);
  let bytes: Uint8Array;
  try { bytes = new Uint8Array(await req.arrayBuffer()); } catch (_) { return fallo('FALTAN_DATOS'); }
  if (bytes.length > MAX_BYTES) return fallo('ARCHIVO_GRANDE', 413);
  if (!esDelTipo(bytes, mime)) return fallo('ARCHIVO_NO_VALIDO');

  let lectura: number;
  let articulos: { id: number; nombre: string; unidad: string }[] = [];
  try {
    const p = await rpcComo(url, anon, token, 'leer_ticket_permiso_suelos') as { lectura: number };
    lectura = Number(p.lectura);
    const alm = await rpcComo(url, anon, token, 'almacen_suelos') as { articulos?: { id: number; nombre: string; unidad: string }[] };
    articulos = (alm.articulos || []).map((a) => ({ id: Number(a.id), nombre: String(a.nombre), unidad: String(a.unidad || '') }));
  } catch (e) {
    const codigo = e instanceof Error ? e.message : 'ERROR_SERVIDOR';
    return fallo(codigo, codigo === 'ERROR_SERVIDOR' ? 500 : (codigo === 'SESION_CADUCADA' ? 401 : 403));
  }

  const modelo = (Deno.env.get('MODELO_TICKETS') || 'claude-opus-5-5').trim();
  const lista = articulos.length
    ? articulos.map((a) => `${a.id}: ${a.nombre} (${a.unidad})`).join('\n')
    : '(la empresa no tiene artículos)';

  const client = new Anthropic({ apiKey: llaveIA, maxRetries: 1, timeout: 55_000 });
  let entrada = 0, salida = 0;
  try {
    const peticion = {
      model: modelo,
      max_tokens: 8000,
      system: INSTRUCCIONES,
      output_config: { effort: 'low' as const, format: { type: 'json_schema' as const, schema: ESQUEMA } },
      messages: [{
        role: 'user' as const,
        content: [
          { type: 'image' as const, source: { type: 'base64' as const, media_type: mime as Mime, data: encodeBase64(bytes) } },
          { type: 'text' as const, text: `Artículos del almacén de la empresa (id: nombre (unidad)):\n${lista}\n\nLee este ticket.` },
        ],
      }],
    };
    // Si la IA rechaza la petición por precaución, que la reintente otro modelo (Haiku no lo admite).
    const res = modelo.startsWith('claude-haiku')
      ? await client.messages.create(peticion)
      : await client.beta.messages.create({ ...peticion, betas: ['server-side-fallback-2026-07-01'], fallbacks: 'default' });
    entrada = res.usage.input_tokens || 0;
    salida = res.usage.output_tokens || 0;
    if (res.stop_reason === 'refusal' || res.stop_reason === 'max_tokens') {
      console.error('Lectura sin terminar', res.stop_reason);
      await apuntarTokens(url, clave, lectura, entrada, salida, false);
      return fallo('NO_SE_PUDO_LEER', 422);
    }
    const bloque = res.content.find((b) => b.type === 'text');
    const datos = JSON.parse(bloque && 'text' in bloque ? bloque.text : '{}');
    await apuntarTokens(url, clave, lectura, entrada, salida, !!datos.es_ticket);
    if (!datos.es_ticket) return fallo('NO_ES_TICKET', 422);
    const ids = new Set(articulos.map((a) => a.id));
    const numero = (x: unknown) => (typeof x === 'number' && Number.isFinite(x) ? Math.round(x * 100) / 100 : null);
    const fecha = typeof datos.fecha === 'string' && /^\d{4}-\d{2}-\d{2}$/.test(datos.fecha) ? datos.fecha : null;
    return respuesta(200, {
      proveedor: typeof datos.proveedor === 'string' ? datos.proveedor.slice(0, 120) : null,
      nif: typeof datos.nif === 'string' ? datos.nif.slice(0, 20) : null,
      fecha,
      total: numero(datos.total),
      lineas: (Array.isArray(datos.lineas) ? datos.lineas : []).slice(0, 40).map((l: Record<string, unknown>) => {
        const id = typeof l.articulo_id === 'number' && ids.has(l.articulo_id) ? l.articulo_id : null;
        const cantidad = numero(l.cantidad);
        return {
          descripcion: String(l.descripcion || '').slice(0, 120),
          cantidad: cantidad && cantidad > 0 ? cantidad : 1,
          importe: numero(l.importe),
          articulo_id: id,
          seguro: l.seguro === true && (id !== null || l.articulo_id === null),
        };
      }),
    });
  } catch (e) {
    await apuntarTokens(url, clave, lectura, entrada, salida, false);
    if (e instanceof Anthropic.AuthenticationError || e instanceof Anthropic.PermissionDeniedError) {
      console.error('Llave de IA no válida o sin saldo', e.message);
      return fallo('IA_NO_DISPONIBLE', 503);
    }
    if (e instanceof Anthropic.RateLimitError) { console.error('IA saturada', e.message); return fallo('IA_OCUPADA', 503); }
    if (e instanceof Anthropic.APIError) { console.error('IA', e.status, e.message); return fallo('IA_NO_DISPONIBLE', 503); }
    console.error('leer-ticket', e);
    return fallo('NO_SE_PUDO_LEER', 422);
  }
}

Deno.serve(atender);

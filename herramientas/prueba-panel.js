// Prueba del panel en Chromium a 390 px con la base simulada (sin tocar Supabase).
// Uso: node herramientas/prueba-panel.js   (Playwright ya está en el contenedor de Claude).
// Copiar este archivo a la carpeta temporal y cambiar el final: PERM (dueño o permisos del rol), obras, PEND, MAT…
// Las capturas van a la carpeta CAP.
const { chromium } = require('playwright');
const fs = require('fs'), path = require('path');
const ROOT=path.join(__dirname,'..'); const CAP=process.env.CAP||'/tmp';
const hace = d => new Date(Date.now() - d*86400000).toISOString();
const iso = d => { const x=new Date(Date.now()+d*86400000); return x.getFullYear()+'-'+String(x.getMonth()+1).padStart(2,'0')+'-'+String(x.getDate()).padStart(2,'0'); };
const PD={cliente:'Roble Dos',tipoSuelo:'laminada',colocacion:'espiga',m2:'50',chkRodapie:true,rodapieMetros:'40',chkMarcos:true,marcosCant:'4'};
let obras=[
 {id:19,nombre:'Avenida de la Paz 75 - Roble 2',cliente:'Roble Dos',direccion:'Av Paz 75',estado:'en_proceso',ingreso:6000,created_at:hace(3),instaladores_ids:['u1'],presupuesto_datos:PD,material_previsto:null,fecha_inicio:iso(0),fecha_fin:iso(5)},
 {id:23,nombre:'Calle Nueva 2',cliente:'Ana',estado:'aceptado',ingreso:900,created_at:hace(5),instaladores_ids:['u1'],presupuesto_datos:{tipoSuelo:'laminada',m2:'30'},material_previsto:null,fecha_inicio:iso(3),fecha_fin:iso(5)}
];
const envios={19:[{id:1,created_at:hace(0.1),fecha:iso(0),autor:'Carlos',empieza:true,lineas:[
  {nombre:'Tarima laminada',cantidad:58,unidad:'m²',proveedor:true},{nombre:'Cola de madera',cantidad:5,unidad:'botes',articulo_id:53,articulo:'Cola de madera'},{nombre:'Rodapié',cantidad:20,unidad:'ml',articulo_id:14,articulo:'Rodapié'}]}]};
let MAT={19:{activo:true,articulos:[
  {articulo_id:53,articulo:'Cola de madera',unidad:'botes',del_almacen:5,comprado:0,volvio:0,en_obra:5},
  {articulo_id:14,articulo:'Rodapié',unidad:'ml',del_almacen:20,comprado:0,volvio:0,en_obra:20},
  {articulo_id:9,articulo:'Adhesivo de rodapié',unidad:'cartuchos',del_almacen:0,comprado:4,volvio:1,en_obra:3}],
  compras:[{compra:'c1',fecha:iso(0),proveedor:'Ferretería El Martillo',ticket_url:'https://x.supabase.co/t.jpg',autor:'Juan',lineas:[{articulo:'Adhesivo de rodapié',cantidad:4,unidad:'cartuchos'}]}]},
  23:{activo:true,articulos:[],compras:[]}};
let SINFECHA=false; let PEND=[{id:72,proyecto_id:19,proyecto:'Avenida de la Paz 75 - Roble 2',categoria:'Otro',nota:'Llamar para elegir color',fecha:iso(-1),resuelto:false,created_at:hace(1)},{id:70,proyecto_id:19,proyecto:'Avenida de la Paz 75 - Roble 2',categoria:'Comprar',nota:'2 rollos de cinta de carrocero',resuelto:false,created_at:hace(0.2)},{id:71,proyecto_id:19,proyecto:'Avenida de la Paz 75 - Roble 2',categoria:'Pedir material',nota:'4 cartuchos de adhesivo',resuelto:false,created_at:hace(0.3)}]; let upd=[], creados=[];
let COMPRAS=[]; let PERM={es_dueno:true,permisos:[]}, PUEDE_COMPRAR=true, sinMat=false, compra=null;
const ARTS=[{id:53,nombre:'Cola de madera',unidad:'botes',stock:3},{id:9,nombre:'Adhesivo de rodapié',unidad:'cartuchos',stock:8},{id:14,nombre:'Rodapié',unidad:'ml',stock:100},{id:16,nombre:'Sellador acrílico',unidad:'cartuchos',stock:5},{id:54,nombre:'Masilla al agua',unidad:'botes',stock:5},{id:15,nombre:'Perfiles / platinas',unidad:'uds',stock:10},{id:12,nombre:'Manta aislante',unidad:'m²',stock:20}];
(async()=>{
  const browser=await chromium.launch();
  const ctx=await browser.newContext({viewport:{width:390,height:844},deviceScaleFactor:2,isMobile:true,hasTouch:true,serviceWorkers:'block'});
  const page=await ctx.newPage(); const errores=[];
  page.on('pageerror',e=>errores.push(String(e)));
  await page.route('**/*', async route=>{
    const url=new URL(route.request().url());
    if(url.hostname==='suelos.test'){ const f=path.join(ROOT,url.pathname); return fs.existsSync(f)?route.fulfill({path:f}):route.fulfill({status:404,body:''}); }
    if(url.hostname.endsWith('supabase.co')){
      if(url.pathname.endsWith('/functions/v1/leer-ticket-suelos')){
        await new Promise(r=>setTimeout(r,300));
        return route.fulfill({status:200,contentType:'application/json',body:JSON.stringify({proveedor:'Leroy Merlin',fecha:iso(0),total:14,lineas:[
          {descripcion:'ADHESIVO MS TURBO 290ML',cantidad:2,importe:8,articulo_id:9,seguro:true},
          {descripcion:'CINTA CARROCERO 48MM',cantidad:3,importe:6,articulo_id:null,seguro:false}]})});
      }
      if(url.pathname.includes('/functions/')) return route.fulfill({status:200,contentType:'application/json',body:'{"url":"https://x.supabase.co/storage/v1/object/public/suelos/obras/t.jpg"}'});
      const nombre=(url.pathname.match(/rpc\/(\w+)/)||[])[1]; const c=JSON.parse(route.request().postData()||'{}'); let body=[];
      if(nombre==='yo_suelos') body={id:'u1',nombre:'Juan',activo:true,es_dueno:PERM.es_dueno,rol_id:1,roles:{permisos:PERM.permisos},permisos:PERM.permisos,empresa:{nombre:'El Roble',slug:'x'}};
      else if(nombre==='listar_suelos'){ const f=c.p_filtro||{}; const fl=a=>a.filter(x=>Object.keys(f).every(k=>String(x[k])===String(f[k])));
        if(c.p_tabla==='proyectos') body=fl(obras); else if(c.p_tabla==='ajustes') body=[{id:1,merma_pct:10,merma_espiga_pct:15,consumos:null}];
        else if(c.p_tabla==='pendientes') body=fl(PEND).filter(x=>!x.resuelto); else if(c.p_tabla==='gastos') body=PERM.es_dueno?fl([{id:5,proyecto_id:19,concepto:'Pegante en el chino',categoria:'Pegante',importe:12,fecha:iso(-1)},{id:6,proyecto_id:19,concepto:'Gasolina',categoria:'Transporte',importe:30,fecha:iso(-1)}]):[]; }
      else if(nombre==='actualizar_suelos'){ upd.push([c.p_tabla,c.p_filtro,c.p_cambios]); if(c.p_tabla==='pendientes'){ const x=PEND.find(y=>String(y.id)===String(c.p_filtro.id)); if(x) Object.assign(x,c.p_cambios); body=[x]; } else body=[Object.assign({id:1},c.p_cambios)]; }
      else if(nombre==='crear_suelos'){ if(SINFECHA && c.p_datos.fecha) return route.fulfill({status:400,contentType:'application/json',body:JSON.stringify({message:'CAMPO_NO_VALIDO'})}); creados.push([c.p_tabla,c.p_datos]); body={id:99}; }
      else if(nombre==='almacen_suelos') body={activo:true,puede_comprar:PUEDE_COMPRAR,ve_precios:PUEDE_COMPRAR,leer_tickets:true,articulos:ARTS};
      else if(nombre==='material_obra_suelos') body={activo:true,revisado:true,articulos:(MAT[c.p_proyecto]||{articulos:[]}).articulos.map(a=>({articulo_id:a.articulo_id,articulo:a.articulo,unidad:a.unidad,salio:a.del_almacen+a.comprado,volvio:a.volvio,en_obra:a.en_obra}))};
      else if(nombre==='material_de_obra_suelos'){ if(sinMat) return route.fulfill({status:404,contentType:'application/json',body:JSON.stringify({code:'PGRST202',message:'no existe'})}); body=MAT[c.p_proyecto]; }
      else if(nombre==='coste_almacen_obras_suelos') body=[]; else if(nombre==='compras_recientes_suelos') body=PUEDE_COMPRAR?COMPRAS:[];
      else if(nombre==='envios_obra_suelos') body=envios[c.p_proyecto]||[];
      else if(nombre==='compra_almacen_suelos'){ compra=c.p_datos; body={compra:'c2',lineas:c.p_datos.lineas.length,total:14};
        MAT[19].compras.push({compra:'c2',fecha:iso(0),proveedor:'Leroy Merlin',autor:'Juan',lineas:[{articulo:'Adhesivo de rodapié',cantidad:2,unidad:'cartuchos'},{articulo:'Cinta carrocero 48mm',cantidad:3,unidad:'rollos'}]});
        MAT[19].articulos.push({articulo_id:60,articulo:'Cinta carrocero 48mm',unidad:'rollos',del_almacen:0,comprado:3,volvio:0,en_obra:3}); }
      return route.fulfill({status:200,contentType:'application/json',body:JSON.stringify(body)});
    }
    if(/fonts|cdnjs/.test(url.hostname)) return route.continue();
    return route.fulfill({status:404,body:''});
  });
  await page.addInitScript(()=>{ localStorage.setItem('suelopro_sesion_v1', JSON.stringify({access_token:'x',refresh_token:'y',expires_at:Math.floor(Date.now()/1000)+3600,user:{id:'u1'}})); });
  const ev=(f,a)=>page.evaluate(f,a);
  const txt=sel=>ev(s=>{const g=document.querySelector(s); return g?g.innerText.replace(/\s*\n+\s*/g,' | '):null;},sel);
  const abrir=async(id,pest)=>{ await ev((p)=>localStorage.setItem('fichaObraPestana',p),pest||'obra'); await ev(()=>irAVista('proyectos')); await page.waitForTimeout(900); await ev((id)=>abrirProyectoDetalle(proyectosVista.find(p=>p.id===id)),id); await page.waitForTimeout(1500); };
  // Ejemplo: abrir la obra 19 como dueño y como instalador y guardar una captura de cada uno.
  for (const [quien, perm] of [['dueno', {es_dueno:true,permisos:[]}], ['instalador', {es_dueno:false,permisos:['cambiar_estado_proyecto']}]]){
    PERM = perm;
    await page.goto('https://suelos.test/panel.html'); await page.waitForTimeout(2000);
    await abrir(19, 'obra');
    await page.screenshot({path: path.join(CAP, 'prueba-' + quien + '.png')});
    console.log(quien, await txt('#grupoDatosObra'));
  }
  console.log('ERRORES', errores);
  await browser.close();
})();

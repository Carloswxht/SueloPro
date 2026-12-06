#!/usr/bin/env python3
"""Crea la app propia de una empresa de SueloPro (icono y nombre al instalarla en el móvil).

Uso:  python3 herramientas/app-empresa.py <slug> "<Nombre de la empresa>" <logo.png> <#fondo> [carpeta-salida]

Deja en clientes/<slug>/ (o en la carpeta indicada):
  manifest.json, icon-192.png, icon-512.png, icon-maskable-512.png, apple-touch-icon.png, favicon-32.png
El logo se centra sobre el color de fondo dado (normalmente el tono oscuro de su diseño),
con margen para que Android no lo recorte. Después, en la base: tema.app = true
(public.plataforma_tema_empresa_suelos). Sin eso el panel sigue con el icono de SueloPro.
"""
import json, re, sys
from pathlib import Path
from PIL import Image

def icono(logo, lado, fondo, margen):
    lienzo = Image.new('RGBA', (lado, lado), fondo)
    hueco = int(lado * (1 - 2 * margen))
    copia = logo.copy()
    copia.thumbnail((hueco, hueco), Image.LANCZOS)
    lienzo.alpha_composite(copia, ((lado - copia.width) // 2, (lado - copia.height) // 2))
    return lienzo.convert('RGB')

def nombre_corto(nombre):
    # Bajo el icono caben unos 15 letras: el nombre entero si cabe; si no, las palabras enteras que quepan.
    if len(nombre) <= 15:
        return nombre
    corto = ''
    for palabra in nombre.split():
        if len((corto + ' ' + palabra).strip()) > 15:
            break
        corto = (corto + ' ' + palabra).strip()
    return corto or nombre[:15]

def main():
    if len(sys.argv) < 5:
        sys.exit(__doc__)
    slug, nombre, ruta_logo, fondo = sys.argv[1:5]
    if not re.fullmatch(r'[a-z0-9][a-z0-9-]{1,39}', slug):
        sys.exit('El slug no es válido')
    if not re.fullmatch(r'#[0-9A-Fa-f]{6}', fondo):
        sys.exit('El fondo debe ser #RRGGBB')
    salida = Path(sys.argv[5]) if len(sys.argv) > 5 else Path(__file__).resolve().parent.parent / 'clientes' / slug
    salida.mkdir(parents=True, exist_ok=True)
    logo = Image.open(ruta_logo).convert('RGBA')
    color = tuple(int(fondo[i:i + 2], 16) for i in (1, 3, 5)) + (255,)
    icono(logo, 192, color, 0.12).save(salida / 'icon-192.png', optimize=True)
    icono(logo, 512, color, 0.12).save(salida / 'icon-512.png', optimize=True)
    icono(logo, 512, color, 0.22).save(salida / 'icon-maskable-512.png', optimize=True)
    icono(logo, 180, color, 0.12).save(salida / 'apple-touch-icon.png', optimize=True)
    icono(logo, 32, color, 0.06).save(salida / 'favicon-32.png', optimize=True)
    base = '/clientes/' + slug + '/'
    manifest = {
        'id': '/panel.html?empresa=' + slug,
        'name': nombre[:45],
        'short_name': nombre_corto(nombre),
        'description': 'Panel de ' + nombre,
        'start_url': '/panel.html?empresa=' + slug,
        'scope': '/',
        'display': 'standalone',
        'orientation': 'portrait',
        'background_color': fondo.upper(),
        'theme_color': fondo.upper(),
        'icons': [
            {'src': base + 'icon-192.png', 'sizes': '192x192', 'type': 'image/png', 'purpose': 'any'},
            {'src': base + 'icon-512.png', 'sizes': '512x512', 'type': 'image/png', 'purpose': 'any'},
            {'src': base + 'icon-maskable-512.png', 'sizes': '512x512', 'type': 'image/png', 'purpose': 'maskable'}
        ]
    }
    (salida / 'manifest.json').write_text(json.dumps(manifest, ensure_ascii=False, indent=2) + '\n', encoding='utf-8')
    print('Hecho en', salida)

if __name__ == '__main__':
    main()

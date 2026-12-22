"""
Captura las pantallas clave del sistema para el manual de usuario.
Usa URLs reales sacadas de apps/*/urls.py y viewport fijo 1440x900
para que todas las capturas tengan el mismo aspect-ratio
(indispensable para calibrar las marcas de color sobre los botones).
"""
from playwright.sync_api import sync_playwright
from pathlib import Path
import re, sys

ROOT = Path(r'c:/xampp/htdocs/structure')
OUT  = ROOT / 'docs' / 'capturas'
OUT.mkdir(parents=True, exist_ok=True)
BASE = 'http://127.0.0.1:8000'

VP = {'width': 1440, 'height': 900}

# Rol → (user, pass, prefix, rutas). {pid} se reemplaza por proyecto_id activo.
ROLES = [
    ('Harris', 'harris1999', 'jo', [
        ('dashboard',       '/proyecto/{pid}/dashboard/'),
        ('presupuesto',     '/presupuesto/proyecto/{pid}/'),
        ('req_lista',       '/requerimientos/proyecto/{pid}/'),
        ('req_crear',       '/requerimientos/proyecto/{pid}/nuevo/'),
        ('req_bandeja',     '/requerimientos/proyecto/{pid}/bandeja-entrada/'),
        ('req_vs',          '/requerimientos/proyecto/{pid}/vs-atenciones/'),
        ('almacen',         '/almacen/proyecto/{pid}/'),
        ('stock',           '/almacen/proyecto/{pid}/stock/'),
        ('maquinaria',      '/maquinaria/proyecto/{pid}/'),
        ('cuadrilla',       '/maquinaria/proyecto/{pid}/registro/'),
        ('configuracion',   '/configuracion/'),
        ('catalogo',        '/catalogo/'),
    ]),
    ('logistica', 'logistica123', 'log', [
        ('dashboard',          '/logistica/proyecto/{pid}/'),
        ('req_por_atender',    '/logistica/proyecto/{pid}/requerimientos/por-atender/'),
        ('req_aprobados',      '/logistica/proyecto/{pid}/requerimientos/aprobados/'),
        ('req_anulados',       '/logistica/proyecto/{pid}/requerimientos/anulados/'),
        ('req_historial',      '/logistica/proyecto/{pid}/requerimientos/historial/'),
        ('almacen_log',        '/logistica/proyecto/{pid}/almacen/'),
        ('compras',            '/logistica/proyecto/{pid}/compras/'),
        ('compras_eliminadas', '/logistica/proyecto/{pid}/compras/eliminadas/'),
        ('guias',              '/logistica/proyecto/{pid}/guias/'),
        ('guia_crear',         '/logistica/proyecto/{pid}/guias/nueva/'),
        ('proveedores',        '/logistica/proyecto/{pid}/proveedores/'),
        ('transportistas',     '/logistica/transportistas/'),
        ('abastecimiento',     '/logistica/proyecto/{pid}/abastecimiento/'),
    ]),
    ('almacen', 'almacen123', 'alm', [
        ('dashboard',       '/almacen/proyecto/{pid}/almacenero/'),
        ('req_solicitar',   '/requerimientos/proyecto/{pid}/solicitar/'),
        ('req_lista',       '/requerimientos/proyecto/{pid}/'),
        ('guias',           '/almacen/proyecto/{pid}/guias/'),
        ('entradas',        '/almacen/proyecto/{pid}/entradas/'),
        ('salidas',         '/almacen/proyecto/{pid}/salidas/'),
        ('stock',           '/almacen/proyecto/{pid}/stock/'),
        ('consumo',         '/almacen/proyecto/{pid}/consumo/'),
    ]),
]


def login_y_proyecto(page, user, passwd):
    page.goto(f'{BASE}/login/?next=/', wait_until='domcontentloaded')
    page.fill('input[name="username"]', user)
    page.fill('input[name="password"]', passwd)
    page.click('button[type="submit"]')
    page.wait_for_load_state('networkidle')
    # Detectar proyecto_id del URL (cualquier /proyecto/<N>/)
    m = re.search(r'/proyecto[s]?/(\d+)/', page.url)
    return m.group(1) if m else '1'


def capturar(page, url, path_out):
    try:
        page.goto(f'{BASE}{url}', wait_until='networkidle', timeout=25000)
    except Exception as e:
        print(f'  WARN navegación {url}: {e}', file=sys.stderr)
    try:
        page.screenshot(path=str(path_out))
        s = path_out.stat().st_size
        print(f'  {"MINI " if s < 30000 else "    "}{path_out.name}  ({s//1024} KB)')
    except Exception as e:
        print(f'  ERROR captura {url}: {e}', file=sys.stderr)


def main():
    # Limpiar capturas previas (para no mezclar con las 404 del intento anterior)
    for old in OUT.glob('*.png'):
        if old.name.startswith(('00_', '01_', '02_', '03_', '04_', '05_',
                                '06_', '07_', '08_', '09_', '10_', '11_',
                                '12_', '13_', '14_', '15_')):
            try: old.unlink()
            except Exception: pass

    with sync_playwright() as p:
        browser = p.chromium.launch()
        for user, passwd, prefix, rutas in ROLES:
            print(f'\n=== {user} / {prefix} ===')
            ctx = browser.new_context(viewport=VP)
            page = ctx.new_page()
            pid = login_y_proyecto(page, user, passwd)
            print(f'  login URL={page.url}   proyecto_id={pid}')
            # Landing (lo que vi al entrar)
            page.screenshot(path=str(OUT / f'00_{prefix}_landing.png'))
            for i, (slug, url_tpl) in enumerate(rutas, start=1):
                url = url_tpl.replace('{pid}', pid)
                capturar(page, url, OUT / f'{i:02d}_{prefix}_{slug}.png')
            ctx.close()
        browser.close()
    print('\nListo. Capturas en:', OUT)


if __name__ == '__main__':
    main()

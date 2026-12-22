"""
Genera INFORME_DISEÑO.html a partir de schema_meta.json
"""
import json, html
from pathlib import Path
from datetime import date

ROOT = Path(r'c:/xampp/htdocs/structure')
META = ROOT / 'docs' / 'schema_meta.json'
OUT  = ROOT / 'INFORME_DISEÑO.html'

data = json.loads(META.read_text(encoding='utf-8'))
tablas = data['tablas']
m2m    = data['relaciones_m2m']

# Agrupar por app
por_app = {}
for t in tablas:
    por_app.setdefault(t['app'], []).append(t)

APP_INFO = {
    'proyectos':     ('Proyectos',       '#2563EB', 'Proyecto activo, miembros del equipo.'),
    'presupuesto':   ('Presupuesto',     '#0891B2', 'Presupuestos, partidas (árbol 5 niveles), insumos, ACU.'),
    'requerimientos':('Requerimientos',  '#7C3AED', 'REQ y REQA, detalles, historial de revisión.'),
    'almacen':       ('Almacén',         '#D97706', 'Entradas, salidas, cotizaciones, OC legacy.'),
    'logistica':     ('Logística',       '#DC2626', 'Guías de remisión, proveedores, transportistas, OC nuevas.'),
    'maquinaria':    ('Maquinaria',      '#059669', 'Equipos, cuadrillas, personal, asistencia, partes diarios.'),
    'catalogo':      ('Catálogo',        '#0E7490', 'Productos maestros compartidos.'),
    'configuracion': ('Configuración',   '#475569', 'Empresa, roles, usuarios, unidades, cargos.'),
    'registro':      ('Registro',        '#CA8A04', 'Log de actividad y notificaciones.'),
    'api':           ('API móvil',       '#334155', 'Cola de sincronización mobile.'),
}

ORDEN_APPS = ['proyectos', 'presupuesto', 'requerimientos', 'almacen',
              'logistica', 'maquinaria', 'catalogo', 'configuracion',
              'registro', 'api']

HOY = date.today().strftime('%d / %m / %Y')


def esc(s):
    return html.escape(str(s or ''))


def render_tabla(t):
    color = APP_INFO.get(t['app'], ('', '#64748B', ''))[1]
    campos_rows = []
    for c in t['campos']:
        if c['tipo_raw'] == 'ManyToManyField':
            continue
        tipo = c['tipo']
        if c['tipo'] == 'varchar' and c['max_length']:
            tipo = f'varchar({c["max_length"]})'
        if c['tipo'] == 'decimal' and c['decimal']:
            tipo = f'dec({c["decimal"]["max_digits"]},{c["decimal"]["decimal_places"]})'
        # Modificadores
        mods = []
        if c['pk']:     mods.append('<span class="mod pk">PK</span>')
        if c['unique'] and not c['pk']: mods.append('<span class="mod uq">UQ</span>')
        if not c['null'] and not c['pk']: mods.append('<span class="mod req">·</span>')
        if c['fk']:
            mods.append(f'<span class="mod fk">→ {esc(c["fk"]["table"])}</span>')
        notas = esc(c['verbose']) if c['verbose'] and c['verbose'].lower() != c['nombre'].lower() else ''
        if c['default'] not in (None, '', 'None'):
            notas = (notas + '  ' if notas else '') + f'<em>def={esc(c["default"])}</em>'
        if 'choices' in c:
            opts = ' / '.join(v for v, _ in c['choices'][:6])
            if len(c['choices']) > 6:
                opts += '…'
            notas = (notas + '  ' if notas else '') + f'<span class="choices">[{esc(opts)}]</span>'
        campos_rows.append(
            f'<tr><td class="col-n">{esc(c["columna"])}</td>'
            f'<td class="col-t">{esc(tipo)}</td>'
            f'<td class="col-m">{"".join(mods)}</td>'
            f'<td class="col-d">{notas}</td></tr>'
        )
    return f'''
    <article class="tbl" style="--app-color: {color}">
      <header>
        <div>
          <code class="tname">{esc(t["tabla"])}</code>
          <span class="mname">{esc(t["modelo"])}</span>
        </div>
        <span class="tdoc">{esc(t["doc"])}</span>
      </header>
      <table>
        <thead><tr><th>Columna</th><th>Tipo</th><th></th><th>Notas</th></tr></thead>
        <tbody>{"".join(campos_rows)}</tbody>
      </table>
    </article>
    '''


def render_app(app_label, tabs):
    nombre, color, desc = APP_INFO.get(app_label, (app_label, '#64748B', ''))
    tablas_html = '\n'.join(render_tabla(t) for t in tabs)
    return f'''
    <section class="app-sec" id="app-{app_label}">
      <h3 style="--app-color: {color}">
        <span class="app-chip" style="background: {color}">{esc(nombre)}</span>
        <span class="app-count">{len(tabs)} tablas</span>
      </h3>
      <p class="app-desc">{esc(desc)}</p>
      {tablas_html}
    </section>
    '''


# ---------- HTML completo ----------
body_apps = ''
for app_label in ORDEN_APPS:
    if app_label in por_app:
        body_apps += render_app(app_label, por_app[app_label])

# Resumen / índice de módulos
index_items = ''
for app_label in ORDEN_APPS:
    if app_label in por_app:
        n = len(por_app[app_label])
        name, color, _ = APP_INFO.get(app_label, (app_label, '#64748B', ''))
        index_items += (
            f'<li><a href="#app-{app_label}"><span class="dot" style="background:{color}"></span>'
            f'{esc(name)} <span class="tn">{n}</span></a></li>'
        )

total_tablas = len(tablas)
total_campos = sum(len([c for c in t['campos'] if c['tipo_raw'] != 'ManyToManyField']) for t in tablas)
total_fks = sum(1 for t in tablas for c in t['campos'] if c['fk'])

HTML = f'''<!DOCTYPE html>
<html lang="es">
<head>
<meta charset="UTF-8">
<title>Informe Diseño Inted</title>
<style>
  :root {{
    --bg: #F6F8FB; --surface: #FFFFFF; --border: #E2E8F0; --border-2: #CBD5E1;
    --divider: #EEF2F7; --text: #0B1B36; --text-soft: #3C4A63; --text-muted: #64748B;
    --brand: #0B2A57; --brand-2: #16366E; --accent: #2563EB; --accent-soft: #DBEAFE;
    --go:#16A34A; --warn:#CA8A04; --stop:#DC2626;
    color-scheme: light;
  }}
  * {{ box-sizing: border-box; font-family: Arial, Helvetica, sans-serif !important; }}
  html, body {{ margin: 0; padding: 0; }}
  body {{ font-size: 11pt; line-height: 1.5; color: var(--text); background: var(--bg); }}

  .cover {{
    background:
      radial-gradient(1200px 500px at 85% -20%, rgba(37,99,235,.25), transparent 60%),
      radial-gradient(900px 400px at -10% 110%, rgba(11,42,87,.5), transparent 55%),
      linear-gradient(180deg, var(--brand) 0%, var(--brand-2) 100%);
    color: #F2F6FD; padding: 72px 28px 56px;
  }}
  .cover-inner {{ max-width: 960px; margin: 0 auto; }}
  .brand-mark {{ display: inline-flex; align-items: center; gap: 14px; margin-bottom: 44px; }}
  .brand-glyph {{ width: 60px; height: 60px; background: #F8FBFF; color: var(--brand); display: grid; place-items: center; border-radius: 14px; font-size: 30px; font-weight: 700; }}
  .brand-wordmark {{ display: flex; flex-direction: column; line-height: 1; }}
  .brand-wordmark .name {{ font-size: 28px; font-weight: 700; color: #F8FBFF; }}
  .brand-wordmark .eirl {{ font-size: 11px; letter-spacing: 3px; color: #A5BEE7; margin-top: 4px; font-weight: 600; }}
  .cover-rule {{ height: 1px; background: linear-gradient(90deg, rgba(255,255,255,.4), rgba(255,255,255,0)); margin-bottom: 36px; }}
  .cover-title {{ font-weight: 700; font-size: 50pt; line-height: 1.02; letter-spacing: -1.5px; margin: 0 0 18px; color: #FFFFFF; }}
  .cover-title em {{ font-style: italic; color: #AAC2EE; font-weight: 400; }}
  .cover-sub {{ font-size: 14pt; color: #BCCAE5; text-transform: uppercase; letter-spacing: .6px; margin-bottom: 44px; }}
  .cover-meta {{ display: flex; gap: 28px; padding-top: 22px; border-top: 1px solid rgba(255,255,255,.12); font-size: 11pt; flex-wrap: wrap; }}
  .cover-meta dt {{ text-transform: uppercase; letter-spacing: 1.5px; font-size: 9pt; color: #7D96C4; margin-bottom: 4px; font-weight: 600; }}
  .cover-meta dd {{ margin: 0; color: #E4ECF9; font-weight: 500; }}

  .page {{ max-width: 1050px; margin: 0 auto; padding: 48px 28px 64px; }}

  h2 {{ font-size: 22pt; font-weight: 700; margin: 56px 0 10px; color: var(--text); }}
  h2 .lede {{ display: block; font-size: 10pt; color: var(--accent); text-transform: uppercase; letter-spacing: 1.5px; margin-bottom: 8px; font-weight: 700; }}
  h3 {{ font-size: 16pt; font-weight: 700; margin: 36px 0 10px; color: var(--text); display: flex; align-items: baseline; gap: 10px; padding-bottom: 8px; border-bottom: 2px solid var(--app-color, var(--border-2)); }}
  h4 {{ font-size: 12pt; margin: 24px 0 8px; font-weight: 700; color: var(--text); }}
  p {{ max-width: 72ch; }}
  code {{ background: var(--divider); color: var(--brand); padding: 1px 6px; border-radius: 4px; font-size: 10.5pt; font-weight: 600; }}

  .intro {{ padding: 24px 28px; background: var(--surface); border: 1px solid var(--border); border-left: 3px solid var(--accent); border-radius: 8px; margin-bottom: 32px; }}

  /* ── KPI tiles ── */
  .kpis {{ display: grid; grid-template-columns: repeat(4, 1fr); gap: 14px; margin: 18px 0 32px; }}
  .kpi {{ padding: 18px 16px; background: var(--surface); border: 1px solid var(--border); border-radius: 10px; }}
  .kpi .v {{ font-size: 28pt; font-weight: 800; color: var(--accent); line-height: 1; }}
  .kpi .l {{ font-size: 10pt; color: var(--text-muted); text-transform: uppercase; letter-spacing: 1px; margin-top: 6px; font-weight: 600; }}

  /* ── Módulos (índice) ── */
  .mods {{ display: grid; grid-template-columns: repeat(auto-fit, minmax(190px, 1fr)); gap: 10px; margin: 16px 0 30px; list-style: none; padding: 0; }}
  .mods a {{ display: flex; align-items: center; gap: 10px; padding: 12px 14px; background: var(--surface); border: 1px solid var(--border); border-radius: 8px; color: var(--text); text-decoration: none; font-weight: 600; font-size: 11.5pt; }}
  .mods .dot {{ width: 10px; height: 10px; border-radius: 50%; }}
  .mods .tn {{ margin-left: auto; font-size: 9.5pt; background: var(--divider); padding: 2px 8px; border-radius: 999px; color: var(--text-muted); font-weight: 700; }}

  /* ── Stack diagram ── */
  .stack {{ display: grid; grid-template-columns: 1fr 1fr; gap: 14px; margin: 16px 0 24px; }}
  .stack .layer {{ padding: 14px 16px; border: 1px solid var(--border); background: var(--surface); border-radius: 8px; font-size: 11pt; }}
  .stack .layer h5 {{ font-size: 9.5pt; text-transform: uppercase; letter-spacing: 1px; color: var(--text-muted); margin: 0 0 6px; font-weight: 700; }}
  .stack .layer b {{ color: var(--text); font-size: 11.5pt; }}
  .stack .layer p {{ margin: 4px 0 0; font-size: 10.5pt; color: var(--text-soft); }}

  /* ── Bloques de tabla ── */
  .app-sec {{ margin: 32px 0; }}
  .app-sec h3 .app-chip {{ display: inline-flex; align-items: center; padding: 3px 11px; border-radius: 999px; color: #fff; font-size: 11pt; font-weight: 700; letter-spacing: .3px; }}
  .app-sec h3 .app-count {{ font-size: 10pt; color: var(--text-muted); font-weight: 600; }}
  .app-desc {{ margin: 6px 0 16px; color: var(--text-soft); font-size: 10.5pt; }}

  .tbl {{ margin: 14px 0; background: var(--surface); border: 1px solid var(--border); border-left: 3px solid var(--app-color, var(--accent)); border-radius: 8px; overflow: hidden; }}
  .tbl header {{ display: flex; justify-content: space-between; align-items: center; padding: 10px 14px; background: var(--divider); font-size: 10pt; }}
  .tbl header .tname {{ font-weight: 700; font-size: 11pt; color: var(--brand); background: transparent; padding: 0; }}
  .tbl header .mname {{ margin-left: 10px; color: var(--text-muted); font-size: 10pt; font-weight: 500; }}
  .tbl header .tdoc {{ color: var(--text-muted); font-size: 10pt; font-style: italic; text-align: right; max-width: 55%; }}
  .tbl table {{ width: 100%; border-collapse: collapse; font-size: 10pt; }}
  .tbl th {{ background: var(--surface); color: var(--text-muted); font-size: 9pt; text-transform: uppercase; letter-spacing: .3px; text-align: left; padding: 6px 12px; border-bottom: 1px solid var(--border); font-weight: 700; }}
  .tbl td {{ padding: 6px 12px; border-bottom: 1px solid var(--divider); vertical-align: top; }}
  .tbl td.col-n {{ font-family: 'Consolas', monospace !important; color: var(--brand); font-weight: 600; width: 23%; }}
  .tbl td.col-t {{ color: var(--text-soft); font-size: 9.5pt; width: 15%; }}
  .tbl td.col-m {{ width: 20%; }}
  .tbl td.col-d {{ color: var(--text-soft); font-size: 9.5pt; }}
  .tbl tr:last-child td {{ border-bottom: 0; }}

  .mod {{ display: inline-block; padding: 1px 6px; border-radius: 3px; font-size: 8.5pt; font-weight: 700; margin-right: 3px; }}
  .mod.pk {{ background: #DBEAFE; color: #1D4ED8; }}
  .mod.uq {{ background: #DCFCE7; color: #166534; }}
  .mod.req {{ background: transparent; color: var(--stop); font-size: 12pt; }}
  .mod.fk {{ background: #FEF3C7; color: #92400E; font-family: 'Consolas', monospace !important; font-size: 8.5pt; }}
  .choices {{ color: #7E22CE; font-size: 9pt; }}

  .note {{ display: flex; gap: 14px; padding: 14px 18px; margin: 16px 0; border-radius: 8px; background: #FEF3C7; border-left: 4px solid var(--warn); font-size: 10.5pt; }}
  .note.info {{ background: var(--accent-soft); border-left-color: var(--accent); }}
  .note.ok   {{ background: #DCFCE7; border-left-color: var(--go); }}
  .note-icon {{ flex-shrink: 0; width: 22px; height: 22px; border-radius: 50%; background: var(--warn); color: #fff; display: grid; place-items: center; font-size: 11pt; font-weight: 700; }}
  .note.info .note-icon {{ background: var(--accent); }}

  .roles-tbl, .perm-tbl {{ width: 100%; border-collapse: collapse; font-size: 10.5pt; margin: 10px 0; background: var(--surface); border: 1px solid var(--border); border-radius: 8px; overflow: hidden; }}
  .roles-tbl th, .roles-tbl td, .perm-tbl th, .perm-tbl td {{ padding: 8px 12px; border-bottom: 1px solid var(--divider); text-align: left; vertical-align: top; }}
  .roles-tbl th, .perm-tbl th {{ background: var(--divider); font-size: 9.5pt; text-transform: uppercase; letter-spacing: .4px; color: var(--text-muted); font-weight: 700; }}

  .section-divider {{ height: 1px; background: linear-gradient(90deg, transparent, var(--border-2), transparent); margin: 48px 0; }}

  @page {{ size: A4; margin: 15mm 12mm; }}
  @media print {{
    body {{ background: #fff; }}
    .page {{ padding: 0; max-width: none; }}
    .cover {{ page-break-after: always; min-height: 230mm; display: flex; align-items: center; padding: 40mm 20mm; }}
    .cover-title {{ font-size: 42pt; }}
    .tbl {{ page-break-inside: avoid; break-inside: avoid; }}
    .kpi {{ page-break-inside: avoid; }}
    .app-sec {{ page-break-before: auto; }}
    h2, h3, h4 {{ page-break-after: avoid; }}
    .stack .layer {{ page-break-inside: avoid; }}
  }}
</style>
</head>
<body>

<section class="cover">
  <div class="cover-inner">
    <div class="brand-mark">
      <div class="brand-glyph">I</div>
      <div class="brand-wordmark">
        <span class="name">Inted</span>
        <span class="eirl">E · I · R · L</span>
      </div>
    </div>
    <div class="cover-rule"></div>
    <h1 class="cover-title">Informe de Diseño<br><em>del Sistema</em></h1>
    <p class="cover-sub">Arquitectura, modelo de datos y procesos</p>
    <dl class="cover-meta">
      <div><dt>Versión</dt><dd>v1.0</dd></div>
      <div><dt>Fecha de generación</dt><dd>{HOY}</dd></div>
      <div><dt>Módulos</dt><dd>{len(por_app)}</dd></div>
      <div><dt>Tablas</dt><dd>{total_tablas}</dd></div>
      <div><dt>Columnas</dt><dd>{total_campos}</dd></div>
    </dl>
  </div>
</section>

<div class="page">

  <div class="intro">
    <h2 style="margin-top:0">Alcance</h2>
    <p>Este documento describe el diseño técnico del sistema <strong>Inted</strong>: arquitectura, módulos, modelo de datos (todas las tablas con sus campos y relaciones), roles y permisos, y los procesos operativos. El diccionario de datos fue extraído automáticamente desde los modelos Django del proyecto, por lo que refleja el estado real del código, no una versión documentada.</p>
    <p>El archivo complementario <code>docs/schema.dbml</code> contiene el mismo esquema en formato <strong>DBML</strong>. Lo podés pegar en <a href="https://chartdb.io/">chartdb.io</a> o <a href="https://dbdiagram.io/">dbdiagram.io</a> para explorar el diagrama ER navegable: clickear una tabla y ver sus columnas y FKs, filtrar por módulo, exportar imagen.</p>
  </div>

  <div class="kpis">
    <div class="kpi"><div class="v">{total_tablas}</div><div class="l">Tablas</div></div>
    <div class="kpi"><div class="v">{total_campos}</div><div class="l">Columnas</div></div>
    <div class="kpi"><div class="v">{total_fks}</div><div class="l">Relaciones FK</div></div>
    <div class="kpi"><div class="v">{len(por_app)}</div><div class="l">Módulos</div></div>
  </div>

  <h2><span class="lede">Capítulo 1</span>Arquitectura técnica</h2>
  <p>El sistema está compuesto por dos frontends (web y móvil) sobre una misma API Django y PostgreSQL.</p>

  <div class="stack">
    <div class="layer"><h5>Backend</h5><b>Django 6.0.6 + DRF</b><p>Python 3.12. Servido por <code>Uvicorn</code> ASGI en puerto 8000. 10 apps modulares más API REST.</p></div>
    <div class="layer"><h5>Base de datos</h5><b>PostgreSQL</b><p>Base <code>ss_gestion</code> en localhost:5432. Credenciales vía <code>.env</code> (python-dotenv).</p></div>
    <div class="layer"><h5>Frontend web</h5><b>Django templates + Bootstrap 5.3.3</b><p>Bootstrap Icons 1.11.3 + Inter via CDN. Sin build step. Un único CSS propio (<code>static/css/main.css</code>).</p></div>
    <div class="layer"><h5>Frontend móvil</h5><b>Flutter 3.50 · Dart 3.14</b><p>Android. Autenticación vía Token DRF. Sincronización offline-first con sqflite + connectivity_plus.</p></div>
    <div class="layer"><h5>Proxy / estáticos</h5><b>Apache (XAMPP) puerto 80</b><p>Reverse proxy → app:8000. Sirve <code>/static/</code> y <code>/media/</code> directo. WhiteNoise como fallback.</p></div>
    <div class="layer"><h5>Integraciones externas</h5><b>Factiliza SUNAT</b><p>Lookup de RUC/DNI para proveedores y trabajadores. Expuesto via <code>POST /api/consulta-doc/</code>.</p></div>
  </div>

  <h2><span class="lede">Capítulo 2</span>Módulos del sistema</h2>
  <p>El código está dividido en <strong>{len(por_app)} apps Django</strong>. Cada módulo encapsula sus modelos, vistas, templates y URLs. La API REST (<code>apps/api</code>) expone lo que la app móvil necesita.</p>

  <ul class="mods">
    {index_items}
  </ul>

  <h2><span class="lede">Capítulo 3</span>Diccionario de datos</h2>
  <p>A continuación cada tabla del sistema con sus columnas, tipos y relaciones. Los símbolos:</p>
  <p style="margin:12px 0">
    <span class="mod pk">PK</span> clave primaria &nbsp;
    <span class="mod uq">UQ</span> única &nbsp;
    <span class="mod fk">→ tabla</span> clave foránea &nbsp;
    <span class="mod req">·</span> obligatoria (NOT NULL) &nbsp;
    <span class="choices">[A/B/C]</span> valores permitidos
  </p>

  {body_apps}

  <div class="section-divider"></div>

  <h2><span class="lede">Capítulo 4</span>Roles y permisos</h2>
  <p>El sistema usa un esquema de roles y permisos propio, implementado en <code>apps/configuracion/models.py</code>. Cada rol tiene una serie de permisos booleanos (~26) definidos en <code>GRUPOS_PERMISOS</code>. Los permisos se asignan al rol, el rol se asigna al usuario vía <code>PerfilUsuario</code>, y las vistas los consultan con <code>tiene(user, 'permiso')</code> de <code>config/permisos.py</code>.</p>

  <table class="roles-tbl">
    <thead><tr><th>Rol operativo</th><th>Permisos típicos</th><th>Alcance</th></tr></thead>
    <tbody>
      <tr>
        <td><strong>Superadmin</strong></td>
        <td>Bypass completo (<code>es_superadmin</code> o <code>is_superuser</code> de Django).</td>
        <td>Todos los proyectos. Sin restricciones.</td>
      </tr>
      <tr>
        <td><strong>Jefe de Obra</strong><br>(residente)</td>
        <td><code>puede_crear_requerimientos</code>, <code>puede_aprobar_requerimientos</code>, <code>puede_configurar_proyecto</code>, <code>puede_ver_presupuesto</code>, <code>puede_editar_presupuesto</code>, <code>puede_gestionar_personal</code>, <code>puede_ver_maquinaria</code>, <code>puede_ver_almacen</code>, <code>puede_ver_dashboard</code>.</td>
        <td>Proyectos donde es miembro.</td>
      </tr>
      <tr>
        <td><strong>Logística</strong></td>
        <td><code>puede_ver_logistica</code>, <code>puede_gestionar_logistica</code>, <code>puede_gestionar_cotizaciones_log</code>, <code>puede_gestionar_almacen_log</code>, <code>puede_revisar_reqs_log</code>.</td>
        <td>Puede ser por proyecto o cross-project según asignación.</td>
      </tr>
      <tr>
        <td><strong>Almacenero</strong></td>
        <td><code>puede_ver_almacen</code>, <code>puede_gestionar_entradas</code>, <code>puede_gestionar_salidas</code>, <code>puede_crear_requerimientos</code> (para solicitar al JO, no para Logística directa).</td>
        <td>Un proyecto.</td>
      </tr>
    </tbody>
  </table>

  <div class="note info">
    <div class="note-icon">i</div>
    <div><strong>Visibilidad de proyectos (<code>proyectos_visibles</code>).</strong> Superuser y roles con <code>acceso_todos_proyectos</code> ven todos. Un rol sin ese flag solo ve los proyectos donde el usuario está como <code>ProyectoMiembro</code>. <strong>Sin rol asignado = ve todo</strong> (default fail-open, deliberado).</div>
  </div>

  <h4>Context processors globales (siempre inyectados en templates)</h4>
  <table class="perm-tbl">
    <thead><tr><th>Nombre</th><th>Qué inyecta</th></tr></thead>
    <tbody>
      <tr><td><code>proyecto_activo</code></td><td>El <code>Proyecto</code> seleccionado en <code>request.session['proyecto_id']</code>.</td></tr>
      <tr><td><code>permisos_usuario</code></td><td>Dict <code>{{"permiso": bool}}</code> → disponible en templates como <code>{{{{ permisos.puede_x }}}}</code>.</td></tr>
      <tr><td><code>notif_no_leidas</code></td><td>Contador para la campana del topbar.</td></tr>
      <tr><td><code>req_enviados_count</code></td><td>Contador de REQ en estado <span style="color:#1D4ED8">ENVIADO</span>, badge del sidebar.</td></tr>
    </tbody>
  </table>

  <div class="section-divider"></div>

  <h2><span class="lede">Capítulo 5</span>Procesos operativos</h2>
  <p>Los algoritmos de operación (flujos del Jefe de Obra, Logística y Almacén, diagrama swim-lane del ciclo del material y máquina de estados del requerimiento) viven en el documento complementario <code>DIAGRAMAS_PROCESOS.pdf</code> (misma carpeta). Resumen de los flujos principales:</p>

  <div class="stack">
    <div class="layer"><h5>Jefe de Obra</h5><b>Crea / aprueba requerimientos</b><p>Dos caminos: crear REQ propio (BORRADOR → ENVIADO) o aprobar solicitudes del Almacenero (SOLICITADO → ENVIADO).</p></div>
    <div class="layer"><h5>Logística</h5><b>Revisa → cotiza → emite guía</b><p>APROBADO → COTIZADO → genera guía EN_TRANSITO (descuenta cupo).</p></div>
    <div class="layer"><h5>Almacenero</h5><b>Recepciona · despacha · solicita</b><p>Tres caminos: recibir guía (sube stock), nueva atención (baja stock), solicitar al JO.</p></div>
    <div class="layer"><h5>Invariantes clave</h5><b>Dos contadores</b><p>Cupo del presupuesto (<code>InsumoPresupuesto.cantidad</code>) se descuenta al generar guía. Stock físico (<code>sum(entradas)−sum(salidas)</code>) se recalcula con signals.</p></div>
  </div>

  <h2><span class="lede">Capítulo 6</span>API REST para la app móvil</h2>
  <p>El módulo <code>apps/api</code> expone los endpoints que consume la app Flutter. Autenticación por Token de DRF. Todas las URLs cuelgan de <code>/api/</code> y están scopeadas por proyecto donde corresponde.</p>

  <table class="perm-tbl">
    <thead><tr><th>Grupo</th><th>Endpoints principales</th></tr></thead>
    <tbody>
      <tr><td><strong>Auth</strong></td><td><code>POST /auth/token/</code> · <code>GET /me/</code> · <code>GET /perfil/</code></td></tr>
      <tr><td><strong>Proyectos</strong></td><td><code>GET /proyectos/</code> · <code>POST /proyectos/crear/</code> · <code>GET/PATCH /proyectos/{{id}}/</code></td></tr>
      <tr><td><strong>Presupuesto</strong></td><td><code>GET /proyectos/{{id}}/insumos/</code> · <code>presupuesto-resumen/</code> · <code>avance-fisico/</code></td></tr>
      <tr><td><strong>Requerimientos</strong></td><td><code>GET/POST /proyectos/{{id}}/requerimientos/</code> · <code>req-bandeja/</code> · aprobar/anular/editar/cotizar</td></tr>
      <tr><td><strong>Almacén</strong></td><td><code>entradas/</code> · <code>salidas/</code> · <code>stock/</code> · <code>consumo/</code> · recepción de guías + crear salida</td></tr>
      <tr><td><strong>Logística</strong></td><td><code>cotizaciones/</code> · <code>compras/</code> · <code>guias/</code> · <code>proveedores/</code> (con buscar/toggle/eliminar) · reportes</td></tr>
      <tr><td><strong>Cuadrilla</strong></td><td><code>trabajadores/</code> · <code>cuadrillas/</code> · <code>asistencias/</code> · <code>cargos/</code> · resumen mes</td></tr>
      <tr><td><strong>Catálogos</strong></td><td><code>consulta-doc/</code> (SUNAT Factiliza) · <code>catalogo/productos/</code> · <code>empresa/</code></td></tr>
    </tbody>
  </table>

  <div class="section-divider"></div>

  <h2><span class="lede">Anexo</span>Cómo abrir el ER navegable</h2>
  <ol>
    <li>Abrí <a href="https://chartdb.io/">chartdb.io</a> en el navegador (sin registro necesario).</li>
    <li>Elegí <strong>New Diagram → Import SQL / DBML</strong>.</li>
    <li>Abrí <code>docs/schema.dbml</code> con el Bloc de Notas, copiá todo (Ctrl+A, Ctrl+C) y pegalo.</li>
    <li>El sistema genera el diagrama ER con las {total_tablas} tablas. Podés arrastrar, filtrar, exportar a PNG/SVG.</li>
  </ol>
  <p>Alternativa: <a href="https://dbdiagram.io/">dbdiagram.io</a> (misma mecánica, requiere cuenta gratuita para guardar).</p>

  <div class="note ok">
    <div class="note-icon" style="background:var(--go)">✓</div>
    <div>Este informe se regenera automáticamente corriendo <code>venv/Scripts/python.exe docs/inspeccionar_modelos.py</code> + <code>docs/generar_informe.py</code>. Siempre refleja el estado real del código.</div>
  </div>

</div>

</body>
</html>
'''

OUT.write_text(HTML, encoding='utf-8')
print(f'OK  {OUT.name}  ({OUT.stat().st_size // 1024} KB, {total_tablas} tablas documentadas)')

"""
Inspecciona los modelos Django del sistema y genera:
  1. docs/schema.dbml       — importable en chartdb.io / dbdiagram.io
  2. docs/schema_meta.json  — estructura normalizada usada por el informe
"""
import os, sys, json, django
from pathlib import Path

ROOT = Path(r'c:/xampp/htdocs/structure')
sys.path.insert(0, str(ROOT))
os.environ.setdefault('DJANGO_SETTINGS_MODULE', 'config.settings')
django.setup()

from django.apps import apps  # noqa: E402

OUT_DBML = ROOT / 'docs' / 'schema.dbml'
OUT_JSON = ROOT / 'docs' / 'schema_meta.json'

# Mapa de internal types Django → tipos genéricos/DBML
TYPE_MAP = {
    'AutoField':         'integer',
    'BigAutoField':      'bigint',
    'IntegerField':      'integer',
    'BigIntegerField':   'bigint',
    'PositiveIntegerField':     'integer',
    'PositiveSmallIntegerField':'integer',
    'SmallIntegerField': 'smallint',
    'CharField':         'varchar',
    'SlugField':         'varchar',
    'EmailField':        'varchar',
    'URLField':          'varchar',
    'TextField':         'text',
    'BooleanField':      'boolean',
    'DateField':         'date',
    'DateTimeField':     'datetime',
    'TimeField':         'time',
    'DecimalField':      'decimal',
    'FloatField':        'float',
    'FileField':         'varchar',
    'ImageField':        'varchar',
    'ForeignKey':        'integer',
    'OneToOneField':     'integer',
    'ManyToManyField':   '',
    'JSONField':         'jsonb',
}

APPS_INCLUIR = {
    'proyectos', 'presupuesto', 'requerimientos', 'almacen',
    'logistica', 'maquinaria', 'catalogo', 'configuracion',
    'registro', 'api',
}

ESCAPAR_DBML = {'order', 'user', 'group', 'default', 'index'}


def nombre_tabla_dbml(name):
    return f'"{name}"' if name in ESCAPAR_DBML else name


def extraer_campo(f):
    """Datos de un campo del modelo."""
    it = f.get_internal_type()
    tipo = TYPE_MAP.get(it, it.lower())
    info = {
        'nombre':    f.name,
        'columna':   f.column if hasattr(f, 'column') else f.name,
        'tipo':      tipo,
        'tipo_raw':  it,
        'pk':        getattr(f, 'primary_key', False),
        'unique':    getattr(f, 'unique', False),
        'null':      getattr(f, 'null', False),
        'blank':     getattr(f, 'blank', False),
        'default':   None,
        'help':      getattr(f, 'help_text', '') or '',
        'verbose':   str(getattr(f, 'verbose_name', '')),
        'fk':        None,
        'max_length': getattr(f, 'max_length', None),
        'decimal':   None,
    }
    if hasattr(f, 'has_default') and f.has_default():
        try:
            info['default'] = str(f.get_default())[:64]
        except Exception:
            info['default'] = None
    if it in ('ForeignKey', 'OneToOneField'):
        rm = f.remote_field.model
        info['fk'] = {
            'app':   rm._meta.app_label,
            'model': rm.__name__,
            'table': rm._meta.db_table,
            'field': f.remote_field.field_name if hasattr(f.remote_field, 'field_name') else 'id',
            'on_delete': f.remote_field.on_delete.__name__ if hasattr(f.remote_field.on_delete, '__name__') else '',
        }
    if it == 'DecimalField':
        info['decimal'] = {'max_digits': f.max_digits, 'decimal_places': f.decimal_places}
    if getattr(f, 'choices', None):
        info['choices'] = [(str(v), str(l)) for v, l in f.choices]
    return info


def main():
    modelos_info = []
    relaciones_m2m = []  # para generar tablas join en DBML
    for model in apps.get_models():
        app_label = model._meta.app_label
        if app_label not in APPS_INCLUIR:
            continue
        tabla = {
            'app':     app_label,
            'modelo':  model.__name__,
            'tabla':   model._meta.db_table,
            'doc':     (model.__doc__ or '').strip().split('\n')[0] if model.__doc__ else '',
            'verbose': str(model._meta.verbose_name),
            'campos':  [],
        }
        for f in model._meta.get_fields():
            if f.many_to_many and hasattr(f, 'field') is False:
                # Campo M2M definido en este modelo
                try:
                    through = f.remote_field.through
                    if through._meta.auto_created:
                        relaciones_m2m.append({
                            'from': model._meta.db_table,
                            'to':   f.related_model._meta.db_table,
                            'nombre': f.name,
                            'through_table': through._meta.db_table,
                        })
                except Exception:
                    pass
                continue
            if not hasattr(f, 'get_internal_type'):
                continue  # relaciones reversas
            if f.auto_created and not f.concrete:
                continue
            tabla['campos'].append(extraer_campo(f))
        modelos_info.append(tabla)

    # Ordenar por app y nombre
    modelos_info.sort(key=lambda t: (t['app'], t['modelo']))

    # --- JSON meta ---
    OUT_JSON.parent.mkdir(exist_ok=True)
    with OUT_JSON.open('w', encoding='utf-8') as f:
        json.dump({
            'tablas': modelos_info,
            'relaciones_m2m': relaciones_m2m,
        }, f, ensure_ascii=False, indent=2)

    # --- DBML ---
    lineas = [
        '// Esquema del sistema Inted (generado automáticamente desde los modelos Django)',
        '// Importalo en https://chartdb.io/ o https://dbdiagram.io/ para ver el ER navegable.',
        '',
    ]
    # Agrupar por app y escribir en bloques separados con comentario
    apps_vistas = set()
    for t in modelos_info:
        if t['app'] not in apps_vistas:
            apps_vistas.add(t['app'])
            lineas.append(f'// ==== app: {t["app"]} ====')
            lineas.append('')
        tn = nombre_tabla_dbml(t['tabla'])
        header_doc = ''
        if t['doc']:
            header_doc = f' [note: "{t["doc"][:80].replace(chr(34), chr(39))}"]'
        lineas.append(f'Table {tn}{header_doc} {{')
        for c in t['campos']:
            if c['tipo_raw'] == 'ManyToManyField':
                continue
            tipo = c['tipo'] or 'varchar'
            if tipo == 'varchar' and c['max_length']:
                tipo = f'varchar({c["max_length"]})'
            if tipo == 'decimal' and c['decimal']:
                tipo = f'decimal({c["decimal"]["max_digits"]},{c["decimal"]["decimal_places"]})'
            modif = []
            if c['pk']:     modif.append('pk')
            if c['pk'] and c['tipo_raw'] in ('AutoField', 'BigAutoField'):
                modif.append('increment')
            if c['unique'] and not c['pk']: modif.append('unique')
            if not c['null'] and not c['pk']: modif.append('not null')
            if c['fk']:
                ref_tabla = nombre_tabla_dbml(c['fk']['table'])
                modif.append(f'ref: > {ref_tabla}.{c["fk"]["field"]}')
            m = f' [{", ".join(modif)}]' if modif else ''
            lineas.append(f'  {c["columna"]} {tipo}{m}')
        lineas.append('}')
        lineas.append('')

    # Relaciones M2M
    if relaciones_m2m:
        lineas.append('// ==== Relaciones M2M (tablas pivote auto-generadas por Django) ====')
        lineas.append('')
        for rel in relaciones_m2m:
            lineas.append(f'// {rel["from"]} ↔ {rel["to"]}  (through: {rel["through_table"]})')
            lineas.append(f'Ref: {nombre_tabla_dbml(rel["from"])}.id <> {nombre_tabla_dbml(rel["to"])}.id')
        lineas.append('')

    OUT_DBML.write_text('\n'.join(lineas), encoding='utf-8')
    print(f'OK  {OUT_DBML.name}  ({len(lineas)} líneas, {len(modelos_info)} tablas)')
    print(f'OK  {OUT_JSON.name}  ({OUT_JSON.stat().st_size // 1024} KB)')


if __name__ == '__main__':
    main()

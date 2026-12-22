from django.urls import path

from . import views

app_name = 'api'

urlpatterns = [
    path('auth/token/',                                views.obtener_token,         name='obtener_token'),
    path('me/',                                        views.me,                    name='me'),
    path('proyectos/',                                 views.listar_proyectos,      name='listar_proyectos'),
    path('proyectos/<int:proyecto_id>/insumos/',       views.listar_insumos,        name='listar_insumos'),
    path('proyectos/<int:proyecto_id>/requerimientos/', views.listar_requerimientos, name='listar_requerimientos'),
    path('proyectos/<int:proyecto_id>/requerimientos/crear/', views.crear_requerimiento, name='crear_requerimiento'),
    path('requerimientos/<int:pk>/',                   views.detalle_requerimiento, name='detalle_requerimiento'),
    path('requerimientos/<int:pk>/editar/',            views.actualizar_requerimiento, name='actualizar_requerimiento'),
    path('requerimientos/<int:pk>/eliminar/',          views.eliminar_requerimiento, name='eliminar_requerimiento'),
    path('requerimientos/<int:pk>/aprobar/',           views.aprobar_requerimiento,    name='aprobar_requerimiento'),
    path('requerimientos/<int:pk>/anular/',            views.anular_requerimiento,     name='anular_requerimiento'),
    path('requerimientos/<int:pk>/saldo-cotizable/',   views.saldo_cotizable_req,      name='saldo_cotizable_req'),
    path('requerimientos/<int:pk>/cotizar/',           views.crear_cotizacion_desde_req, name='crear_cotizacion_desde_req'),

    # Maquinaria
    path('maquinarias/',                               views.listar_maquinarias,    name='listar_maquinarias'),
    path('proyectos/<int:proyecto_id>/registros-maquinaria/',
         views.listar_registros_maquinaria, name='listar_registros_maquinaria'),
    path('proyectos/<int:proyecto_id>/registros-maquinaria/crear/',
         views.crear_registro_maquinaria,   name='crear_registro_maquinaria'),

    # Dashboard y consultas de presupuesto / stock
    path('proyectos/<int:proyecto_id>/dashboard/',     views.dashboard_proyecto,    name='dashboard_proyecto'),
    path('proyectos/<int:proyecto_id>/insumos/<int:pk>/', views.detalle_insumo,     name='detalle_insumo'),
    path('proyectos/<int:proyecto_id>/stock/',         views.listar_stock,          name='listar_stock'),

    # Personal / Asistencia
    path('proyectos/<int:proyecto_id>/trabajadores/',  views.listar_trabajadores,   name='listar_trabajadores'),
    path('proyectos/<int:proyecto_id>/trabajadores/crear/', views.crear_trabajador, name='crear_trabajador'),
    path('trabajadores/<int:pk>/',                     views.detalle_trabajador,    name='detalle_trabajador'),
    path('trabajadores/<int:pk>/editar/',              views.editar_trabajador,     name='editar_trabajador'),
    path('trabajadores/<int:pk>/dar-baja/',            views.dar_baja_trabajador,   name='dar_baja_trabajador'),
    path('trabajadores/<int:pk>/reactivar/',           views.reactivar_trabajador,  name='reactivar_trabajador'),
    path('proyectos/<int:proyecto_id>/asistencias/',   views.asistencias_del_dia,   name='asistencias_del_dia'),
    path('proyectos/<int:proyecto_id>/asistencias/crear/', views.marcar_asistencia, name='marcar_asistencia'),
    path('proyectos/<int:proyecto_id>/asistencias/masivo/',
         views.asistencia_registrar_masivo, name='asistencia_registrar_masivo'),

    # Cuadrilla: resumen con todo lo que necesita la pantalla mobile
    path('proyectos/<int:proyecto_id>/cuadrilla-resumen/',
         views.cuadrilla_resumen,     name='cuadrilla_resumen'),

    # Cuadrillas (frentes de trabajo)
    path('proyectos/<int:proyecto_id>/cuadrillas/',       views.listar_cuadrillas, name='listar_cuadrillas'),
    path('proyectos/<int:proyecto_id>/cuadrillas/crear/', views.crear_cuadrilla,   name='crear_cuadrilla'),
    path('cuadrillas/<int:pk>/',                          views.detalle_cuadrilla, name='detalle_cuadrilla'),

    # Cargos (TipoPersonal) — catálogo global
    path('cargos/',                                    views.listar_cargos,         name='listar_cargos'),
    path('cargos/crear/',                              views.crear_cargo,           name='crear_cargo'),
    path('cargos/<int:pk>/eliminar/',                  views.eliminar_cargo,        name='eliminar_cargo'),

    # Log de actividad
    path('actividad/',                                 views.listar_actividad,      name='listar_actividad'),

    # Configuración de empresa (branding + datos)
    path('empresa/',                                   views.get_empresa,           name='get_empresa'),
    path('empresa/editar/',                            views.editar_empresa,        name='editar_empresa'),

    # Proyecto: ficha, edición y creación
    path('proyectos/crear/',                           views.crear_proyecto,        name='crear_proyecto'),
    path('proyectos/<int:proyecto_id>/',               views.detalle_proyecto,      name='detalle_proyecto'),
    path('proyectos/<int:proyecto_id>/editar/',        views.editar_proyecto,       name='editar_proyecto'),

    # Catálogo global de productos
    path('catalogo/productos/',                        views.listar_productos,      name='listar_productos'),
    path('catalogo/productos/crear/',                  views.crear_producto,        name='crear_producto'),
    path('catalogo/productos/<int:pk>/editar/',        views.editar_producto,       name='editar_producto'),

    # Almacén: Entradas
    path('proyectos/<int:proyecto_id>/entradas/',      views.listar_entradas,       name='listar_entradas'),
    path('entradas/<int:pk>/',                         views.detalle_entrada,       name='detalle_entrada'),

    # Almacén: Recepción de guías (Almacenero)
    path('proyectos/<int:proyecto_id>/almacen/guias/',
         views.almacen_guias_lista,     name='almacen_guias_lista'),
    path('almacen/guias/<int:pk>/recepcion/',
         views.almacen_guia_recepcion,  name='almacen_guia_recepcion'),
    path('almacen/guias/<int:pk>/recepcionar/',
         views.almacen_guia_recepcionar, name='almacen_guia_recepcionar'),

    # Almacén: Salidas
    path('proyectos/<int:proyecto_id>/salidas/',       views.listar_salidas,        name='listar_salidas'),
    path('proyectos/<int:proyecto_id>/salidas/crear/', views.crear_salida,          name='crear_salida'),
    path('proyectos/<int:proyecto_id>/salidas/insumos-buscar/',
         views.salida_insumos_buscar,                  name='salida_insumos_buscar'),
    path('proyectos/<int:proyecto_id>/salidas/trabajadores-buscar/',
         views.salida_trabajadores_buscar,             name='salida_trabajadores_buscar'),
    path('salidas/<int:pk>/',                          views.detalle_salida,        name='detalle_salida'),

    # Almacén: Cotizaciones (listar/detalle + acciones aprobar/rechazar)
    path('proyectos/<int:proyecto_id>/cotizaciones/',  views.listar_cotizaciones,   name='listar_cotizaciones'),
    path('cotizaciones/<int:pk>/',                     views.detalle_cotizacion,    name='detalle_cotizacion'),
    path('cotizaciones/<int:pk>/aprobar/',             views.aprobar_cotizacion,    name='aprobar_cotizacion'),
    path('cotizaciones/<int:pk>/rechazar/',            views.rechazar_cotizacion,   name='rechazar_cotizacion'),

    # Almacén: Órdenes de compra (solo lectura)
    path('proyectos/<int:proyecto_id>/oc/',            views.listar_oc,             name='listar_oc'),
    path('oc/<int:pk>/',                               views.detalle_oc,            name='detalle_oc'),

    # Dashboards específicos por rol
    path('proyectos/<int:proyecto_id>/dashboard-logistica/',
         views.dashboard_logistica,   name='dashboard_logistica'),
    path('proyectos/<int:proyecto_id>/dashboard-almacenero/',
         views.dashboard_almacenero,  name='dashboard_almacenero'),

    # Perfil del usuario autenticado
    path('perfil/',                                    views.mi_perfil,             name='mi_perfil'),

    # Resumen financiero del presupuesto
    path('proyectos/<int:proyecto_id>/presupuesto-resumen/',
         views.presupuesto_resumen,   name='presupuesto_resumen'),

    # Presupuesto: Actividad (modificaciones)
    path('proyectos/<int:proyecto_id>/presupuesto-actividad/',
         views.presupuesto_actividad, name='presupuesto_actividad'),

    # Presupuesto: Avance Físico (KPIs + alta valorización)
    path('proyectos/<int:proyecto_id>/avance-fisico/',
         views.avance_fisico,         name='avance_fisico'),
    path('proyectos/<int:proyecto_id>/avance-fisico/crear/',
         views.avance_fisico_guardar, name='avance_fisico_guardar'),

    # Requerimientos: matriz Req vs Atenciones
    path('proyectos/<int:proyecto_id>/req-vs-atenciones/',
         views.req_vs_atenciones,     name='req_vs_atenciones'),

    # Requerimientos: bandejas de Logística (ingreso / aprobados / por_atender / anulados / historial)
    path('proyectos/<int:proyecto_id>/req-bandeja/',
         views.req_bandeja_log,       name='req_bandeja_log'),

    # Logística: Guías de Remisión (lectura + alta)
    path('proyectos/<int:proyecto_id>/guias/', views.listar_guias, name='listar_guias'),
    path('guias/<int:pk>/',                    views.detalle_guia, name='detalle_guia'),
    path('proyectos/<int:proyecto_id>/guias/ocs-disponibles/',
         views.ocs_disponibles_guia, name='ocs_disponibles_guia'),
    path('proyectos/<int:proyecto_id>/guias/crear/',
         views.crear_guia,          name='crear_guia'),
    path('guias/<int:pk>/anular/',  views.anular_guia, name='anular_guia'),

    # Logística: Compras (OrdenCompraLog) — CRUD + soft delete
    path('proyectos/<int:proyecto_id>/compras/', views.listar_compras_log,
         name='listar_compras_log'),
    path('proyectos/<int:proyecto_id>/compras/insumos-comprables/',
         views.oc_insumos_comprables,  name='oc_insumos_comprables'),
    path('proyectos/<int:proyecto_id>/compras/crear/',
         views.crear_oc,               name='crear_oc'),
    path('proyectos/<int:proyecto_id>/compras/eliminadas/',
         views.listar_oc_eliminadas,   name='listar_oc_eliminadas'),
    path('compras/<int:pk>/',                    views.detalle_compra_log,
         name='detalle_compra_log'),
    path('compras/<int:pk>/eliminar/',           views.eliminar_oc,
         name='eliminar_oc'),
    path('compras/<int:pk>/restaurar/',          views.restaurar_oc,
         name='restaurar_oc'),

    # Logística: Proveedores (catálogo global) — CRUD + toggle
    path('proveedores/',                         views.listar_proveedores,
         name='listar_proveedores'),
    path('proveedores/buscar/',                  views.buscar_proveedores_activos,
         name='buscar_proveedores_activos'),
    path('proveedores/crear/',                   views.crear_proveedor,
         name='crear_proveedor'),
    path('proveedores/<int:pk>/',                views.detalle_proveedor,
         name='detalle_proveedor'),
    path('proveedores/<int:pk>/editar/',         views.editar_proveedor,
         name='editar_proveedor'),
    path('proveedores/<int:pk>/toggle/',         views.toggle_proveedor,
         name='toggle_proveedor'),
    path('proveedores/<int:pk>/eliminar/',       views.eliminar_proveedor,
         name='eliminar_proveedor'),

    # Catálogos / Lookups globales
    path('consulta-doc/',                        views.consulta_sunat,
         name='consulta_sunat'),

    # Logística: Reportes / Análisis
    path('proyectos/<int:proyecto_id>/reportes/cuadrilla/',
         views.reporte_cuadrilla_log, name='reporte_cuadrilla_log'),
    path('proyectos/<int:proyecto_id>/reportes/maquinaria/',
         views.reporte_maquinaria_log, name='reporte_maquinaria_log'),

    # Almacén: Consumo (agregado por insumo)
    path('proyectos/<int:proyecto_id>/consumo/', views.consumo_almacen,
         name='consumo_almacen'),
]

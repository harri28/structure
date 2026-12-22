/// Modelos de dominio (plain Dart, sin ORM). Mapean 1:1 el JSON de la API.

class Proyecto {
  final int    id;
  final String codigo;
  final String nombre;
  final String sector;
  final String estado;

  Proyecto({
    required this.id, required this.codigo, required this.nombre,
    required this.sector, required this.estado,
  });

  factory Proyecto.fromJson(Map<String, dynamic> j) => Proyecto(
        id:     j['id'],
        codigo: j['codigo'] ?? '',
        nombre: j['nombre'] ?? '',
        sector: j['sector'] ?? '',
        estado: j['estado'] ?? '',
      );
}

class Insumo {
  final int    id;
  final String codigo;
  final String descripcion;
  final String unidad;
  final String cantidadTotal;
  final String saldoDisponible;

  Insumo({
    required this.id, required this.codigo, required this.descripcion,
    required this.unidad, required this.cantidadTotal, required this.saldoDisponible,
  });

  factory Insumo.fromJson(Map<String, dynamic> j) => Insumo(
        id:              j['id'],
        codigo:          j['codigo'] ?? '',
        descripcion:     j['descripcion'] ?? '',
        unidad:          j['unidad'] ?? '',
        cantidadTotal:   j['cantidad_total']?.toString() ?? '0',
        saldoDisponible: j['saldo_disponible']?.toString() ?? '0',
      );
}

class DetalleReq {
  final int?   id;
  final int?   insumoId;
  final String descripcion;
  final String unidad;
  final String cantidadRequerida;
  final String? cantidadAprobada;
  final String observacion;

  DetalleReq({
    this.id, this.insumoId, required this.descripcion, required this.unidad,
    required this.cantidadRequerida, this.cantidadAprobada, this.observacion = '',
  });

  factory DetalleReq.fromJson(Map<String, dynamic> j) => DetalleReq(
        id:                j['id'],
        insumoId:          j['insumo_id'],
        descripcion:       j['insumo_descripcion'] ?? j['descripcion'] ?? '',
        unidad:            j['unidad'] ?? '',
        cantidadRequerida: j['cantidad_requerida']?.toString() ?? '0',
        cantidadAprobada:  j['cantidad_aprobada']?.toString(),
        observacion:       j['observacion'] ?? '',
      );

  Map<String, dynamic> toPayload() => {
        'insumo_id':          insumoId,
        'descripcion':        descripcion,
        'unidad':             unidad,
        'cantidad':           cantidadRequerida,
        'cantidad_requerida': cantidadRequerida,
        'observacion':        observacion,
      };
}

class Requerimiento {
  final int    id;
  final String numero;
  final String origen;
  final String estado;
  final String fecha;
  final String solicitante;
  final String observaciones;
  final List<DetalleReq> detalles;

  Requerimiento({
    required this.id, required this.numero, required this.origen,
    required this.estado, required this.fecha, required this.solicitante,
    required this.observaciones, required this.detalles,
  });

  factory Requerimiento.fromJson(Map<String, dynamic> j) => Requerimiento(
        id:            j['id'],
        numero:        j['numero'] ?? '',
        origen:        j['origen'] ?? 'OBRA',
        estado:        j['estado'] ?? '',
        fecha:         j['fecha']  ?? '',
        solicitante:   j['solicitante'] ?? '',
        observaciones: j['observaciones'] ?? '',
        detalles: ((j['detalles'] as List?) ?? [])
            .map((d) => DetalleReq.fromJson(d as Map<String, dynamic>))
            .toList(),
      );

  String get numeroCompleto => 'REQ$numero';
}

/// Catálogo global de máquinas.
class Maquinaria {
  final int    id;
  final String codigo;
  final String nombre;
  final String tipoEquipo;
  final String marca;
  final String modelo;
  final String placa;
  final String operador;
  final String modalidadCosto;  // HORA | DIA | MES | GLB
  final String costoHora;       // decimal como string
  final bool   activo;

  Maquinaria({
    required this.id, required this.codigo, required this.nombre,
    required this.tipoEquipo, required this.marca, required this.modelo,
    required this.placa, required this.operador,
    required this.modalidadCosto, required this.costoHora,
    required this.activo,
  });

  factory Maquinaria.fromJson(Map<String, dynamic> j) => Maquinaria(
        id:             j['id'],
        codigo:         j['codigo'] ?? '',
        nombre:         j['nombre'] ?? '',
        tipoEquipo:     j['tipo_equipo'] ?? '',
        marca:          j['marca'] ?? '',
        modelo:         j['modelo'] ?? '',
        placa:          j['placa'] ?? '',
        operador:       j['operador'] ?? '',
        modalidadCosto: j['modalidad_costo'] ?? '',
        costoHora:      j['costo_hora']?.toString() ?? '0',
        activo:         j['activo'] ?? true,
      );

  String get titulo => '$codigo — $nombre';
  double get costoHoraNum => double.tryParse(costoHora) ?? 0;
}

/// Resumen muy liviano de un REQ para mostrarlo en la lista "Actividad
/// reciente" del dashboard.
class ReqMini {
  final int    id;
  final String numero;
  final String fecha;
  final String estado;
  final String solicitante;

  ReqMini({
    required this.id, required this.numero, required this.fecha,
    required this.estado, required this.solicitante,
  });

  factory ReqMini.fromJson(Map<String, dynamic> j) => ReqMini(
        id:          (j['id'] as num).toInt(),
        numero:      j['numero'] ?? '',
        fecha:       j['fecha']  ?? '',
        estado:      j['estado'] ?? '',
        solicitante: j['solicitante'] ?? '',
      );
}

/// Insumo en alerta porque superó el 80% del cupo presupuestado (o lo excedió).
class InsumoAlerta {
  final String nombre;
  final String unidad;
  final double cupo;
  final double aprob;
  final double pct;
  final bool   excede;

  InsumoAlerta({
    required this.nombre, required this.unidad,
    required this.cupo, required this.aprob,
    required this.pct, required this.excede,
  });

  factory InsumoAlerta.fromJson(Map<String, dynamic> j) {
    double d(dynamic v) => (v as num?)?.toDouble() ?? 0;
    return InsumoAlerta(
      nombre: j['nombre'] ?? '',
      unidad: j['unidad'] ?? '',
      cupo:   d(j['cupo']),
      aprob:  d(j['aprob']),
      pct:    d(j['pct']),
      excede: j['excede'] == true,
    );
  }
}

/// Resumen financiero del presupuesto del proyecto. Mapea el endpoint
/// `/api/proyectos/{pid}/presupuesto-resumen/`. Todos los montos son `double`.
class PresupuestoResumen {
  final bool   tienePresupuesto;
  final String nombre;
  final int    totalInsumos;

  // Porcentajes configurados en el modelo Presupuesto.
  final double pctGG;
  final double pctUtilidad;
  final double pctIGV;
  final double pctSupervision;

  // Montos calculados.
  final double costoDirecto;
  final double gastosGenerales;
  final double utilidad;
  final double subTotal;
  final double igv;
  final double costoObra;
  final double supervision;
  final double total;

  // Ejecución (lo mismo que trae el dashboard).
  final double costoPresupuesto;
  final double costoEjecutado;
  final double pctAvance;

  PresupuestoResumen({
    required this.tienePresupuesto,
    required this.nombre, required this.totalInsumos,
    required this.pctGG, required this.pctUtilidad,
    required this.pctIGV, required this.pctSupervision,
    required this.costoDirecto, required this.gastosGenerales,
    required this.utilidad, required this.subTotal, required this.igv,
    required this.costoObra, required this.supervision, required this.total,
    required this.costoPresupuesto, required this.costoEjecutado,
    required this.pctAvance,
  });

  factory PresupuestoResumen.fromJson(Map<String, dynamic> j) {
    double d(dynamic v) => (v as num?)?.toDouble() ?? 0;
    int n(dynamic v) => (v as num?)?.toInt() ?? 0;
    final tiene = j['tiene_presupuesto'] == true;
    if (!tiene) {
      return PresupuestoResumen(
        tienePresupuesto: false,
        nombre: '', totalInsumos: n(j['total_insumos']),
        pctGG: 0, pctUtilidad: 0, pctIGV: 0, pctSupervision: 0,
        costoDirecto: 0, gastosGenerales: 0, utilidad: 0,
        subTotal: 0, igv: 0, costoObra: 0, supervision: 0, total: 0,
        costoPresupuesto: 0, costoEjecutado: 0, pctAvance: 0,
      );
    }
    final p  = (j['porcentajes'] as Map).cast<String, dynamic>();
    final t  = (j['totales']     as Map).cast<String, dynamic>();
    final e  = (j['ejecucion']   as Map).cast<String, dynamic>();
    return PresupuestoResumen(
      tienePresupuesto: true,
      nombre:           j['nombre'] ?? '',
      totalInsumos:     n(j['total_insumos']),
      pctGG:            d(p['gastos_generales']),
      pctUtilidad:      d(p['utilidad']),
      pctIGV:           d(p['igv']),
      pctSupervision:   d(p['supervision']),
      costoDirecto:     d(t['costo_directo']),
      gastosGenerales:  d(t['gastos_generales']),
      utilidad:         d(t['utilidad']),
      subTotal:         d(t['sub_total']),
      igv:              d(t['igv']),
      costoObra:        d(t['costo_obra']),
      supervision:      d(t['supervision']),
      total:            d(t['total']),
      costoPresupuesto: d(e['costo_presupuesto']),
      costoEjecutado:   d(e['costo_ejecutado']),
      pctAvance:        d(e['pct_avance']),
    );
  }
}

/// Fila del reporte Consumo de Almacén (agregado por insumo).
class ConsumoFila {
  final int?   insumoId;
  final String descripcion;
  final String unidad;
  final String tipo;
  final String tipoDisplay;
  final double totalCantidad;
  final double totalCosto;
  final int    numRegistros;

  ConsumoFila({
    this.insumoId, required this.descripcion, required this.unidad,
    required this.tipo, required this.tipoDisplay,
    required this.totalCantidad, required this.totalCosto,
    required this.numRegistros,
  });

  factory ConsumoFila.fromJson(Map<String, dynamic> j) {
    double d(dynamic v) => (v as num?)?.toDouble() ?? 0;
    return ConsumoFila(
      insumoId:      (j['insumo_id'] as num?)?.toInt(),
      descripcion:   j['descripcion'] ?? '',
      unidad:        j['unidad'] ?? '',
      tipo:          j['tipo'] ?? '',
      tipoDisplay:   j['tipo_display'] ?? '',
      totalCantidad: d(j['total_cantidad']),
      totalCosto:    d(j['total_costo']),
      numRegistros:  (j['num_registros'] as num?)?.toInt() ?? 0,
    );
  }
}

/// Snapshot completo del reporte Consumo de Almacén.
class ConsumoAlmacen {
  final List<ConsumoFila> items;
  final double totalCosto;
  final int    totalInsumos;
  final String filtroTipo, filtroDesde, filtroHasta;

  ConsumoAlmacen({
    required this.items, required this.totalCosto,
    required this.totalInsumos,
    required this.filtroTipo, required this.filtroDesde, required this.filtroHasta,
  });

  factory ConsumoAlmacen.fromJson(Map<String, dynamic> j) {
    final filtros = (j['filtros'] as Map?)?.cast<String, dynamic>() ?? const {};
    return ConsumoAlmacen(
      items: ((j['items'] as List?) ?? const [])
          .map((e) => ConsumoFila.fromJson(e as Map<String, dynamic>))
          .toList(),
      totalCosto:   (j['total_costo']   as num?)?.toDouble() ?? 0,
      totalInsumos: (j['total_insumos'] as num?)?.toInt() ?? 0,
      filtroTipo:   filtros['tipo']  ?? '',
      filtroDesde:  filtros['desde'] ?? '',
      filtroHasta:  filtros['hasta'] ?? '',
    );
  }
}

/// Fila de trabajador en el reporte de cuadrilla de Logística.
class ReporteTrabajador {
  final int    id;
  final String nombreCompleto;
  final String dni;
  final String telefono;
  final String cargo;
  final bool   activo;

  ReporteTrabajador({
    required this.id, required this.nombreCompleto, required this.dni,
    required this.telefono, required this.cargo, required this.activo,
  });

  factory ReporteTrabajador.fromJson(Map<String, dynamic> j) =>
      ReporteTrabajador(
        id:             (j['id'] as num).toInt(),
        nombreCompleto: j['nombre_completo'] ?? '',
        dni:            j['dni'] ?? '',
        telefono:       j['telefono'] ?? '',
        cargo:          j['cargo'] ?? '',
        activo:         j['activo'] ?? true,
      );
}

/// Fila de cuadrilla en el reporte.
class ReporteCuadrilla {
  final int    id;
  final String nombre;
  final String capataz;
  final int    integrantes;
  final bool   activo;

  ReporteCuadrilla({
    required this.id, required this.nombre, required this.capataz,
    required this.integrantes, required this.activo,
  });

  factory ReporteCuadrilla.fromJson(Map<String, dynamic> j) =>
      ReporteCuadrilla(
        id:         (j['id'] as num).toInt(),
        nombre:     j['nombre'] ?? '',
        capataz:    j['capataz'] ?? '',
        integrantes: (j['n_integrantes'] as num?)?.toInt() ?? 0,
        activo:     j['activo'] ?? true,
      );
}

/// Snapshot del reporte de personal / cuadrillas para Logística.
class ReporteCuadrillaLog {
  final List<ReporteTrabajador> trabajadores;
  final List<ReporteCuadrilla>  cuadrillas;
  final int totalTrabaj, activosTrabaj, totalCuadr, activasCuadr;

  ReporteCuadrillaLog({
    required this.trabajadores, required this.cuadrillas,
    required this.totalTrabaj, required this.activosTrabaj,
    required this.totalCuadr, required this.activasCuadr,
  });

  factory ReporteCuadrillaLog.fromJson(Map<String, dynamic> j) {
    int n(dynamic v) => (v as num?)?.toInt() ?? 0;
    return ReporteCuadrillaLog(
      trabajadores: ((j['trabajadores'] as List?) ?? const [])
          .map((x) => ReporteTrabajador.fromJson(x as Map<String, dynamic>))
          .toList(),
      cuadrillas: ((j['cuadrillas'] as List?) ?? const [])
          .map((x) => ReporteCuadrilla.fromJson(x as Map<String, dynamic>))
          .toList(),
      totalTrabaj:   n(j['total_trabaj']),
      activosTrabaj: n(j['activos_trabaj']),
      totalCuadr:    n(j['total_cuadr']),
      activasCuadr:  n(j['activas_cuadr']),
    );
  }
}

/// Fila del reporte de maquinaria (una máquina con horas acumuladas en el
/// proyecto activo).
class ReporteMaquina {
  final int    id;
  final String codigo;
  final String nombre;
  final String tipoEquipo;
  final String placa;
  final String operador;
  final double totalHm;
  final int    turnos;

  ReporteMaquina({
    required this.id, required this.codigo, required this.nombre,
    required this.tipoEquipo, required this.placa, required this.operador,
    required this.totalHm, required this.turnos,
  });

  factory ReporteMaquina.fromJson(Map<String, dynamic> j) {
    double d(dynamic v) => (v as num?)?.toDouble() ?? 0;
    return ReporteMaquina(
      id:         (j['id'] as num).toInt(),
      codigo:     j['codigo'] ?? '',
      nombre:     j['nombre'] ?? '',
      tipoEquipo: j['tipo_equipo'] ?? '',
      placa:      j['placa'] ?? '',
      operador:   j['operador'] ?? '',
      totalHm:    d(j['total_hm']),
      turnos:     (j['n_turnos'] as num?)?.toInt() ?? 0,
    );
  }
}

/// Snapshot del reporte de maquinaria para Logística.
class ReporteMaquinariaLog {
  final List<ReporteMaquina> maquinas;
  final double totalHmProyecto;
  final int    conUso;
  final int    totalMaquinas;

  ReporteMaquinariaLog({
    required this.maquinas, required this.totalHmProyecto,
    required this.conUso, required this.totalMaquinas,
  });

  factory ReporteMaquinariaLog.fromJson(Map<String, dynamic> j) =>
      ReporteMaquinariaLog(
        maquinas: ((j['maquinas'] as List?) ?? const [])
            .map((x) => ReporteMaquina.fromJson(x as Map<String, dynamic>))
            .toList(),
        totalHmProyecto: (j['total_hm_proyecto'] as num?)?.toDouble() ?? 0,
        conUso:          (j['con_uso']  as num?)?.toInt() ?? 0,
        totalMaquinas:   (j['total_maquinas'] as num?)?.toInt() ?? 0,
      );
}

/// Proveedor del catálogo global (Logística).
class Proveedor {
  final int    id;
  final String ruc;
  final String razonSocial;
  final String nombreComercial;
  final String telefono;
  final String email;
  final String personaContacto;
  final String direccion;
  final String referencia;
  final String estadoSunat;
  final String condicionSunat;
  final String tipoContribuyente;
  final String fechaInicioActividades;
  final bool   activo;

  Proveedor({
    required this.id, required this.ruc, required this.razonSocial,
    required this.nombreComercial, required this.telefono,
    required this.email, required this.personaContacto,
    required this.direccion, required this.referencia,
    required this.estadoSunat, required this.condicionSunat,
    required this.tipoContribuyente, required this.fechaInicioActividades,
    required this.activo,
  });

  factory Proveedor.fromJson(Map<String, dynamic> j) => Proveedor(
        id:                     (j['id'] as num).toInt(),
        ruc:                    j['ruc'] ?? '',
        razonSocial:            j['razon_social'] ?? '',
        nombreComercial:        j['nombre_comercial'] ?? '',
        telefono:               j['telefono'] ?? '',
        email:                  j['email'] ?? '',
        personaContacto:        j['persona_contacto'] ?? '',
        direccion:              j['direccion'] ?? '',
        referencia:             j['referencia'] ?? '',
        estadoSunat:            j['estado_sunat'] ?? '',
        condicionSunat:         j['condicion_sunat'] ?? '',
        tipoContribuyente:      j['tipo_contribuyente'] ?? '',
        fechaInicioActividades: j['fecha_inicio_actividades'] ?? '',
        activo:                 j['activo'] ?? true,
      );
}

/// Ítem de una Orden de Compra del módulo Compras de Logística.
class DetalleCompraLog {
  final int?   id;
  final int?   insumoId;
  final String descripcion;
  final String unidad;
  final String cantidad;
  final String precioUnitario;
  final String subtotal;

  DetalleCompraLog({
    this.id, this.insumoId, required this.descripcion,
    required this.unidad, required this.cantidad,
    required this.precioUnitario, required this.subtotal,
  });

  factory DetalleCompraLog.fromJson(Map<String, dynamic> j) =>
      DetalleCompraLog(
        id:             (j['id'] as num?)?.toInt(),
        insumoId:       (j['insumo_id'] as num?)?.toInt(),
        descripcion:    j['insumo_descripcion'] ?? j['descripcion'] ?? '',
        unidad:         j['unidad'] ?? '',
        cantidad:       j['cantidad']?.toString() ?? '0',
        precioUnitario: j['precio_unitario']?.toString() ?? '0',
        subtotal:       j['subtotal']?.toString() ?? '0',
      );
}

/// Orden de Compra del módulo Compras de Logística (nuevo flujo,
/// independiente del legacy `OrdenCompra` de Almacén).
class CompraLog {
  final int    id;
  final String numero;
  final int?   proveedorId;
  final String proveedorNombre;
  final String proveedorRuc;
  final String fechaEntrega;
  final String tipoPago;            // EFECTIVO | TRANSFERENCIA | CREDITO
  final String numeroFactura;
  final String costoEnvio;
  final String observaciones;
  final String subtotalItems;
  final String total;
  final int    itemsN;
  final String createdAt;
  final List<DetalleCompraLog> detalles;

  CompraLog({
    required this.id, required this.numero,
    this.proveedorId, required this.proveedorNombre, required this.proveedorRuc,
    required this.fechaEntrega, required this.tipoPago,
    required this.numeroFactura, required this.costoEnvio,
    required this.observaciones, required this.subtotalItems,
    required this.total, required this.itemsN,
    required this.createdAt, required this.detalles,
  });

  factory CompraLog.fromJson(Map<String, dynamic> j) => CompraLog(
        id:              (j['id'] as num).toInt(),
        numero:          j['numero'] ?? '',
        proveedorId:     (j['proveedor'] as num?)?.toInt(),
        proveedorNombre: j['proveedor_nombre'] ?? '',
        proveedorRuc:    j['proveedor_ruc'] ?? '',
        fechaEntrega:    j['fecha_entrega'] ?? '',
        tipoPago:        j['tipo_pago'] ?? '',
        numeroFactura:   j['numero_factura'] ?? '',
        costoEnvio:      j['costo_envio']?.toString() ?? '0',
        observaciones:   j['observaciones'] ?? '',
        subtotalItems:   j['subtotal_items']?.toString() ?? '0',
        total:           j['total']?.toString() ?? '0',
        itemsN:          (j['items_n'] as num?)?.toInt() ?? 0,
        createdAt:       j['created_at'] ?? '',
        detalles: ((j['detalles'] as List?) ?? const [])
            .map((d) => DetalleCompraLog.fromJson(d as Map<String, dynamic>))
            .toList(),
      );
}

/// Insumo del proyecto con saldo disponible para comprar en una nueva OC.
/// Devuelto por `GET /proyectos/{pid}/compras/insumos-comprables/`.
class InsumoComprable {
  final int    id;
  final String codigo;
  final String descripcion;
  final String unidad;
  final double saldoComprable;

  InsumoComprable({
    required this.id, required this.codigo, required this.descripcion,
    required this.unidad, required this.saldoComprable,
  });

  factory InsumoComprable.fromJson(Map<String, dynamic> j) => InsumoComprable(
        id:             int.parse(j['id'].toString()),
        codigo:         j['codigo'] ?? '',
        descripcion:    j['descripcion'] ?? '',
        unidad:         j['unidad'] ?? '',
        saldoComprable: double.tryParse(j['saldo_comprable']?.toString() ?? '0') ?? 0,
      );
}

/// Resultado del lookup SUNAT (RUC/DNI via Factiliza).
class SunatInfo {
  final String tipo;             // 'ruc' | 'dni'
  final String razonSocial;
  final String nombreComercial;
  final String direccion;
  final String nombres;
  final String apellidoPaterno;
  final String apellidoMaterno;
  final String departamento, provincia, distrito;
  final String estadoSunat;
  final String condicionSunat;
  final String tipoContribuyente;
  final String fechaInicioActividades;

  SunatInfo({
    required this.tipo, required this.razonSocial,
    this.nombreComercial = '', this.direccion = '',
    this.nombres = '', this.apellidoPaterno = '', this.apellidoMaterno = '',
    this.departamento = '', this.provincia = '', this.distrito = '',
    this.estadoSunat = '', this.condicionSunat = '',
    this.tipoContribuyente = '', this.fechaInicioActividades = '',
  });

  factory SunatInfo.fromJson(Map<String, dynamic> j) => SunatInfo(
        tipo:                   j['tipo'] ?? '',
        razonSocial:            j['razon_social'] ?? '',
        nombreComercial:        j['nombre_comercial'] ?? '',
        direccion:              j['direccion'] ?? '',
        nombres:                j['nombres'] ?? '',
        apellidoPaterno:        j['apellido_paterno'] ?? '',
        apellidoMaterno:        j['apellido_materno'] ?? '',
        departamento:           j['departamento'] ?? '',
        provincia:              j['provincia'] ?? '',
        distrito:               j['distrito'] ?? '',
        estadoSunat:            j['estado_sunat'] ?? '',
        condicionSunat:         j['condicion_sunat'] ?? '',
        tipoContribuyente:      j['tipo_contribuyente'] ?? '',
        fechaInicioActividades: j['fecha_inicio_actividades'] ?? '',
      );
}

/// Ítem cotizable de un REQ — usado por el form "Nueva cotización".
class ItemCotizable {
  final int?   detalleId;
  final int?   insumoId;
  final String descripcion;
  final String unidad;
  final double cantidadAprobada;
  final double yaCotizado;
  final double saldo;

  ItemCotizable({
    this.detalleId, this.insumoId,
    required this.descripcion, required this.unidad,
    required this.cantidadAprobada, required this.yaCotizado,
    required this.saldo,
  });

  factory ItemCotizable.fromJson(Map<String, dynamic> j) {
    double d(dynamic v) => (v as num?)?.toDouble() ?? 0;
    return ItemCotizable(
      detalleId:        (j['detalle_id'] as num?)?.toInt(),
      insumoId:         (j['insumo_id']  as num?)?.toInt(),
      descripcion:      j['descripcion'] ?? '',
      unidad:           j['unidad'] ?? '',
      cantidadAprobada: d(j['cantidad_aprobada']),
      yaCotizado:       d(j['ya_cotizado']),
      saldo:            d(j['saldo']),
    );
  }
}

/// Snapshot del endpoint "saldo cotizable" para un REQ.
class SaldoCotizableSnap {
  final int    reqId;
  final int    proyectoId;
  final String reqNumero;
  final String siguienteNumeroCot;
  final List<ItemCotizable> items;

  SaldoCotizableSnap({
    required this.reqId, required this.proyectoId,
    required this.reqNumero, required this.siguienteNumeroCot,
    required this.items,
  });

  factory SaldoCotizableSnap.fromJson(Map<String, dynamic> j) =>
      SaldoCotizableSnap(
        reqId:              (j['req_id'] as num).toInt(),
        proyectoId:         (j['proyecto_id'] as num).toInt(),
        reqNumero:          j['req_numero'] ?? '',
        siguienteNumeroCot: j['siguiente_numero_cot'] ?? '',
        items: ((j['items'] as List?) ?? const [])
            .map((e) => ItemCotizable.fromJson(e as Map<String, dynamic>))
            .toList(),
      );
}

/// Ítem simple de una OC disponible (para el modal "Crear guía").
class OCItemGuia {
  final String descripcion;
  final String unidad;
  final String cantidad;

  OCItemGuia({
    required this.descripcion, required this.unidad, required this.cantidad,
  });

  factory OCItemGuia.fromJson(Map<String, dynamic> j) => OCItemGuia(
        descripcion: j['descripcion'] ?? '',
        unidad:      j['unidad'] ?? '',
        cantidad:    j['cantidad']?.toString() ?? '0',
      );
}

/// Orden de Compra disponible para generar una guía.
class OCDisponibleGuia {
  final int    id;
  final String numero;
  final String proveedor;
  final String proveedorRuc;
  final String fechaEntrega;
  final List<OCItemGuia> items;

  OCDisponibleGuia({
    required this.id, required this.numero,
    required this.proveedor, required this.proveedorRuc,
    required this.fechaEntrega, required this.items,
  });

  factory OCDisponibleGuia.fromJson(Map<String, dynamic> j) => OCDisponibleGuia(
        id:            (j['id'] as num).toInt(),
        numero:        j['numero'] ?? '',
        proveedor:     j['proveedor'] ?? '',
        proveedorRuc:  j['proveedor_ruc'] ?? '',
        fechaEntrega:  j['fecha_entrega'] ?? '',
        items: ((j['items'] as List?) ?? const [])
            .map((e) => OCItemGuia.fromJson(e as Map<String, dynamic>))
            .toList(),
      );
}

/// Snapshot que devuelve el endpoint "OCs disponibles para guía".
class OcsDisponiblesSnap {
  final List<OCDisponibleGuia> ocs;
  final String siguienteNumero;

  OcsDisponiblesSnap({required this.ocs, required this.siguienteNumero});

  factory OcsDisponiblesSnap.fromJson(Map<String, dynamic> j) =>
      OcsDisponiblesSnap(
        ocs: ((j['ocs'] as List?) ?? const [])
            .map((e) => OCDisponibleGuia.fromJson(e as Map<String, dynamic>))
            .toList(),
        siguienteNumero: j['siguiente_numero'] ?? '',
      );
}

/// Ítem (línea) de una Guía de Remisión.
class DetalleGuiaItem {
  final int?   id;
  final String descripcion;
  final String unidad;
  final String cantidad;

  DetalleGuiaItem({
    this.id, required this.descripcion, required this.unidad,
    required this.cantidad,
  });

  factory DetalleGuiaItem.fromJson(Map<String, dynamic> j) => DetalleGuiaItem(
        id:          (j['id'] as num?)?.toInt(),
        descripcion: j['descripcion'] ?? '',
        unidad:      j['unidad'] ?? '',
        cantidad:    j['cantidad']?.toString() ?? '0',
      );
}

/// Guía de Remisión: traslado físico de material desde origen → destino.
class GuiaRemisionItem {
  final int    id;
  final String numero;
  final String fechaEmision;
  final String fechaTraslado;
  final String motivoTexto;
  final String origen;
  final String destino;
  final int?   transportistaId;
  final String transportistaNombre;
  final String placa;
  final String conductor;
  final String licencia;
  final String? pesoKg;
  final String observaciones;
  final String estado;    // PENDIENTE | EN_TRANSITO | ENTREGADO | ANULADO
  final bool   vistaPorAlmacen;
  final String reqNumero;
  final List<DetalleGuiaItem> detalles;

  GuiaRemisionItem({
    required this.id, required this.numero,
    required this.fechaEmision, required this.fechaTraslado,
    required this.motivoTexto, required this.origen, required this.destino,
    this.transportistaId, required this.transportistaNombre,
    required this.placa, required this.conductor, required this.licencia,
    this.pesoKg, required this.observaciones, required this.estado,
    required this.vistaPorAlmacen, required this.reqNumero,
    required this.detalles,
  });

  factory GuiaRemisionItem.fromJson(Map<String, dynamic> j) => GuiaRemisionItem(
        id:                  (j['id'] as num).toInt(),
        numero:              j['numero'] ?? '',
        fechaEmision:        j['fecha_emision'] ?? '',
        fechaTraslado:       j['fecha_traslado'] ?? '',
        motivoTexto:         j['motivo_texto'] ?? j['motivo'] ?? '',
        origen:              j['origen'] ?? '',
        destino:             j['destino'] ?? '',
        transportistaId:     (j['transportista'] as num?)?.toInt(),
        transportistaNombre: j['transportista_nombre'] ?? '',
        placa:               j['placa'] ?? '',
        conductor:           j['conductor'] ?? '',
        licencia:            j['licencia'] ?? '',
        pesoKg:              j['peso_kg']?.toString(),
        observaciones:       j['observaciones'] ?? '',
        estado:              j['estado'] ?? '',
        vistaPorAlmacen:     j['vista_por_almacen'] ?? false,
        reqNumero:           j['req_numero'] ?? '',
        detalles: ((j['detalles'] as List?) ?? const [])
            .map((e) => DetalleGuiaItem.fromJson(e as Map<String, dynamic>))
            .toList(),
      );
}

/// Fila de la matriz "Requerimientos vs Atenciones" consolidada por insumo.
class VsAtencionFila {
  final int?   insumoId;
  final String codigo;
  final String descripcion;
  final String unidad;
  final String tipo;
  final double presupuestado;
  final double solicitado;
  final double atendido;
  final double saldo;
  final String observaciones;

  VsAtencionFila({
    this.insumoId, required this.codigo, required this.descripcion,
    required this.unidad, required this.tipo,
    required this.presupuestado, required this.solicitado,
    required this.atendido, required this.saldo,
    this.observaciones = '',
  });

  factory VsAtencionFila.fromJson(Map<String, dynamic> j) {
    double d(dynamic v) => (v as num?)?.toDouble() ?? 0;
    return VsAtencionFila(
      insumoId:      (j['insumo_id'] as num?)?.toInt(),
      codigo:        j['codigo'] ?? '—',
      descripcion:   j['descripcion'] ?? '',
      unidad:        j['unidad'] ?? '',
      tipo:          j['tipo'] ?? '',
      presupuestado: d(j['presupuestado']),
      solicitado:    d(j['solicitado']),
      atendido:      d(j['atendido']),
      saldo:         d(j['saldo']),
      observaciones: j['observaciones'] ?? '',
    );
  }
}

/// Modificación del presupuesto (adicional / deductivo / vinculante).
class ModificacionPres {
  final int    id;
  final String tipo;     // ADICIONAL | DEDUCTIVO | VINCULANTE
  final int    numero;
  final String nombre;
  final String estado;   // PENDIENTE | APROBADO | EJECUTADO | RECHAZADO
  final String fecha;
  final double adicional;
  final double deductivo;
  final double neto;

  ModificacionPres({
    required this.id, required this.tipo, required this.numero,
    required this.nombre, required this.estado, required this.fecha,
    required this.adicional, required this.deductivo, required this.neto,
  });

  factory ModificacionPres.fromJson(Map<String, dynamic> j) {
    double d(dynamic v) => (v as num?)?.toDouble() ?? 0;
    return ModificacionPres(
      id:        (j['id'] as num).toInt(),
      tipo:      j['tipo'] ?? '',
      numero:    (j['numero'] as num?)?.toInt() ?? 0,
      nombre:    j['nombre'] ?? '',
      estado:    j['estado'] ?? '',
      fecha:     j['fecha'] ?? '',
      adicional: d(j['adicional']),
      deductivo: d(j['deductivo']),
      neto:      d(j['neto']),
    );
  }
}

/// Snapshot de "Actividad del presupuesto" — totales contractual vs vigente
/// y lista de modificaciones del proyecto.
class PresupuestoActividad {
  final bool   tienePresupuesto;
  final double costoDirecto;
  final double totalContractual;
  final double totalAdicional;
  final double totalDeductivo;
  final double totalVigente;
  final int    insumosTotal;
  final Map<String, int> insumosPorTipo;
  final List<ModificacionPres> modificaciones;

  PresupuestoActividad({
    required this.tienePresupuesto,
    required this.costoDirecto, required this.totalContractual,
    required this.totalAdicional, required this.totalDeductivo,
    required this.totalVigente,
    required this.insumosTotal, required this.insumosPorTipo,
    required this.modificaciones,
  });

  factory PresupuestoActividad.fromJson(Map<String, dynamic> j) {
    final tiene = j['tiene_presupuesto'] == true;
    if (!tiene) {
      return PresupuestoActividad(
        tienePresupuesto: false,
        costoDirecto: 0, totalContractual: 0,
        totalAdicional: 0, totalDeductivo: 0, totalVigente: 0,
        insumosTotal: 0, insumosPorTipo: const {},
        modificaciones: const [],
      );
    }
    double d(dynamic v) => (v as num?)?.toDouble() ?? 0;
    final t   = (j['totales'] as Map).cast<String, dynamic>();
    final ins = (j['insumos'] as Map).cast<String, dynamic>();
    final mods = ((j['modificaciones'] as List?) ?? const [])
        .map((m) => ModificacionPres.fromJson(m as Map<String, dynamic>))
        .toList();
    return PresupuestoActividad(
      tienePresupuesto: true,
      costoDirecto:     d(t['costo_directo']),
      totalContractual: d(t['total_contractual']),
      totalAdicional:   d(t['total_adicional']),
      totalDeductivo:   d(t['total_deductivo']),
      totalVigente:     d(t['total_vigente']),
      insumosTotal:     (ins['total'] as num?)?.toInt() ?? 0,
      insumosPorTipo:   ((ins['por_tipo'] as Map?) ?? const {})
          .map<String, int>((k, v) => MapEntry(k.toString(), (v as num).toInt())),
      modificaciones:   mods,
    );
  }
}

/// Valorización mensual del avance de obra (AvanceMensual del backend).
class AvanceMensualItem {
  final int?   id;
  final int    anio;
  final int    mes;
  final String mesLabel;
  final double programadoPct;
  final double ejecutadoPct;
  final double montoProgramado;
  final double montoEjecutado;
  final String observaciones;

  AvanceMensualItem({
    this.id, required this.anio, required this.mes, required this.mesLabel,
    required this.programadoPct, required this.ejecutadoPct,
    required this.montoProgramado, required this.montoEjecutado,
    this.observaciones = '',
  });

  factory AvanceMensualItem.fromJson(Map<String, dynamic> j) {
    double d(dynamic v) => (v as num?)?.toDouble() ?? 0;
    return AvanceMensualItem(
      id:              (j['id'] as num?)?.toInt(),
      anio:            (j['anio'] as num).toInt(),
      mes:             (j['mes']  as num).toInt(),
      mesLabel:        j['mes_label'] ?? '',
      programadoPct:   d(j['programado_pct']),
      ejecutadoPct:    d(j['ejecutado_pct']),
      montoProgramado: d(j['monto_programado']),
      montoEjecutado:  d(j['monto_ejecutado']),
      observaciones:   j['observaciones'] ?? '',
    );
  }
}

/// Incidencia o evento ocurrido en obra.
class IncidenciaItem {
  final int    id;
  final String fecha;
  final String tipo;        // INCIDENCIA | EVENTO
  final String severidad;   // ALTA | MEDIA | BAJA
  final String estado;      // ABIERTA | CERRADA
  final String descripcion;
  final String responsable;

  IncidenciaItem({
    required this.id, required this.fecha, required this.tipo,
    required this.severidad, required this.estado,
    required this.descripcion, required this.responsable,
  });

  factory IncidenciaItem.fromJson(Map<String, dynamic> j) => IncidenciaItem(
        id:          (j['id'] as num).toInt(),
        fecha:       j['fecha'] ?? '',
        tipo:        j['tipo'] ?? '',
        severidad:   j['severidad'] ?? '',
        estado:      j['estado'] ?? '',
        descripcion: j['descripcion'] ?? '',
        responsable: j['responsable'] ?? '',
      );
}

/// Snapshot completo de "Registro de Avance Físico" para la pantalla mobile.
class AvanceFisicoSnap {
  final double avanceFisico;      // % físico del último mes
  final double avanceFinanciero;  // % financiero acumulado
  final double desviacion;        // ejec - prog del último mes
  final int    partidasTotal;
  final double valorizacionMes;
  final double montoAcumulado;
  final double totalPresupuesto;

  final List<AvanceMensualItem> avances;
  final List<IncidenciaItem>    incidencias;
  final int incAbiertas, incCerradas, incEventos, incAltas;

  AvanceFisicoSnap({
    required this.avanceFisico, required this.avanceFinanciero,
    required this.desviacion, required this.partidasTotal,
    required this.valorizacionMes, required this.montoAcumulado,
    required this.totalPresupuesto,
    required this.avances, required this.incidencias,
    required this.incAbiertas, required this.incCerradas,
    required this.incEventos, required this.incAltas,
  });

  factory AvanceFisicoSnap.fromJson(Map<String, dynamic> j) {
    double d(dynamic v) => (v as num?)?.toDouble() ?? 0;
    int n(dynamic v) => (v as num?)?.toInt() ?? 0;
    final k   = (j['kpis'] as Map).cast<String, dynamic>();
    final ink = (j['incidencias_kpis'] as Map).cast<String, dynamic>();
    return AvanceFisicoSnap(
      avanceFisico:     d(k['avance_fisico']),
      avanceFinanciero: d(k['avance_financiero']),
      desviacion:       d(k['desviacion']),
      partidasTotal:    n(k['partidas_total']),
      valorizacionMes:  d(k['valorizacion_mes']),
      montoAcumulado:   d(k['monto_acumulado']),
      totalPresupuesto: d(j['total_presupuesto']),
      avances: ((j['avances'] as List?) ?? const [])
          .map((e) => AvanceMensualItem.fromJson(e as Map<String, dynamic>))
          .toList(),
      incidencias: ((j['incidencias'] as List?) ?? const [])
          .map((e) => IncidenciaItem.fromJson(e as Map<String, dynamic>))
          .toList(),
      incAbiertas: n(ink['abiertas']),
      incCerradas: n(ink['cerradas']),
      incEventos:  n(ink['eventos']),
      incAltas:    n(ink['altas']),
    );
  }
}

/// Snapshot de KPIs del proyecto activo para la pantalla de Dashboard
/// del Jefe de Obra (el rico, no los otros 2 roles).
class DashboardProyecto {
  // Proyecto
  final int    proyectoId;
  final String proyectoCodigo;
  final String proyectoNombre;
  final String proyectoEstado;

  // Requerimientos
  final Map<String, int> reqsPorEstado;
  final int            reqsTotal;
  final List<ReqMini>  ultimosReqs;
  final int            miosTotal;
  final int            miosEnVuelo;

  // Presupuesto
  final int                totalInsumos;
  final double?            totalContrato;
  final double             costoPresupuesto;
  final double             costoEjecutado;
  final double             pctAvance;
  final List<InsumoAlerta> insumosAlerta;

  // Equipo del proyecto
  final int cuadrillasActivas;
  final int trabajadoresActivos;
  final int asistenciaHoy;
  final int maquinas30d;

  // Maquinaria histórica
  final int totalMaquinasCatalogo;
  final int partesDelMes;

  DashboardProyecto({
    required this.proyectoId, required this.proyectoCodigo,
    required this.proyectoNombre, required this.proyectoEstado,
    required this.reqsPorEstado, required this.reqsTotal,
    required this.ultimosReqs,
    required this.miosTotal, required this.miosEnVuelo,
    required this.totalInsumos, required this.totalContrato,
    required this.costoPresupuesto, required this.costoEjecutado,
    required this.pctAvance, required this.insumosAlerta,
    required this.cuadrillasActivas, required this.trabajadoresActivos,
    required this.asistenciaHoy, required this.maquinas30d,
    required this.totalMaquinasCatalogo, required this.partesDelMes,
  });

  factory DashboardProyecto.fromJson(Map<String, dynamic> j) {
    final pr = (j['proyecto']    as Map).cast<String, dynamic>();
    final rq = (j['reqs']        as Map).cast<String, dynamic>();
    final mi = (j['mios']        as Map).cast<String, dynamic>();
    final pp = (j['presupuesto'] as Map).cast<String, dynamic>();
    final eq = (j['equipo']      as Map?)?.cast<String, dynamic>() ?? const {};
    final mk = (j['maquinaria']  as Map).cast<String, dynamic>();

    final por = ((rq['por_estado'] as Map?) ?? {}).map<String, int>(
        (k, v) => MapEntry(k.toString(), (v as num).toInt()));
    final ultimos = ((rq['ultimos'] as List?) ?? const [])
        .map((e) => ReqMini.fromJson(e as Map<String, dynamic>))
        .toList();
    final alertas = ((pp['insumos_alerta'] as List?) ?? const [])
        .map((e) => InsumoAlerta.fromJson(e as Map<String, dynamic>))
        .toList();

    int n(dynamic v) => (v as num?)?.toInt() ?? 0;
    double d(dynamic v) => (v as num?)?.toDouble() ?? 0;

    return DashboardProyecto(
      proyectoId:          pr['id'] as int,
      proyectoCodigo:      pr['codigo'] ?? '',
      proyectoNombre:      pr['nombre'] ?? '',
      proyectoEstado:      pr['estado'] ?? '',
      reqsPorEstado:       por,
      reqsTotal:           n(rq['total']),
      ultimosReqs:         ultimos,
      miosTotal:           n(mi['total']),
      miosEnVuelo:         n(mi['en_vuelo']),
      totalInsumos:        n(pp['total_insumos']),
      totalContrato:       (pp['total_contrato'] as num?)?.toDouble(),
      costoPresupuesto:    d(pp['costo_presupuesto']),
      costoEjecutado:      d(pp['costo_ejecutado']),
      pctAvance:           d(pp['pct_avance']),
      insumosAlerta:       alertas,
      cuadrillasActivas:   n(eq['cuadrillas_activas']),
      trabajadoresActivos: n(eq['trabajadores_activos']),
      asistenciaHoy:       n(eq['asistencia_hoy']),
      maquinas30d:         n(eq['maquinas_30d']),
      totalMaquinasCatalogo: n(mk['total_maquinas_catalogo']),
      partesDelMes:          n(mk['partes_del_mes']),
    );
  }
}

/// Snapshot de KPIs para el rol Logística.
class DashboardLogistica {
  final String proyectoCodigo;
  final String proyectoNombre;
  final int reqsPorRevisar;
  final int reqsAprobados;
  final int reqsCotizados;
  final int reqsAtendidos;
  final int cotPendientes;
  final int cotAprobadas;
  final int guiasEnTransito;
  final int guiasEntregadas;

  DashboardLogistica({
    required this.proyectoCodigo, required this.proyectoNombre,
    required this.reqsPorRevisar, required this.reqsAprobados,
    required this.reqsCotizados, required this.reqsAtendidos,
    required this.cotPendientes, required this.cotAprobadas,
    required this.guiasEnTransito, required this.guiasEntregadas,
  });

  factory DashboardLogistica.fromJson(Map<String, dynamic> j) {
    final pr = (j['proyecto']     as Map).cast<String, dynamic>();
    final rq = (j['reqs']         as Map).cast<String, dynamic>();
    final co = (j['cotizaciones'] as Map).cast<String, dynamic>();
    final gu = (j['guias']        as Map).cast<String, dynamic>();
    int n(dynamic v) => (v as num?)?.toInt() ?? 0;
    return DashboardLogistica(
      proyectoCodigo:  pr['codigo'] ?? '',
      proyectoNombre:  pr['nombre'] ?? '',
      reqsPorRevisar:  n(rq['por_revisar']),
      reqsAprobados:   n(rq['aprobados']),
      reqsCotizados:   n(rq['cotizados']),
      reqsAtendidos:   n(rq['atendidos']),
      cotPendientes:   n(co['pendientes']),
      cotAprobadas:    n(co['aprobadas']),
      guiasEnTransito: n(gu['en_transito']),
      guiasEntregadas: n(gu['entregadas']),
    );
  }
}

/// Snapshot de KPIs para el rol Almacenero.
class DashboardAlmacenero {
  final String proyectoCodigo;
  final String proyectoNombre;
  final int guiasPorRecibir;
  final int entradasMes;
  final int salidasMes;
  final int miosEnVuelo;
  final int miosAtendidos;

  DashboardAlmacenero({
    required this.proyectoCodigo, required this.proyectoNombre,
    required this.guiasPorRecibir, required this.entradasMes,
    required this.salidasMes, required this.miosEnVuelo,
    required this.miosAtendidos,
  });

  factory DashboardAlmacenero.fromJson(Map<String, dynamic> j) {
    final pr = (j['proyecto']    as Map).cast<String, dynamic>();
    final gu = (j['guias']       as Map).cast<String, dynamic>();
    final am = (j['almacen_mes'] as Map).cast<String, dynamic>();
    final mi = (j['mios']        as Map).cast<String, dynamic>();
    int n(dynamic v) => (v as num?)?.toInt() ?? 0;
    return DashboardAlmacenero(
      proyectoCodigo:  pr['codigo'] ?? '',
      proyectoNombre:  pr['nombre'] ?? '',
      guiasPorRecibir: n(gu['por_recibir']),
      entradasMes:     n(am['entradas']),
      salidasMes:      n(am['salidas']),
      miosEnVuelo:     n(mi['en_vuelo']),
      miosAtendidos:   n(mi['atendidos']),
    );
  }
}

/// Detalle completo de un insumo del presupuesto con sus saldos.
class InsumoDetalle {
  final int    id;
  final String codigo;
  final String descripcion;
  final String unidad;
  final String tipo;
  final String cantidadTotal;
  final String stockAlmacen;
  final String costoUnitario;
  final String saldoDisponible;
  final String comprometido;

  InsumoDetalle({
    required this.id, required this.codigo, required this.descripcion,
    required this.unidad, required this.tipo, required this.cantidadTotal,
    required this.stockAlmacen, required this.costoUnitario,
    required this.saldoDisponible, required this.comprometido,
  });

  factory InsumoDetalle.fromJson(Map<String, dynamic> j) => InsumoDetalle(
        id:              j['id'] as int,
        codigo:          j['codigo'] ?? '',
        descripcion:     j['descripcion'] ?? '',
        unidad:          j['unidad'] ?? '',
        tipo:            j['tipo'] ?? '',
        cantidadTotal:   j['cantidad_total']?.toString() ?? '0',
        stockAlmacen:    j['stock_almacen']?.toString() ?? '0',
        costoUnitario:   j['costo_unitario']?.toString() ?? '0',
        saldoDisponible: j['saldo_disponible']?.toString() ?? '0',
        comprometido:    j['comprometido']?.toString() ?? '0',
      );
}

/// Trabajador del proyecto.
class Trabajador {
  final int    id;
  final String nombres;
  final String apellidos;
  final String nombreCompleto;
  final String dni;
  final String telefono;
  final String email;
  final String cargo;
  final int?   cargoId;
  final int?   aniosExperiencia;
  final String fechaIngreso;      // YYYY-MM-DD o ''
  final String fotoUrl;
  final String cvUrl;
  final String cuadrillaNombre;
  final int    asistidasMes;
  final int    faltasMes;
  final bool   activo;

  Trabajador({
    required this.id, required this.nombres, required this.apellidos,
    required this.nombreCompleto, required this.dni, required this.telefono,
    required this.cargo, required this.activo,
    this.email            = '',
    this.cargoId,
    this.aniosExperiencia,
    this.fechaIngreso     = '',
    this.fotoUrl          = '',
    this.cvUrl            = '',
    this.cuadrillaNombre  = '',
    this.asistidasMes     = 0,
    this.faltasMes        = 0,
  });

  factory Trabajador.fromJson(Map<String, dynamic> j) => Trabajador(
        id:               j['id'] as int,
        nombres:          j['nombres'] ?? '',
        apellidos:        j['apellidos'] ?? '',
        nombreCompleto:   j['nombre_completo'] ?? '',
        dni:              j['dni'] ?? '',
        telefono:         j['telefono'] ?? '',
        email:            j['email'] ?? '',
        cargo:            j['cargo'] ?? '',
        cargoId:          j['cargo_id'] as int?,
        aniosExperiencia: j['anios_experiencia'] as int?,
        fechaIngreso:     j['fecha_ingreso'] ?? '',
        fotoUrl:          j['foto_url'] ?? '',
        cvUrl:            j['cv_url'] ?? '',
        cuadrillaNombre:  j['cuadrilla_nombre'] ?? '',
        asistidasMes:     (j['asistidas_mes'] ?? 0) as int,
        faltasMes:        (j['faltas_mes'] ?? 0) as int,
        activo:           j['activo'] ?? true,
      );
}

/// Cargo (TipoPersonal) — catálogo global de cargos de obra.
class Cargo {
  final int    id;
  final String codigo;
  final String nombre;
  final bool   activo;
  final int    nTrabajadores;

  Cargo({
    required this.id, required this.codigo, required this.nombre,
    required this.activo, this.nTrabajadores = 0,
  });

  factory Cargo.fromJson(Map<String, dynamic> j) => Cargo(
        id:            j['id'] as int,
        codigo:        j['codigo'] ?? '',
        nombre:        j['nombre'] ?? '',
        activo:        j['activo'] ?? true,
        nTrabajadores: (j['n_trabajadores'] ?? 0) as int,
      );
}

/// Cuadrilla / frente de trabajo del proyecto.
class Cuadrilla {
  final int    id;
  final String nombre;
  final String descripcion;
  final String ubicacion;
  final int?   capatazId;
  final String capatazNombre;
  final String fechaInicio;   // '' o YYYY-MM-DD
  final String fechaFin;      // '' o YYYY-MM-DD
  final bool   activo;
  final int    nIntegrantes;

  Cuadrilla({
    required this.id, required this.nombre,
    this.descripcion = '', this.ubicacion = '',
    this.capatazId, this.capatazNombre = '',
    this.fechaInicio = '', this.fechaFin = '',
    this.activo = true, this.nIntegrantes = 0,
  });

  factory Cuadrilla.fromJson(Map<String, dynamic> j) => Cuadrilla(
        id:            j['id'] as int,
        nombre:        j['nombre'] ?? '',
        descripcion:   j['descripcion'] ?? '',
        ubicacion:     j['ubicacion'] ?? '',
        capatazId:     j['capataz'] as int?,
        capatazNombre: j['capataz_nombre'] ?? '',
        fechaInicio:   j['fecha_inicio'] ?? '',
        fechaFin:      j['fecha_fin'] ?? '',
        activo:        j['activo'] ?? true,
        nIntegrantes:  (j['n_integrantes'] ?? 0) as int,
      );
}

/// Resumen de la pantalla Cuadrilla — lo que carga en una sola request.
class CuadrillaResumen {
  final List<Trabajador> activos;
  final List<Trabajador> inactivos;
  final List<Cuadrilla>  cuadrillas;
  final List<Cargo>      cargos;

  CuadrillaResumen({
    required this.activos, required this.inactivos,
    required this.cuadrillas, required this.cargos,
  });

  factory CuadrillaResumen.fromJson(Map<String, dynamic> j) => CuadrillaResumen(
        activos:    ((j['activos']   as List?) ?? [])
            .map((e) => Trabajador.fromJson(e as Map<String, dynamic>)).toList(),
        inactivos:  ((j['inactivos'] as List?) ?? [])
            .map((e) => Trabajador.fromJson(e as Map<String, dynamic>)).toList(),
        cuadrillas: ((j['cuadrillas'] as List?) ?? [])
            .map((e) => Cuadrilla.fromJson(e as Map<String, dynamic>)).toList(),
        cargos:     ((j['cargos']    as List?) ?? [])
            .map((e) => Cargo.fromJson(e as Map<String, dynamic>)).toList(),
      );
}

/// Marca de asistencia de un trabajador en una fecha concreta.
class Asistencia {
  final int?   id;
  final int    trabajadorId;
  final String fecha;      // YYYY-MM-DD
  final String estado;     // P | F | T | PM | D | FE
  final String observacion;

  Asistencia({
    this.id, required this.trabajadorId, required this.fecha,
    required this.estado, this.observacion = '',
  });

  factory Asistencia.fromJson(Map<String, dynamic> j) => Asistencia(
        id:           j['id'] as int?,
        trabajadorId: j['trabajador_id'] as int,
        fecha:        j['fecha'] ?? '',
        estado:       j['estado'] ?? 'P',
        observacion:  j['observacion'] ?? '',
      );
}

/// Una fila del log de actividad del sistema.
class RegistroActividad {
  final int    id;
  final String fecha;       // ISO datetime del backend
  final String accion;
  final String modulo;
  final String descripcion;
  final String usuario;

  RegistroActividad({
    required this.id, required this.fecha, required this.accion,
    required this.modulo, required this.descripcion, required this.usuario,
  });

  factory RegistroActividad.fromJson(Map<String, dynamic> j) => RegistroActividad(
        id:          j['id'] as int,
        fecha:       j['fecha'] ?? '',
        accion:      j['accion'] ?? '',
        modulo:      j['modulo'] ?? '',
        descripcion: j['descripcion'] ?? '',
        usuario:     j['usuario'] ?? 'Sistema',
      );
}

/// Configuración de empresa (singleton del backend).
class ConfigEmpresa {
  final String razonSocial;
  final String ruc;
  final String direccion;
  final String telefono;
  final String email;
  final String web;
  final String moneda;
  final String igv;
  final String colorPrimario; // '#RRGGBB'
  final String logoUrl;

  ConfigEmpresa({
    required this.razonSocial, required this.ruc, required this.direccion,
    required this.telefono, required this.email, required this.web,
    required this.moneda, required this.igv, required this.colorPrimario,
    required this.logoUrl,
  });

  factory ConfigEmpresa.fromJson(Map<String, dynamic> j) => ConfigEmpresa(
        razonSocial:   j['razon_social'] ?? '',
        ruc:           j['ruc'] ?? '',
        direccion:     j['direccion'] ?? '',
        telefono:      j['telefono'] ?? '',
        email:         j['email'] ?? '',
        web:           j['web'] ?? '',
        moneda:        j['moneda'] ?? 'S/.',
        igv:           j['igv']?.toString() ?? '18',
        colorPrimario: j['color_primario'] ?? '#2563eb',
        logoUrl:       j['logo_url'] ?? '',
      );
}

/// Producto del catálogo global compartido entre proyectos.
class Producto {
  final int    id;
  final String codigo;
  final String descripcion;
  final String categoria;   // MATERIAL | EQUIPO | EPP | UTIL | HERRAMIENTA | OTRO
  final String unidad;
  final bool   activo;

  Producto({
    required this.id, required this.codigo, required this.descripcion,
    required this.categoria, required this.unidad, required this.activo,
  });

  factory Producto.fromJson(Map<String, dynamic> j) => Producto(
        id:          j['id'] as int,
        codigo:      j['codigo'] ?? '',
        descripcion: j['descripcion'] ?? '',
        categoria:   j['categoria'] ?? 'MATERIAL',
        unidad:      j['unidad'] ?? 'UND',
        activo:      j['activo'] ?? true,
      );
}

/// Línea genérica de un documento de almacén (entrada / salida / cotización / OC).
class LineaDocumento {
  final int?   id;
  final int?   insumoId;
  final String descripcion;
  final String unidad;
  final String cantidad;
  final String precioUnitario;
  final String subtotal;
  final String observaciones;

  LineaDocumento({
    this.id, this.insumoId, required this.descripcion, required this.unidad,
    required this.cantidad, required this.precioUnitario,
    required this.subtotal, this.observaciones = '',
  });

  factory LineaDocumento.fromJson(Map<String, dynamic> j) => LineaDocumento(
        id:              j['id'] as int?,
        insumoId:        j['insumo_id'] as int?,
        descripcion:     j['insumo_descripcion'] ?? j['descripcion'] ?? '',
        unidad:          j['unidad'] ?? '',
        cantidad:        j['cantidad']?.toString() ?? '0',
        precioUnitario:  j['precio_unitario']?.toString() ?? '0',
        subtotal:        j['subtotal']?.toString() ?? '0',
        observaciones:   j['observaciones'] ?? '',
      );

  Map<String, dynamic> toPayload() => {
        if (insumoId != null) 'insumo_id':    insumoId,
        'descripcion':     descripcion,
        'unidad':          unidad,
        'cantidad':        cantidad,
        'precio_unitario': precioUnitario,
        'observaciones':   observaciones,
      };
}

/// Entrada (recepción en almacén).
class Entrada {
  final int    id;
  final String serie;
  final String numeroGuia;
  final String numeroCompleto;
  final String estado;         // PENDIENTE | ACEPTADO | RECHAZADO
  final String fecha;
  final String proveedor;
  final String descripcion;
  final String observaciones;
  final String motivoRechazo;
  final String total;
  final List<LineaDocumento> detalles;

  Entrada({
    required this.id, required this.serie, required this.numeroGuia,
    required this.numeroCompleto, required this.estado, required this.fecha,
    required this.proveedor, required this.descripcion,
    required this.observaciones, required this.motivoRechazo,
    required this.total, required this.detalles,
  });

  factory Entrada.fromJson(Map<String, dynamic> j) => Entrada(
        id:             j['id'] as int,
        serie:          j['serie'] ?? '',
        numeroGuia:     j['numero_guia'] ?? '',
        numeroCompleto: j['numero_completo'] ?? '',
        estado:         j['estado'] ?? '',
        fecha:          j['fecha'] ?? '',
        proveedor:      j['proveedor'] ?? '',
        descripcion:    j['descripcion'] ?? '',
        observaciones:  j['observaciones'] ?? '',
        motivoRechazo:  j['motivo_rechazo'] ?? '',
        total:          j['total']?.toString() ?? '0',
        detalles: ((j['detalles'] as List?) ?? [])
            .map((d) => LineaDocumento.fromJson(d as Map<String, dynamic>))
            .toList(),
      );
}

/// Salida (consumo desde almacén hacia obra / otro destino).
class Salida {
  final int    id;
  final String numero;
  final String fecha;
  final String destino;
  final String responsable;
  final String observaciones;
  final String total;
  final List<LineaDocumento> detalles;

  Salida({
    required this.id, required this.numero, required this.fecha,
    required this.destino, required this.responsable,
    required this.observaciones, required this.total, required this.detalles,
  });

  factory Salida.fromJson(Map<String, dynamic> j) => Salida(
        id:            j['id'] as int,
        numero:        j['numero'] ?? '',
        fecha:         j['fecha'] ?? '',
        destino:       j['destino'] ?? '',
        responsable:   j['responsable'] ?? '',
        observaciones: j['observaciones'] ?? '',
        total:         j['total']?.toString() ?? '0',
        detalles: ((j['detalles'] as List?) ?? [])
            .map((d) => LineaDocumento.fromJson(d as Map<String, dynamic>))
            .toList(),
      );

  String get numeroCompleto => 'SLD-$numero';
}

/// Cotización de un proveedor.
class Cotizacion {
  final int    id;
  final String numero;
  final String fecha;
  final String proveedor;
  final String ruc;
  final String estado;    // PENDIENTE | APROBADA | RECHAZADA
  final String observaciones;
  final String total;
  final int?   reqOrigenId;    // null si es cotización libre
  final String reqOrigenNum;   // '' si es cotización libre
  final List<LineaDocumento> detalles;

  Cotizacion({
    required this.id, required this.numero, required this.fecha,
    required this.proveedor, required this.ruc, required this.estado,
    required this.observaciones, required this.total,
    this.reqOrigenId, this.reqOrigenNum = '',
    required this.detalles,
  });

  factory Cotizacion.fromJson(Map<String, dynamic> j) => Cotizacion(
        id:            j['id'] as int,
        numero:        j['numero'] ?? '',
        fecha:         j['fecha'] ?? '',
        proveedor:     j['proveedor'] ?? '',
        ruc:           j['ruc'] ?? '',
        estado:        j['estado'] ?? '',
        observaciones: j['observaciones'] ?? '',
        total:         j['total']?.toString() ?? '0',
        reqOrigenId:   (j['req_origen_id'] as num?)?.toInt(),
        reqOrigenNum:  j['req_origen_num'] ?? '',
        detalles: ((j['detalles'] as List?) ?? [])
            .map((d) => LineaDocumento.fromJson(d as Map<String, dynamic>))
            .toList(),
      );

  String get numeroCompleto => 'COT$numero';
}

/// Orden de Compra.
class OrdenCompra {
  final int    id;
  final String numero;
  final String fecha;
  final String proveedor;
  final String estado;         // BORRADOR | ENVIADA | PARCIAL | COMPLETADA | ANULADA
  final String plazoEntrega;
  final String observaciones;
  final String total;
  final List<LineaDocumento> detalles;

  OrdenCompra({
    required this.id, required this.numero, required this.fecha,
    required this.proveedor, required this.estado,
    required this.plazoEntrega, required this.observaciones,
    required this.total, required this.detalles,
  });

  factory OrdenCompra.fromJson(Map<String, dynamic> j) => OrdenCompra(
        id:            j['id'] as int,
        numero:        j['numero'] ?? '',
        fecha:         j['fecha'] ?? '',
        proveedor:     j['proveedor'] ?? '',
        estado:        j['estado'] ?? '',
        plazoEntrega:  j['plazo_entrega'] ?? '',
        observaciones: j['observaciones'] ?? '',
        total:         j['total']?.toString() ?? '0',
        detalles: ((j['detalles'] as List?) ?? [])
            .map((d) => LineaDocumento.fromJson(d as Map<String, dynamic>))
            .toList(),
      );

  String get numeroCompleto => 'OC-$numero';
}

/// Parte diario de una máquina (RegistroMaquinaria en el backend).
class ParteMaquinaria {
  final int    id;
  final String fecha;
  final int?   maquinariaId;
  final String maquinariaNombre;
  final int?   numeroParte;
  final int?   numeroTurno;
  final String turnoLabel;
  final String? horaInicio;
  final String? horaFin;
  final String  horas;
  final String? combustible;
  final String  operador;
  final String  observacion;

  ParteMaquinaria({
    required this.id, required this.fecha, required this.maquinariaId,
    required this.maquinariaNombre, required this.numeroParte,
    required this.numeroTurno, required this.turnoLabel,
    required this.horaInicio, required this.horaFin,
    required this.horas, required this.combustible,
    required this.operador, required this.observacion,
  });

  factory ParteMaquinaria.fromJson(Map<String, dynamic> j) => ParteMaquinaria(
        id:                j['id'],
        fecha:             j['fecha'] ?? '',
        maquinariaId:      j['maquinaria_id'],
        maquinariaNombre:  j['maquinaria_nombre'] ?? '',
        numeroParte:       j['numero_parte'],
        numeroTurno:       j['numero_turno'],
        turnoLabel:        j['turno_label'] ?? '',
        horaInicio:        j['hora_inicio']?.toString(),
        horaFin:           j['hora_fin']?.toString(),
        horas:             j['horas']?.toString() ?? '0',
        combustible:       j['combustible']?.toString(),
        operador:          j['operador'] ?? '',
        observacion:       j['observacion'] ?? '',
      );
}

// ─── Almacén: Nueva Atención (Salida de material) ───────────────────────

/// Insumo del proyecto con stock_almacen > 0 (disponible para despachar).
/// Devuelto por `GET /proyectos/{pid}/salidas/insumos-buscar/`.
class InsumoConStock {
  final int    id;
  final String codigo;
  final String descripcion;
  final String unidad;
  final double stockAlmacen;

  InsumoConStock({
    required this.id, required this.codigo, required this.descripcion,
    required this.unidad, required this.stockAlmacen,
  });

  factory InsumoConStock.fromJson(Map<String, dynamic> j) => InsumoConStock(
        id:           (j['id'] as num).toInt(),
        codigo:       j['codigo'] ?? '',
        descripcion:  j['descripcion'] ?? '',
        unidad:       j['unidad'] ?? '',
        stockAlmacen: double.tryParse(j['stock_almacen']?.toString() ?? '0') ?? 0,
      );
}

/// Trabajador asignado a alguna cuadrilla del proyecto (responsable de
/// recoger el material). Devuelto por el autocomplete.
class TrabajadorChip {
  final int    id;
  final String nombre;
  final String dni;
  TrabajadorChip({required this.id, required this.nombre, this.dni = ''});
  factory TrabajadorChip.fromJson(Map<String, dynamic> j) => TrabajadorChip(
        id:     (j['id'] as num).toInt(),
        nombre: j['nombre'] ?? '',
        dni:    j['dni'] ?? '',
      );
}

// ─── Almacén: Recepción de guías ────────────────────────────────────────

/// Resumen de una guía EN_TRANSITO/ENTREGADO visto desde el panel del
/// Almacenero (endpoint `GET /proyectos/{pid}/almacen/guias/`).
class GuiaAlmacen {
  final int    id;
  final String numero;
  final String fechaEmision;   // YYYY-MM-DD
  final String fechaTraslado;
  final String motivo;
  final String origen;
  final String destino;
  final String transportista;
  final String conductor;
  final String placa;
  final int    itemsN;
  final String estado;         // EN_TRANSITO | ENTREGADO
  final bool   vistaPorAlmacen;
  final bool   yaRecepcionada;

  GuiaAlmacen({
    required this.id, required this.numero,
    required this.fechaEmision, required this.fechaTraslado,
    required this.motivo, required this.origen, required this.destino,
    required this.transportista, required this.conductor, required this.placa,
    required this.itemsN, required this.estado,
    required this.vistaPorAlmacen, required this.yaRecepcionada,
  });

  factory GuiaAlmacen.fromJson(Map<String, dynamic> j) => GuiaAlmacen(
        id:              (j['id'] as num).toInt(),
        numero:          j['numero'] ?? '',
        fechaEmision:    j['fecha_emision'] ?? '',
        fechaTraslado:   j['fecha_traslado'] ?? '',
        motivo:          j['motivo'] ?? '',
        origen:          j['origen'] ?? '',
        destino:         j['destino'] ?? '',
        transportista:   j['transportista'] ?? '',
        conductor:       j['conductor'] ?? '',
        placa:           j['placa'] ?? '',
        itemsN:          (j['items_n'] as num?)?.toInt() ?? 0,
        estado:          j['estado'] ?? '',
        vistaPorAlmacen: j['vista_por_almacen'] ?? false,
        yaRecepcionada:  j['ya_recepcionada']   ?? false,
      );
}

/// Ítem de una guía al momento de recepcionarla.
///
/// `cantidadGuia` es lo que despachó Logística. `stockActual` es el stock
/// físico actual (null si no se pudo asociar insumo).
class ItemRecepcion {
  final int    detalleGuiaPk;
  final String descripcion;
  final String unidad;
  final double cantidadGuia;
  final int?   insumoId;
  final double? stockActual;

  ItemRecepcion({
    required this.detalleGuiaPk, required this.descripcion,
    required this.unidad, required this.cantidadGuia,
    this.insumoId, this.stockActual,
  });

  factory ItemRecepcion.fromJson(Map<String, dynamic> j) => ItemRecepcion(
        detalleGuiaPk: (j['detalle_guia_pk'] as num).toInt(),
        descripcion:   j['descripcion'] ?? '',
        unidad:        j['unidad'] ?? '',
        cantidadGuia:  double.tryParse(j['cantidad_guia']?.toString() ?? '0') ?? 0,
        insumoId:      (j['insumo_id'] as num?)?.toInt(),
        stockActual:   j['stock_actual'] == null
            ? null
            : double.tryParse(j['stock_actual'].toString()),
      );
}

/// Detalle completo de una guía para la pantalla de recepción.
class GuiaRecepcion {
  final int    id;
  final String numero;
  final String fechaEmision;
  final String fechaTraslado;
  final String motivo;
  final String origen;
  final String destino;
  final String transportista;
  final String conductor;
  final String placa;
  final String licencia;
  final String observaciones;
  final String estado;
  final bool   yaRecepcionada;
  final List<ItemRecepcion> items;

  GuiaRecepcion({
    required this.id, required this.numero,
    required this.fechaEmision, required this.fechaTraslado,
    required this.motivo, required this.origen, required this.destino,
    required this.transportista, required this.conductor, required this.placa,
    required this.licencia, required this.observaciones,
    required this.estado, required this.yaRecepcionada,
    required this.items,
  });

  factory GuiaRecepcion.fromJson(Map<String, dynamic> j) => GuiaRecepcion(
        id:              (j['id'] as num).toInt(),
        numero:          j['numero'] ?? '',
        fechaEmision:    j['fecha_emision'] ?? '',
        fechaTraslado:   j['fecha_traslado'] ?? '',
        motivo:          j['motivo'] ?? '',
        origen:          j['origen'] ?? '',
        destino:         j['destino'] ?? '',
        transportista:   j['transportista'] ?? '',
        conductor:       j['conductor'] ?? '',
        placa:           j['placa'] ?? '',
        licencia:        j['licencia'] ?? '',
        observaciones:   j['observaciones'] ?? '',
        estado:          j['estado'] ?? '',
        yaRecepcionada:  j['ya_recepcionada'] ?? false,
        items: ((j['items'] as List?) ?? const [])
            .map((e) => ItemRecepcion.fromJson(e as Map<String, dynamic>))
            .toList(),
      );
}

from rest_framework import serializers

from apps.proyectos.models import Proyecto
from apps.presupuesto.models import InsumoPresupuesto
from apps.requerimientos.models import Requerimiento, DetalleRequerimiento
from apps.maquinaria.models import (
    Maquinaria, RegistroMaquinaria, Trabajador, Asistencia,
    Cuadrilla, TipoPersonal, IntegranteCuadrilla,
)
from apps.registro.models import RegistroAccion
from apps.configuracion.models import ConfigEmpresa
from apps.proyectos.models import Proyecto as ProyectoModel
from apps.catalogo.models import Producto
from apps.almacen.models import (
    Entrada, DetalleEntrada, Salida, DetalleSalida,
    Cotizacion, DetalleCotizacion, OrdenCompra, DetalleOrdenCompra,
)
from apps.logistica.models import (
    GuiaRemision, DetalleGuia,
    Proveedor, OrdenCompraLog, DetalleOrdenCompraLog,
)


class ProyectoSerializer(serializers.ModelSerializer):
    class Meta:
        model  = Proyecto
        fields = ['id', 'codigo', 'nombre', 'sector', 'estado']


class InsumoSerializer(serializers.ModelSerializer):
    """Insumo + saldo global disponible calculado en el momento."""
    saldo_disponible = serializers.SerializerMethodField()

    class Meta:
        model  = InsumoPresupuesto
        fields = [
            'id', 'codigo', 'descripcion', 'unidad',
            'cantidad_total', 'cantidad',
            'saldo_disponible',
        ]

    def get_saldo_disponible(self, obj):
        from apps.presupuesto.services import saldo_disponible_insumo
        return str(saldo_disponible_insumo(obj))


class DetalleRequerimientoSerializer(serializers.ModelSerializer):
    insumo_id   = serializers.PrimaryKeyRelatedField(
        source='insumo', queryset=InsumoPresupuesto.objects.all(),
        allow_null=True, required=False,
    )
    insumo_descripcion = serializers.SerializerMethodField(read_only=True)

    class Meta:
        model  = DetalleRequerimiento
        fields = [
            'id', 'insumo_id', 'insumo_descripcion',
            'codigo', 'descripcion', 'unidad',
            'cantidad', 'cantidad_requerida', 'cantidad_aprobada',
            'justificacion', 'observacion',
        ]

    def get_insumo_descripcion(self, obj):
        if obj.insumo:
            return obj.insumo.descripcion
        return obj.descripcion


class RequerimientoSerializer(serializers.ModelSerializer):
    detalles = DetalleRequerimientoSerializer(many=True, required=False)
    # Campo exclusivo de entrada — no se guarda en el modelo. Lo lee el view
    # para decidir si crear/enviar o idempotencia.
    client_uuid = serializers.UUIDField(write_only=True, required=False, allow_null=True)
    accion      = serializers.ChoiceField(
        choices=['borrador', 'enviar'],
        write_only=True, required=False, default='borrador',
    )

    class Meta:
        model  = Requerimiento
        fields = [
            'id', 'numero', 'numero_global', 'fecha',
            'origen', 'tipo', 'obra', 'solicitante', 'cargo_solicitante',
            'sector_obra', 'estado', 'observaciones',
            'es_ajuste', 'created_at',
            'detalles',
            'client_uuid', 'accion',
        ]
        read_only_fields = [
            'id', 'numero', 'numero_global', 'origen',
            'estado', 'created_at',
        ]


# ── Maquinaria ────────────────────────────────────────────────────────────

class MaquinariaSerializer(serializers.ModelSerializer):
    class Meta:
        model  = Maquinaria
        fields = [
            'id', 'codigo', 'nombre', 'tipo_equipo',
            'marca', 'modelo', 'placa', 'operador',
            'modalidad_costo', 'costo_hora', 'activo',
        ]


class RegistroMaquinariaSerializer(serializers.ModelSerializer):
    maquinaria_id = serializers.PrimaryKeyRelatedField(
        source='maquinaria', queryset=Maquinaria.objects.all(),
        required=True,
    )
    maquinaria_nombre = serializers.SerializerMethodField(read_only=True)
    turno_label       = serializers.CharField(read_only=True)

    class Meta:
        model  = RegistroMaquinaria
        fields = [
            'id', 'fecha',
            'maquinaria_id', 'maquinaria_nombre',
            'numero_parte', 'numero_turno', 'turno_label',
            'hora_inicio', 'hora_fin', 'horas',
            'combustible', 'operador', 'observacion',
            'created_at',
        ]
        read_only_fields = [
            'id', 'numero_parte', 'numero_turno', 'turno_label',
            'horas', 'created_at',
        ]

    def get_maquinaria_nombre(self, obj):
        if obj.maquinaria:
            return f'{obj.maquinaria.codigo} — {obj.maquinaria.nombre}'
        return obj.nombre or ''


# ── Personal ──────────────────────────────────────────────────────────────

class TrabajadorSerializer(serializers.ModelSerializer):
    cargo            = serializers.SerializerMethodField(read_only=True)
    cargo_id         = serializers.PrimaryKeyRelatedField(
        source='tipo_personal', queryset=TipoPersonal.objects.all(),
        allow_null=True, required=False,
    )
    nombre_completo  = serializers.SerializerMethodField(read_only=True)
    foto_url         = serializers.SerializerMethodField(read_only=True)
    cv_url           = serializers.SerializerMethodField(read_only=True)
    cuadrilla_nombre = serializers.CharField(read_only=True, default='')
    asistidas_mes    = serializers.IntegerField(read_only=True, default=0)
    faltas_mes       = serializers.IntegerField(read_only=True, default=0)

    class Meta:
        model  = Trabajador
        fields = [
            'id', 'nombres', 'apellidos', 'nombre_completo',
            'dni', 'telefono', 'email',
            'cargo', 'cargo_id',
            'anios_experiencia', 'fecha_ingreso',
            'foto_url', 'cv_url',
            'cuadrilla_nombre', 'asistidas_mes', 'faltas_mes',
            'activo',
        ]

    def get_cargo(self, obj):
        return obj.tipo_personal.nombre if obj.tipo_personal else ''

    def get_nombre_completo(self, obj):
        return obj.nombre_completo()

    def _abs_media(self, path):
        if not path:
            return ''
        request = self.context.get('request')
        if request is None:
            return path
        return request.build_absolute_uri(path)

    def get_foto_url(self, obj):
        try:
            return self._abs_media(obj.foto.url) if obj.foto else ''
        except (ValueError, AttributeError):
            return ''

    def get_cv_url(self, obj):
        try:
            return self._abs_media(obj.cv.url) if obj.cv else ''
        except (ValueError, AttributeError):
            return ''


class AsistenciaSerializer(serializers.ModelSerializer):
    trabajador_id = serializers.PrimaryKeyRelatedField(
        source='trabajador', queryset=Trabajador.objects.all(),
    )

    class Meta:
        model  = Asistencia
        fields = ['id', 'trabajador_id', 'fecha', 'estado', 'observacion']


class TipoPersonalSerializer(serializers.ModelSerializer):
    n_trabajadores = serializers.IntegerField(read_only=True, default=0)

    class Meta:
        model  = TipoPersonal
        fields = ['id', 'codigo', 'nombre', 'activo', 'n_trabajadores']


class CuadrillaSerializer(serializers.ModelSerializer):
    capataz_nombre = serializers.SerializerMethodField(read_only=True)
    n_integrantes  = serializers.IntegerField(read_only=True, default=0)

    class Meta:
        model  = Cuadrilla
        fields = [
            'id', 'nombre', 'descripcion', 'ubicacion',
            'capataz', 'capataz_nombre',
            'fecha_inicio', 'fecha_fin', 'activo',
            'n_integrantes',
        ]

    def get_capataz_nombre(self, obj):
        return obj.capataz.nombre_completo() if obj.capataz else ''


# ── Log de actividad ──────────────────────────────────────────────────────

class RegistroAccionSerializer(serializers.ModelSerializer):
    usuario = serializers.SerializerMethodField(read_only=True)

    class Meta:
        model  = RegistroAccion
        fields = ['id', 'fecha', 'accion', 'modulo', 'descripcion', 'usuario']

    def get_usuario(self, obj):
        if not obj.usuario:
            return 'Sistema'
        return obj.usuario.get_full_name() or obj.usuario.username


# ── Configuración de empresa (branding) ───────────────────────────────────

class ConfigEmpresaSerializer(serializers.ModelSerializer):
    logo_url = serializers.SerializerMethodField(read_only=True)

    class Meta:
        model  = ConfigEmpresa
        fields = [
            'razon_social', 'ruc', 'direccion', 'telefono', 'email', 'web',
            'moneda', 'igv', 'color_primario', 'logo_url',
        ]

    def get_logo_url(self, obj):
        """URL absoluta del logo a mostrar. Igual que la web: prioriza
        `imagen_marca` (la que aparece en el sidebar) y cae a `logo` como
        fallback. Esto hace que la app jale la misma imagen que la web."""
        req = self.context.get('request')
        if not req:
            return ''
        if obj.imagen_marca:
            return req.build_absolute_uri(obj.imagen_marca.url)
        if obj.logo:
            return req.build_absolute_uri(obj.logo.url)
        return ''


# ── Configuración / creación / edición de Proyecto ────────────────────────

class ProyectoFullSerializer(serializers.ModelSerializer):
    """Serializer completo del Proyecto para edición y creación desde mobile."""
    class Meta:
        model  = ProyectoModel
        fields = '__all__'
        read_only_fields = ['id', 'created_at']


# ── Catálogo ──────────────────────────────────────────────────────────────

class ProductoSerializer(serializers.ModelSerializer):
    class Meta:
        model  = Producto
        fields = ['id', 'codigo', 'descripcion', 'categoria', 'unidad', 'activo']


# ── Almacén: Entrada / Salida / Cotización / Orden de Compra ──────────────
#
# Para los documentos de almacén exponemos listas y un detalle con sus
# líneas. El Jefe de Obra en campo quiere ver qué llegó, qué salió y qué
# está cotizado; la creación plena de estos documentos sigue en la web
# (flujo complejo con guías, OC, aprobaciones). La única excepción es la
# Salida, que sí la puede registrar desde la obra.

class DetalleEntradaSerializer(serializers.ModelSerializer):
    insumo_id          = serializers.PrimaryKeyRelatedField(
        source='insumo', queryset=InsumoPresupuesto.objects.all(),
        allow_null=True, required=False,
    )
    insumo_descripcion = serializers.SerializerMethodField(read_only=True)
    subtotal           = serializers.SerializerMethodField(read_only=True)

    class Meta:
        model  = DetalleEntrada
        fields = [
            'id', 'insumo_id', 'insumo_descripcion',
            'descripcion', 'cantidad', 'precio_unitario', 'unidad',
            'observaciones', 'subtotal',
        ]

    def get_insumo_descripcion(self, obj):
        return obj.insumo.descripcion if obj.insumo else obj.descripcion

    def get_subtotal(self, obj):
        return str(obj.subtotal())


class EntradaSerializer(serializers.ModelSerializer):
    detalles = DetalleEntradaSerializer(many=True, read_only=True)
    total    = serializers.SerializerMethodField(read_only=True)
    numero_completo = serializers.SerializerMethodField(read_only=True)

    class Meta:
        model  = Entrada
        fields = [
            'id', 'estado', 'serie', 'numero_guia', 'numero_completo',
            'fecha', 'proveedor', 'descripcion', 'observaciones',
            'motivo_rechazo', 'created_at', 'detalles', 'total',
        ]

    def get_total(self, obj):
        return str(obj.total())

    def get_numero_completo(self, obj):
        return f'{obj.serie}-{obj.numero_guia}'


class DetalleSalidaSerializer(serializers.ModelSerializer):
    insumo_id          = serializers.PrimaryKeyRelatedField(
        source='insumo', queryset=InsumoPresupuesto.objects.all(),
        allow_null=True, required=False,
    )
    insumo_descripcion = serializers.SerializerMethodField(read_only=True)
    subtotal           = serializers.SerializerMethodField(read_only=True)

    class Meta:
        model  = DetalleSalida
        fields = [
            'id', 'insumo_id', 'insumo_descripcion',
            'descripcion', 'cantidad', 'precio_unitario', 'unidad',
            'observaciones', 'subtotal',
        ]

    def get_insumo_descripcion(self, obj):
        return obj.insumo.descripcion if obj.insumo else obj.descripcion

    def get_subtotal(self, obj):
        return str(obj.subtotal())


class SalidaSerializer(serializers.ModelSerializer):
    detalles = DetalleSalidaSerializer(many=True, read_only=True)
    total    = serializers.SerializerMethodField(read_only=True)

    class Meta:
        model  = Salida
        fields = [
            'id', 'numero', 'fecha', 'hora', 'destino', 'responsable',
            'proveedor', 'factura', 'observaciones', 'created_at',
            'detalles', 'total',
        ]

    def get_total(self, obj):
        return str(obj.total())


class DetalleCotizacionSerializer(serializers.ModelSerializer):
    insumo_id          = serializers.PrimaryKeyRelatedField(
        source='insumo', queryset=InsumoPresupuesto.objects.all(),
        allow_null=True, required=False,
    )
    insumo_descripcion = serializers.SerializerMethodField(read_only=True)
    subtotal           = serializers.SerializerMethodField(read_only=True)

    class Meta:
        model  = DetalleCotizacion
        fields = [
            'id', 'insumo_id', 'insumo_descripcion',
            'descripcion', 'cantidad', 'precio_unitario', 'unidad', 'subtotal',
        ]

    def get_insumo_descripcion(self, obj):
        return obj.insumo.descripcion if obj.insumo else obj.descripcion

    def get_subtotal(self, obj):
        return str(obj.subtotal())


class CotizacionSerializer(serializers.ModelSerializer):
    detalles        = DetalleCotizacionSerializer(many=True, read_only=True)
    total           = serializers.SerializerMethodField(read_only=True)
    req_origen_id   = serializers.SerializerMethodField(read_only=True)
    req_origen_num  = serializers.SerializerMethodField(read_only=True)

    class Meta:
        model  = Cotizacion
        fields = [
            'id', 'numero', 'fecha', 'proveedor', 'ruc', 'direccion',
            'celular', 'estado', 'observaciones', 'created_at',
            'detalles', 'total',
            'req_origen_id', 'req_origen_num',
        ]

    def get_total(self, obj):
        return str(obj.total())

    def get_req_origen_id(self, obj):
        return obj.requerimiento_origen_id

    def get_req_origen_num(self, obj):
        return obj.requerimiento_origen.numero if obj.requerimiento_origen else ''


class DetalleOrdenCompraSerializer(serializers.ModelSerializer):
    insumo_id          = serializers.PrimaryKeyRelatedField(
        source='insumo', queryset=InsumoPresupuesto.objects.all(),
        allow_null=True, required=False,
    )
    insumo_descripcion = serializers.SerializerMethodField(read_only=True)
    subtotal           = serializers.SerializerMethodField(read_only=True)

    class Meta:
        model  = DetalleOrdenCompra
        fields = [
            'id', 'insumo_id', 'insumo_descripcion',
            'descripcion', 'cantidad', 'precio_unitario', 'unidad', 'subtotal',
        ]

    def get_insumo_descripcion(self, obj):
        return obj.insumo.descripcion if obj.insumo else obj.descripcion

    def get_subtotal(self, obj):
        return str(obj.subtotal())


class OrdenCompraSerializer(serializers.ModelSerializer):
    detalles = DetalleOrdenCompraSerializer(many=True, read_only=True)
    total    = serializers.SerializerMethodField(read_only=True)

    class Meta:
        model  = OrdenCompra
        fields = [
            'id', 'numero', 'fecha', 'proveedor', 'estado',
            'plazo_entrega', 'observaciones', 'created_at',
            'detalles', 'total',
        ]

    def get_total(self, obj):
        return str(obj.total())


# ── Logística: Guía de Remisión ───────────────────────────────────────────

class DetalleGuiaSerializer(serializers.ModelSerializer):
    class Meta:
        model  = DetalleGuia
        fields = ['id', 'descripcion', 'unidad', 'cantidad']


class GuiaRemisionSerializer(serializers.ModelSerializer):
    detalles           = DetalleGuiaSerializer(many=True, read_only=True)
    transportista_nombre = serializers.SerializerMethodField(read_only=True)
    motivo_texto       = serializers.CharField(read_only=True)
    req_numero         = serializers.SerializerMethodField(read_only=True)

    class Meta:
        model  = GuiaRemision
        fields = [
            'id', 'numero', 'fecha_emision', 'fecha_traslado',
            'motivo', 'motivo_otro', 'motivo_texto',
            'origen', 'destino',
            'transportista', 'transportista_nombre',
            'placa', 'conductor', 'licencia',
            'peso_kg', 'observaciones', 'estado',
            'vista_por_almacen',
            'requerimiento', 'req_numero',
            'creado_en', 'detalles',
        ]

    def get_transportista_nombre(self, obj):
        return obj.transportista.nombre if obj.transportista else ''

    def get_req_numero(self, obj):
        return obj.requerimiento.numero if obj.requerimiento else ''


# ── Logística: Proveedor y Orden de Compra (nuevo flujo Compras) ──────────

class ProveedorSerializer(serializers.ModelSerializer):
    class Meta:
        model  = Proveedor
        fields = [
            'id', 'ruc', 'razon_social', 'nombre_comercial',
            'telefono', 'email', 'persona_contacto',
            'direccion', 'referencia',
            'estado_sunat', 'condicion_sunat',
            'tipo_contribuyente', 'fecha_inicio_actividades',
            'activo', 'created_at',
        ]


class DetalleOrdenCompraLogSerializer(serializers.ModelSerializer):
    insumo_id          = serializers.PrimaryKeyRelatedField(
        source='insumo', read_only=True,
    )
    insumo_descripcion = serializers.SerializerMethodField(read_only=True)
    subtotal           = serializers.SerializerMethodField(read_only=True)

    class Meta:
        model  = DetalleOrdenCompraLog
        fields = [
            'id', 'insumo_id', 'insumo_descripcion',
            'descripcion', 'unidad', 'cantidad', 'precio_unitario', 'subtotal',
        ]

    def get_insumo_descripcion(self, obj):
        return obj.insumo.descripcion if obj.insumo else obj.descripcion

    def get_subtotal(self, obj):
        return str(obj.subtotal())


class OrdenCompraLogSerializer(serializers.ModelSerializer):
    detalles         = DetalleOrdenCompraLogSerializer(many=True, read_only=True)
    proveedor_nombre = serializers.SerializerMethodField(read_only=True)
    proveedor_ruc    = serializers.SerializerMethodField(read_only=True)
    subtotal_items   = serializers.SerializerMethodField(read_only=True)
    total            = serializers.SerializerMethodField(read_only=True)
    items_n          = serializers.SerializerMethodField(read_only=True)

    class Meta:
        model  = OrdenCompraLog
        fields = [
            'id', 'numero', 'proveedor', 'proveedor_nombre', 'proveedor_ruc',
            'fecha_entrega', 'tipo_pago', 'numero_factura',
            'costo_envio', 'observaciones',
            'subtotal_items', 'total', 'items_n',
            'created_at', 'detalles',
        ]

    def get_proveedor_nombre(self, obj):
        return obj.proveedor.razon_social if obj.proveedor else ''

    def get_proveedor_ruc(self, obj):
        return obj.proveedor.ruc if obj.proveedor else ''

    def get_subtotal_items(self, obj):
        return str(obj.subtotal_items())

    def get_total(self, obj):
        return str(obj.total())

    def get_items_n(self, obj):
        return obj.detalles.count()

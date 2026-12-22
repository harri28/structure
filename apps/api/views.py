from decimal import Decimal, InvalidOperation

from django.contrib.auth import authenticate
from django.db import transaction
from django.shortcuts import get_object_or_404

from rest_framework import status
from rest_framework.authentication import TokenAuthentication
from rest_framework.authtoken.models import Token
from rest_framework.decorators import api_view, authentication_classes, permission_classes
from rest_framework.pagination import PageNumberPagination
from rest_framework.permissions import IsAuthenticated, AllowAny
from rest_framework.response import Response

from apps.proyectos.models import Proyecto
from apps.presupuesto.models import InsumoPresupuesto
from apps.requerimientos.models import Requerimiento, DetalleRequerimiento
from apps.requerimientos.views import _siguiente_numero, _siguiente_numero_global, _sync_snapshot
from apps.presupuesto.services import saldo_disponible_insumo, consolidar_por_insumo
from apps.maquinaria.models import (
    Maquinaria, RegistroMaquinaria, Trabajador, Asistencia,
    Cuadrilla, TipoPersonal, IntegranteCuadrilla,
)
from apps.registro.models import RegistroAccion
from apps.configuracion.models import ConfigEmpresa
from apps.catalogo.models import Producto
from apps.almacen.models import (
    Entrada, DetalleEntrada, Salida, DetalleSalida, Cotizacion, OrdenCompra,
)
from apps.logistica.models import (
    GuiaRemision, Proveedor, OrdenCompraLog, DetalleOrdenCompraLog,
)
from config.permisos import proyectos_visibles, tiene, permisos_dict

from .models import SyncLog
from .serializers import (
    ProyectoSerializer, InsumoSerializer, RequerimientoSerializer,
    MaquinariaSerializer, RegistroMaquinariaSerializer,
    TrabajadorSerializer, AsistenciaSerializer,
    TipoPersonalSerializer, CuadrillaSerializer,
    RegistroAccionSerializer,
    ConfigEmpresaSerializer, ProyectoFullSerializer,
    ProductoSerializer,
    EntradaSerializer, SalidaSerializer,
    CotizacionSerializer, OrdenCompraSerializer,
    GuiaRemisionSerializer,
    ProveedorSerializer, OrdenCompraLogSerializer,
)


# ── Auth ───────────────────────────────────────────────────────────────────

@api_view(['POST'])
@authentication_classes([])
@permission_classes([AllowAny])
def obtener_token(request):
    """POST /api/auth/token/ — login → devuelve token + datos básicos del usuario."""
    username = request.data.get('username', '').strip()
    password = request.data.get('password', '')
    user = authenticate(username=username, password=password)
    if not user or not user.is_active:
        return Response(
            {'detail': 'Usuario o contraseña incorrectos.'},
            status=status.HTTP_401_UNAUTHORIZED,
        )
    token, _ = Token.objects.get_or_create(user=user)
    rol_nombre = ''
    try:
        if user.perfil.rol:
            rol_nombre = user.perfil.rol.nombre
    except AttributeError:
        pass
    return Response({
        'token':     token.key,
        'user_id':   user.pk,
        'username':  user.username,
        'full_name': user.get_full_name() or user.username,
        'rol':       rol_nombre,
        'is_superuser': user.is_superuser,
        'permisos':  permisos_dict(user),
    })


@api_view(['GET'])
@authentication_classes([TokenAuthentication])
@permission_classes([IsAuthenticated])
def me(request):
    """GET /api/me/ — perfil + permisos efectivos del usuario autenticado.

    La app móvil consulta este endpoint al arrancar (y tras login) para decidir
    qué pantallas y botones mostrar. Misma lógica que `permisos_dict()` usada
    en la web (via context_processor `permisos_usuario`).
    """
    user = request.user
    rol_nombre = ''
    try:
        if user.perfil.rol:
            rol_nombre = user.perfil.rol.nombre
    except AttributeError:
        pass
    return Response({
        'user_id':      user.pk,
        'username':     user.username,
        'full_name':    user.get_full_name() or user.username,
        'rol':          rol_nombre,
        'is_superuser': user.is_superuser,
        'permisos':     permisos_dict(user),
    })


# ── Permisos de proyecto ───────────────────────────────────────────────────

def _proyecto_o_403(user, pk):
    """Devuelve el proyecto si el usuario tiene acceso, o levanta 404/403."""
    proyecto = get_object_or_404(Proyecto, pk=pk)
    if not proyectos_visibles(user).filter(pk=proyecto.pk).exists():
        return None
    return proyecto


# ── Proyectos ──────────────────────────────────────────────────────────────

@api_view(['GET'])
@authentication_classes([TokenAuthentication])
@permission_classes([IsAuthenticated])
def listar_proyectos(request):
    """GET /api/proyectos/ — proyectos visibles del usuario autenticado."""
    qs = proyectos_visibles(request.user).order_by('-id')
    return Response(ProyectoSerializer(qs, many=True).data)


# ── Insumos ────────────────────────────────────────────────────────────────

class InsumoPagination(PageNumberPagination):
    page_size = 25
    page_size_query_param = 'page_size'
    max_page_size = 100


@api_view(['GET'])
@authentication_classes([TokenAuthentication])
@permission_classes([IsAuthenticated])
def listar_insumos(request, proyecto_id):
    """GET /api/proyectos/{pid}/insumos/?q=abraz&page=1 — buscador paginado."""
    proyecto = _proyecto_o_403(request.user, proyecto_id)
    if proyecto is None:
        return Response({'detail': 'Sin acceso a este proyecto.'}, status=403)
    try:
        presupuesto = proyecto.presupuesto
    except Exception:
        return Response({'count': 0, 'next': None, 'previous': None, 'results': []})

    q = (request.GET.get('q') or '').strip()
    qs = presupuesto.insumos.all().order_by('codigo')
    if q:
        from django.db.models import Q
        qs = qs.filter(Q(descripcion__icontains=q) | Q(codigo__icontains=q))

    paginator = InsumoPagination()
    page = paginator.paginate_queryset(qs, request)
    data = InsumoSerializer(page, many=True).data
    return paginator.get_paginated_response(data)


# ── Requerimientos ─────────────────────────────────────────────────────────

@api_view(['GET'])
@authentication_classes([TokenAuthentication])
@permission_classes([IsAuthenticated])
def listar_requerimientos(request, proyecto_id):
    """GET /api/proyectos/{pid}/requerimientos/?mios=1&estado=BORRADOR"""
    proyecto = _proyecto_o_403(request.user, proyecto_id)
    if proyecto is None:
        return Response({'detail': 'Sin acceso a este proyecto.'}, status=403)
    qs = proyecto.requerimientos.filter(es_ajuste=False).prefetch_related('detalles__insumo')
    if request.GET.get('mios') == '1':
        qs = qs.filter(created_by=request.user)
    estado = request.GET.get('estado')
    if estado:
        qs = qs.filter(estado=estado)
    origen = request.GET.get('origen')
    if origen:
        qs = qs.filter(origen=origen)
    qs = qs.order_by('-created_at')[:200]
    return Response(RequerimientoSerializer(qs, many=True).data)


def _crear_requerimiento(user, proyecto, data):
    """Lógica compartida de creación. Devuelve (req, errores)."""
    serializer = RequerimientoSerializer(data=data)
    if not serializer.is_valid():
        return None, serializer.errors

    validated = serializer.validated_data
    detalles  = validated.pop('detalles', []) or []
    accion    = validated.pop('accion', 'borrador')
    validated.pop('client_uuid', None)  # ya lo procesó el view

    # Validar saldo global del presupuesto por insumo (misma lógica del web).
    pares = []
    for d in detalles:
        ins = d.get('insumo')
        cant = d.get('cantidad_requerida') or 0
        if ins and cant:
            pares.append((ins.pk, cant))
    pedido = consolidar_por_insumo(pares)
    errores_saldo = []
    insumos_por_id = {ins.pk: ins for ins in
                      InsumoPresupuesto.objects.filter(pk__in=pedido.keys())}
    for insumo_id, cant in pedido.items():
        ins = insumos_por_id.get(insumo_id)
        if not ins:
            continue
        disp = saldo_disponible_insumo(ins)
        if cant > disp:
            errores_saldo.append(
                f'"{ins.descripcion}": pediste {cant} pero solo quedan {disp} '
                f'{ins.unidad or "und"} disponibles en el presupuesto.'
            )
    if errores_saldo:
        return None, {'saldo': errores_saldo}

    # Determinar origen y estado según el rol del usuario.
    puede_aprobar = tiene(user, 'puede_aprobar_requerimientos')
    origen = 'OBRA' if puede_aprobar else 'ALMACEN'
    if puede_aprobar:
        estado = 'ENVIADO' if accion == 'enviar' else 'BORRADOR'
    else:
        # Almacenero no tiene borrador; va directo a SOLICITADO.
        estado = 'SOLICITADO'

    with transaction.atomic():
        req = Requerimiento(
            proyecto=proyecto,
            numero=_siguiente_numero(proyecto, origen=origen),
            numero_global=_siguiente_numero_global(),
            fecha=validated.get('fecha'),
            tipo=validated.get('tipo', 'MATERIAL'),
            obra=validated.get('obra', ''),
            solicitante=validated.get('solicitante', '') or (user.get_full_name() or user.username),
            cargo_solicitante=validated.get('cargo_solicitante', ''),
            sector_obra=validated.get('sector_obra', ''),
            observaciones=validated.get('observaciones', ''),
            estado=estado,
            origen=origen,
            created_by=user,
        )
        req.save()
        for d in detalles:
            det = DetalleRequerimiento(
                requerimiento=req,
                insumo=d.get('insumo'),
                codigo=d.get('codigo', ''),
                descripcion=d.get('descripcion', ''),
                unidad=d.get('unidad', ''),
                cantidad=d.get('cantidad', 0),
                cantidad_requerida=d.get('cantidad_requerida', 0),
                justificacion=d.get('justificacion', ''),
                observacion=d.get('observacion', ''),
            )
            _sync_snapshot(det)
    return req, None


@api_view(['POST'])
@authentication_classes([TokenAuthentication])
@permission_classes([IsAuthenticated])
def crear_requerimiento(request, proyecto_id):
    """POST /api/proyectos/{pid}/requerimientos/

    body:
      {
        "client_uuid": "<uuid>",        # opcional pero recomendado (idempotencia)
        "accion":      "borrador"|"enviar",
        "fecha":       "YYYY-MM-DD",
        "obra":        "...", "solicitante": "...", "cargo_solicitante": "...",
        "sector_obra": "...", "observaciones": "...",
        "detalles": [
          {"insumo_id": 5, "cantidad_requerida": "10.00", "unidad": "und", ...}
        ]
      }
    """
    proyecto = _proyecto_o_403(request.user, proyecto_id)
    if proyecto is None:
        return Response({'detail': 'Sin acceso a este proyecto.'}, status=403)
    if not tiene(request.user, 'puede_crear_requerimientos'):
        return Response({'detail': 'No tienes permiso para crear requerimientos.'}, status=403)

    # Idempotencia: si el client_uuid ya existe, devolvemos el REQ anterior.
    client_uuid = request.data.get('client_uuid')
    if client_uuid:
        previo = SyncLog.objects.filter(client_uuid=client_uuid).first()
        if previo and previo.requerimiento:
            return Response(
                RequerimientoSerializer(previo.requerimiento).data,
                status=status.HTTP_200_OK,
            )

    req, errores = _crear_requerimiento(request.user, proyecto, request.data)
    if errores:
        return Response(errores, status=status.HTTP_400_BAD_REQUEST)

    if client_uuid:
        SyncLog.objects.create(
            client_uuid=client_uuid, usuario=request.user,
            endpoint='requerimientos:crear', requerimiento=req,
        )
    return Response(RequerimientoSerializer(req).data, status=status.HTTP_201_CREATED)


@api_view(['GET'])
@authentication_classes([TokenAuthentication])
@permission_classes([IsAuthenticated])
def detalle_requerimiento(request, pk):
    """GET /api/requerimientos/{pk}/"""
    req = get_object_or_404(Requerimiento.objects.prefetch_related('detalles__insumo'), pk=pk)
    proyecto = _proyecto_o_403(request.user, req.proyecto_id)
    if proyecto is None:
        return Response({'detail': 'Sin acceso a este proyecto.'}, status=403)
    return Response(RequerimientoSerializer(req).data)


@api_view(['PATCH', 'PUT'])
@authentication_classes([TokenAuthentication])
@permission_classes([IsAuthenticated])
def actualizar_requerimiento(request, pk):
    """PATCH /api/requerimientos/{pk}/ — solo borrador propio.

    Body igual a crear_requerimiento. Reemplaza los detalles por el nuevo set.
    `accion=enviar` cambia el estado a ENVIADO.
    """
    req = get_object_or_404(Requerimiento, pk=pk)
    if _proyecto_o_403(request.user, req.proyecto_id) is None:
        return Response({'detail': 'Sin acceso a este proyecto.'}, status=403)
    if req.created_by_id != request.user.pk and not request.user.is_superuser:
        return Response({'detail': 'Solo el autor puede editar el requerimiento.'}, status=403)
    if req.estado != 'BORRADOR':
        return Response(
            {'detail': 'Solo se pueden editar requerimientos en BORRADOR.'},
            status=400,
        )

    data        = request.data
    accion      = data.get('accion', 'borrador')
    detalles_in = data.get('detalles') or []

    # Validar saldo por insumo (igual que al crear).
    pares = []
    for d in detalles_in:
        iid  = d.get('insumo_id')
        cant = d.get('cantidad_requerida') or 0
        try:
            cant_d = Decimal(str(cant))
        except (InvalidOperation, TypeError):
            cant_d = Decimal('0')
        if iid and cant_d:
            pares.append((iid, cant_d))
    pedido = consolidar_por_insumo(pares)
    errores_saldo = []
    insumos_por_id = {ins.pk: ins for ins in
                      InsumoPresupuesto.objects.filter(pk__in=pedido.keys())}
    for iid, cant in pedido.items():
        ins = insumos_por_id.get(iid)
        if not ins:
            continue
        # Como este REQ está en BORRADOR, no descuenta de saldo; comparamos directo.
        disp = saldo_disponible_insumo(ins)
        if cant > disp:
            errores_saldo.append(
                f'"{ins.descripcion}": pediste {cant} pero solo quedan {disp} '
                f'{ins.unidad or "und"} disponibles.'
            )
    if errores_saldo:
        return Response({'saldo': errores_saldo}, status=400)

    with transaction.atomic():
        for campo in ('fecha', 'obra', 'solicitante', 'cargo_solicitante',
                      'sector_obra', 'observaciones'):
            if campo in data:
                setattr(req, campo, data.get(campo) or '')
        if accion == 'enviar':
            req.estado = 'ENVIADO'
        req.save()

        # Reemplaza los detalles.
        req.detalles.all().delete()
        for d in detalles_in:
            iid = d.get('insumo_id')
            insumo = insumos_por_id.get(iid) if iid else None
            det = DetalleRequerimiento(
                requerimiento=req,
                insumo=insumo,
                codigo=d.get('codigo', ''),
                descripcion=d.get('descripcion', '') or (insumo.descripcion if insumo else ''),
                unidad=d.get('unidad', '') or (insumo.unidad if insumo else ''),
                cantidad=d.get('cantidad', 0) or 0,
                cantidad_requerida=d.get('cantidad_requerida', 0) or 0,
                justificacion=d.get('justificacion', ''),
                observacion=d.get('observacion', ''),
            )
            _sync_snapshot(det)

    req.refresh_from_db()
    return Response(RequerimientoSerializer(req).data)


@api_view(['DELETE'])
@authentication_classes([TokenAuthentication])
@permission_classes([IsAuthenticated])
def eliminar_requerimiento(request, pk):
    """DELETE /api/requerimientos/{pk}/ — solo borrador propio."""
    req = get_object_or_404(Requerimiento, pk=pk)
    if _proyecto_o_403(request.user, req.proyecto_id) is None:
        return Response({'detail': 'Sin acceso a este proyecto.'}, status=403)
    if req.created_by_id != request.user.pk and not request.user.is_superuser:
        return Response({'detail': 'Solo el autor puede eliminar el requerimiento.'}, status=403)
    if req.estado != 'BORRADOR':
        return Response(
            {'detail': 'Solo se pueden eliminar requerimientos en BORRADOR.'},
            status=400,
        )
    req.delete()
    return Response(status=204)


# ── Maquinaria ─────────────────────────────────────────────────────────────

@api_view(['GET'])
@authentication_classes([TokenAuthentication])
@permission_classes([IsAuthenticated])
def listar_maquinarias(request):
    """GET /api/maquinarias/?q=retroex — catálogo global, activas por default.

    Maquinaria no está scopada por proyecto en el modelo; es un catálogo global.
    Para armar un parte diario, el Jefe de Obra elige una máquina del catálogo
    y el RegistroMaquinaria que se crea queda asociado al proyecto.
    """
    if not tiene(request.user, 'puede_ver_maquinaria'):
        return Response({'detail': 'No tienes permiso para ver maquinaria.'}, status=403)
    qs = Maquinaria.objects.filter(activo=True).order_by('codigo')
    q = (request.GET.get('q') or '').strip()
    if q:
        from django.db.models import Q
        qs = qs.filter(
            Q(codigo__icontains=q) | Q(nombre__icontains=q) |
            Q(placa__icontains=q)  | Q(marca__icontains=q)
        )
    return Response(MaquinariaSerializer(qs[:200], many=True).data)


@api_view(['GET'])
@authentication_classes([TokenAuthentication])
@permission_classes([IsAuthenticated])
def listar_registros_maquinaria(request, proyecto_id):
    """GET /api/proyectos/{pid}/registros-maquinaria/?maquinaria_id=X

    Devuelve los últimos registros del proyecto. Si llega `maquinaria_id`, filtra
    por esa máquina. Ordena del más reciente al más antiguo.
    """
    if _proyecto_o_403(request.user, proyecto_id) is None:
        return Response({'detail': 'Sin acceso a este proyecto.'}, status=403)
    if not tiene(request.user, 'puede_ver_maquinaria', proyecto_id=proyecto_id):
        return Response({'detail': 'No tienes permiso para ver maquinaria.'}, status=403)
    qs = (RegistroMaquinaria.objects
          .filter(proyecto_id=proyecto_id)
          .select_related('maquinaria')
          .order_by('-fecha', '-numero_turno'))
    maq_id = request.GET.get('maquinaria_id')
    if maq_id:
        qs = qs.filter(maquinaria_id=maq_id)
    return Response(RegistroMaquinariaSerializer(qs[:200], many=True).data)


@api_view(['POST'])
@authentication_classes([TokenAuthentication])
@permission_classes([IsAuthenticated])
def crear_registro_maquinaria(request, proyecto_id):
    """POST /api/proyectos/{pid}/registros-maquinaria/

    body:
      {
        "client_uuid":   "<uuid>",     # idempotencia
        "maquinaria_id": 7,
        "fecha":         "YYYY-MM-DD",
        "hora_inicio":   "1234.5",     # horómetro
        "hora_fin":      "1242.0",
        "operador":      "Juan Pérez",
        "combustible":   "25.0",       # opcional
        "observacion":   "..."         # opcional
      }

    Valida que `hora_inicio` ≥ hora_fin del turno anterior de la misma máquina.
    """
    if _proyecto_o_403(request.user, proyecto_id) is None:
        return Response({'detail': 'Sin acceso a este proyecto.'}, status=403)
    if not tiene(request.user, 'puede_gestionar_maquinaria', proyecto_id=proyecto_id):
        return Response({'detail': 'No tienes permiso para registrar partes.'}, status=403)

    client_uuid = request.data.get('client_uuid')
    if client_uuid:
        previo = SyncLog.objects.filter(client_uuid=client_uuid).first()
        if previo and previo.registro_maquinaria:
            return Response(
                RegistroMaquinariaSerializer(previo.registro_maquinaria).data,
                status=200,
            )

    serializer = RegistroMaquinariaSerializer(data=request.data)
    if not serializer.is_valid():
        return Response(serializer.errors, status=400)

    v = serializer.validated_data
    maquinaria = v.get('maquinaria')
    hora_inicio = v.get('hora_inicio')
    hora_fin    = v.get('hora_fin')

    if hora_inicio is None or hora_fin is None:
        return Response(
            {'detail': 'hora_inicio y hora_fin son obligatorios.'}, status=400,
        )
    if hora_fin < hora_inicio:
        return Response(
            {'detail': 'El horómetro final no puede ser menor que el inicial.'},
            status=400,
        )

    # Horómetro nunca retrocede.
    ultimo = (RegistroMaquinaria.objects
              .filter(maquinaria=maquinaria, hora_fin__isnull=False)
              .order_by('-numero_turno').first())
    if ultimo and hora_inicio < ultimo.hora_fin:
        return Response(
            {'detail':
                f'El horómetro inicial ({hora_inicio}) no puede ser menor '
                f'que el final del turno anterior ({ultimo.hora_fin}).'},
            status=400,
        )

    with transaction.atomic():
        reg = RegistroMaquinaria(
            proyecto_id=proyecto_id,
            maquinaria=maquinaria,
            fecha=v.get('fecha'),
            hora_inicio=hora_inicio,
            hora_fin=hora_fin,
            operador=v.get('operador', '') or (maquinaria.operador if maquinaria else ''),
            combustible=v.get('combustible'),
            observacion=v.get('observacion', ''),
            # Copiamos la identificación de la máquina al snapshot del parte.
            codigo=maquinaria.codigo if maquinaria else '',
            nombre=maquinaria.nombre if maquinaria else '',
            tipo_equipo=maquinaria.tipo_equipo if maquinaria else '',
            marca=maquinaria.marca if maquinaria else '',
            modelo=maquinaria.modelo if maquinaria else '',
            placa=maquinaria.placa if maquinaria else '',
            modalidad_costo=maquinaria.modalidad_costo if maquinaria else '',
        )
        reg.save()
        if client_uuid:
            SyncLog.objects.create(
                client_uuid=client_uuid, usuario=request.user,
                endpoint='maquinaria:crear_registro', registro_maquinaria=reg,
            )

    return Response(RegistroMaquinariaSerializer(reg).data, status=201)


# ── Dashboard del proyecto ─────────────────────────────────────────────────

@api_view(['GET'])
@authentication_classes([TokenAuthentication])
@permission_classes([IsAuthenticated])
def dashboard_proyecto(request, proyecto_id):
    """GET /api/proyectos/{pid}/dashboard/ — KPIs del proyecto activo.

    Mismos datos que el dashboard web del Jefe de Obra, resumido para mobile:
    presupuesto con % de avance, requerimientos por estado, insumos en
    alerta, últimos movimientos, equipo activo y asistencia de hoy.
    """
    proyecto = _proyecto_o_403(request.user, proyecto_id)
    if proyecto is None:
        return Response({'detail': 'Sin acceso a este proyecto.'}, status=403)
    if not tiene(request.user, 'puede_ver_dashboard', proyecto_id=proyecto_id):
        return Response({'detail': 'No tienes permiso para ver el dashboard.'}, status=403)

    from datetime import date, timedelta
    from decimal import Decimal
    from django.db.models import Count, Sum, Q, Value, F, DecimalField as DFld
    from django.db.models.functions import Coalesce

    # ── Requerimientos por estado ───────────────────────────────────────
    reqs = (proyecto.requerimientos.filter(es_ajuste=False)
            .values('estado').annotate(n=Count('id')))
    reqs_por_estado = {r['estado']: r['n'] for r in reqs}

    mios_qs = proyecto.requerimientos.filter(es_ajuste=False, created_by=request.user)
    mios_total    = mios_qs.count()
    mios_en_vuelo = mios_qs.filter(estado__in=['BORRADOR','ENVIADO','EN_REVISION']).count()

    # Últimos 5 REQs del proyecto para "Actividad reciente"
    ultimos_reqs = []
    for r in (proyecto.requerimientos.filter(es_ajuste=False)
              .select_related('created_by')
              .order_by('-created_at')[:5]):
        ultimos_reqs.append({
            'id':          r.pk,
            'numero':      r.numero,
            'fecha':       r.fecha.isoformat() if r.fecha else '',
            'estado':      r.estado,
            'solicitante': r.solicitante or (
                r.created_by.get_full_name() if r.created_by else ''
            ),
        })

    # ── Presupuesto: total, avance y alertas de insumos ─────────────────
    total_insumos = 0
    pres_total_contrato = None
    costo_presupuestado = Decimal('0')
    costo_ejecutado     = Decimal('0')
    insumos_alerta = []
    try:
        pres = proyecto.presupuesto
        total_insumos = pres.insumos.count()
        try:
            pres_total_contrato = float(pres.total_presupuesto())
        except Exception:
            pres_total_contrato = None

        qs_ins = pres.insumos.annotate(
            total_aprobado=Coalesce(
                Sum('detallerequerimiento__cantidad_requerida',
                    filter=Q(detallerequerimiento__requerimiento__estado__in=[
                        'APROBADO','COTIZADO','ATENDIDO','PARCIAL'])),
                Value(0, output_field=DFld()),
            )
        )
        for ins in qs_ins:
            precio = ins.costo_unitario or Decimal('0')
            cupo   = ins.cantidad_total or ins.cantidad or Decimal('0')
            aprob  = Decimal(ins.total_aprobado or 0)
            costo_presupuestado += cupo * precio
            costo_ejecutado     += aprob * precio
            if cupo > 0 and aprob > 0:
                pct = float(aprob * 100 / cupo)
                if pct >= 80 or aprob > cupo:
                    insumos_alerta.append({
                        'nombre': (ins.descripcion or '')[:60],
                        'unidad': ins.unidad or '',
                        'cupo':   float(cupo),
                        'aprob':  float(aprob),
                        'pct':    round(pct, 1),
                        'excede': aprob > cupo,
                    })
        insumos_alerta.sort(key=lambda x: -x['pct'])
        insumos_alerta = insumos_alerta[:5]
    except Exception:
        pass

    pct_avance = 0.0
    if costo_presupuestado > 0:
        pct_avance = round(
            float(costo_ejecutado * 100 / costo_presupuestado), 2,
        )

    # ── Equipo del proyecto ─────────────────────────────────────────────
    from django.db import ProgrammingError, OperationalError
    def _safe(fn, default=0):
        try: return fn()
        except (ProgrammingError, OperationalError): return default

    from apps.maquinaria.models import Cuadrilla, Trabajador, Asistencia
    cuadrillas_activas   = _safe(lambda: Cuadrilla.objects.filter(
        proyecto=proyecto, activo=True).count())
    trabajadores_activos = _safe(lambda: Trabajador.objects.filter(
        proyecto=proyecto, activo=True).count())
    hoy = date.today()
    hace_30 = hoy - timedelta(days=30)
    maquinas_30d = _safe(lambda: (RegistroMaquinaria.objects
                                  .filter(proyecto=proyecto, fecha__gte=hace_30)
                                  .values('maquinaria').distinct().count()))
    asistencia_hoy = _safe(lambda: Asistencia.objects.filter(
        trabajador__proyecto=proyecto, fecha=hoy, estado='P',
    ).count())

    # ── Partes del mes (sigue siendo útil para mobile) ──────────────────
    partes_mes = (RegistroMaquinaria.objects
                  .filter(proyecto=proyecto, fecha__year=hoy.year,
                          fecha__month=hoy.month)
                  .count())

    return Response({
        'proyecto': {
            'id':     proyecto.pk,
            'codigo': proyecto.codigo,
            'nombre': proyecto.nombre,
            'estado': proyecto.estado,
        },
        'reqs': {
            'por_estado': reqs_por_estado,
            'total':      sum(reqs_por_estado.values()),
            'ultimos':    ultimos_reqs,
        },
        'mios': {
            'total':    mios_total,
            'en_vuelo': mios_en_vuelo,
        },
        'presupuesto': {
            'total_insumos':     total_insumos,
            'total_contrato':    pres_total_contrato,
            'costo_presupuesto': float(costo_presupuestado),
            'costo_ejecutado':   float(costo_ejecutado),
            'pct_avance':        pct_avance,
            'insumos_alerta':    insumos_alerta,
        },
        'equipo': {
            'cuadrillas_activas':   cuadrillas_activas,
            'trabajadores_activos': trabajadores_activos,
            'asistencia_hoy':       asistencia_hoy,
            'maquinas_30d':         maquinas_30d,
        },
        'maquinaria': {
            'total_maquinas_catalogo': Maquinaria.objects.filter(activo=True).count(),
            'partes_del_mes':          partes_mes,
        },
    })


# ── Insumo: detalle ────────────────────────────────────────────────────────

@api_view(['GET'])
@authentication_classes([TokenAuthentication])
@permission_classes([IsAuthenticated])
def detalle_insumo(request, proyecto_id, pk):
    """GET /api/proyectos/{pid}/insumos/{pk}/ — detalle con saldos y compromisos.

    Requiere `puede_ver_presupuesto` o `puede_ver_almacen`.
    """
    proyecto = _proyecto_o_403(request.user, proyecto_id)
    if proyecto is None:
        return Response({'detail': 'Sin acceso a este proyecto.'}, status=403)
    if not (tiene(request.user, 'puede_ver_presupuesto', proyecto_id=proyecto_id) or
            tiene(request.user, 'puede_ver_almacen', proyecto_id=proyecto_id)):
        return Response({'detail': 'Sin permiso.'}, status=403)

    try:
        presupuesto = proyecto.presupuesto
    except Exception:
        return Response({'detail': 'El proyecto no tiene presupuesto.'}, status=404)

    insumo = get_object_or_404(InsumoPresupuesto, pk=pk, presupuesto=presupuesto)
    disponible = saldo_disponible_insumo(insumo)
    comprometido = insumo.cantidad_total_efectiva() - disponible

    return Response({
        'id':               insumo.pk,
        'codigo':           insumo.codigo,
        'descripcion':      insumo.descripcion,
        'unidad':           insumo.unidad,
        'tipo':             insumo.tipo,
        'cantidad_total':   str(insumo.cantidad_total_efectiva()),
        'stock_almacen':    str(insumo.stock_almacen),
        'costo_unitario':   str(insumo.costo_unitario),
        'saldo_disponible': str(disponible),
        'comprometido':     str(comprometido),
    })


# ── Stock / Almacén: lista de insumos con stock físico ─────────────────────

@api_view(['GET'])
@authentication_classes([TokenAuthentication])
@permission_classes([IsAuthenticated])
def listar_stock(request, proyecto_id):
    """GET /api/proyectos/{pid}/stock/?q=...  — enfoque Almacén.

    Devuelve los insumos del presupuesto con énfasis en stock físico actual
    (`stock_almacen`). Mismo paginador que /insumos/.
    Requiere `puede_ver_almacen`.
    """
    proyecto = _proyecto_o_403(request.user, proyecto_id)
    if proyecto is None:
        return Response({'detail': 'Sin acceso a este proyecto.'}, status=403)
    if not tiene(request.user, 'puede_ver_almacen', proyecto_id=proyecto_id):
        return Response({'detail': 'Sin permiso.'}, status=403)

    try:
        presupuesto = proyecto.presupuesto
    except Exception:
        return Response({'count': 0, 'next': None, 'previous': None, 'results': []})

    q = (request.GET.get('q') or '').strip()
    qs = presupuesto.insumos.all().order_by('descripcion')
    if q:
        from django.db.models import Q
        qs = qs.filter(Q(descripcion__icontains=q) | Q(codigo__icontains=q))

    paginator = InsumoPagination()
    page = paginator.paginate_queryset(qs, request)
    data = InsumoSerializer(page, many=True).data
    return paginator.get_paginated_response(data)


# ── Personal / Asistencia ─────────────────────────────────────────────────

@api_view(['GET'])
@authentication_classes([TokenAuthentication])
@permission_classes([IsAuthenticated])
def listar_trabajadores(request, proyecto_id):
    """GET /api/proyectos/{pid}/trabajadores/?q=...&solo_activos=1 (default)."""
    if _proyecto_o_403(request.user, proyecto_id) is None:
        return Response({'detail': 'Sin acceso a este proyecto.'}, status=403)
    if not tiene(request.user, 'puede_gestionar_personal', proyecto_id=proyecto_id):
        return Response({'detail': 'Sin permiso para ver personal.'}, status=403)

    qs = Trabajador.objects.filter(proyecto_id=proyecto_id)
    if request.GET.get('solo_activos', '1') == '1':
        qs = qs.filter(activo=True)
    q = (request.GET.get('q') or '').strip()
    if q:
        from django.db.models import Q
        qs = qs.filter(
            Q(nombres__icontains=q) | Q(apellidos__icontains=q) |
            Q(dni__icontains=q)
        )
    qs = qs.order_by('apellidos', 'nombres')
    return Response(TrabajadorSerializer(qs[:500], many=True).data)


@api_view(['GET'])
@authentication_classes([TokenAuthentication])
@permission_classes([IsAuthenticated])
def asistencias_del_dia(request, proyecto_id):
    """GET /api/proyectos/{pid}/asistencias/?fecha=YYYY-MM-DD (default: hoy)."""
    if _proyecto_o_403(request.user, proyecto_id) is None:
        return Response({'detail': 'Sin acceso a este proyecto.'}, status=403)
    if not tiene(request.user, 'puede_gestionar_personal', proyecto_id=proyecto_id):
        return Response({'detail': 'Sin permiso.'}, status=403)

    from datetime import date
    fecha_str = request.GET.get('fecha')
    if fecha_str:
        from django.utils.dateparse import parse_date
        fecha = parse_date(fecha_str) or date.today()
    else:
        fecha = date.today()
    qs = Asistencia.objects.filter(
        trabajador__proyecto_id=proyecto_id, fecha=fecha,
    ).select_related('trabajador')
    return Response({
        'fecha':       fecha.isoformat(),
        'asistencias': AsistenciaSerializer(qs, many=True).data,
    })


@api_view(['POST'])
@authentication_classes([TokenAuthentication])
@permission_classes([IsAuthenticated])
def marcar_asistencia(request, proyecto_id):
    """POST /api/proyectos/{pid}/asistencias/

    body: {trabajador_id, fecha (YYYY-MM-DD), estado, observacion}
    Upsert por (trabajador, fecha) — unique_together del modelo.
    """
    if _proyecto_o_403(request.user, proyecto_id) is None:
        return Response({'detail': 'Sin acceso a este proyecto.'}, status=403)
    if not tiene(request.user, 'puede_gestionar_personal', proyecto_id=proyecto_id):
        return Response({'detail': 'Sin permiso.'}, status=403)

    serializer = AsistenciaSerializer(data=request.data)
    if not serializer.is_valid():
        return Response(serializer.errors, status=400)
    v = serializer.validated_data
    trabajador = v['trabajador']
    if trabajador.proyecto_id != int(proyecto_id):
        return Response(
            {'detail': 'El trabajador no pertenece a este proyecto.'}, status=400,
        )
    asist, _ = Asistencia.objects.update_or_create(
        trabajador=trabajador,
        fecha=v['fecha'],
        defaults={
            'estado':      v.get('estado', 'P'),
            'observacion': v.get('observacion', ''),
        },
    )
    return Response(AsistenciaSerializer(asist).data, status=200)


# ── Cuadrilla: Trabajadores (detalle/CRUD) ────────────────────────────────

def _trabajador_puede(request, trabajador):
    """True si el usuario puede gestionar personal en el proyecto del trabajador."""
    pid = trabajador.proyecto_id
    if _proyecto_o_403(request.user, pid) is None:
        return False
    return tiene(request.user, 'puede_gestionar_personal', proyecto_id=pid)


_CAMPOS_TRAB_EDIT = [
    'nombres', 'apellidos', 'dni', 'telefono', 'email',
    'fecha_ingreso', 'anios_experiencia',
]


def _asignar_trabajador(trabajador, data):
    """Copia los campos editables desde `data` al trabajador (sin guardar)."""
    for campo in _CAMPOS_TRAB_EDIT:
        if campo in data:
            valor = data.get(campo)
            if valor == '' and campo in ('fecha_ingreso', 'anios_experiencia'):
                valor = None
            setattr(trabajador, campo, valor)
    if 'cargo_id' in data:
        cargo_id = data.get('cargo_id')
        trabajador.tipo_personal = (
            TipoPersonal.objects.filter(pk=cargo_id).first() if cargo_id else None
        )


@api_view(['POST'])
@authentication_classes([TokenAuthentication])
@permission_classes([IsAuthenticated])
def crear_trabajador(request, proyecto_id):
    """POST /api/proyectos/{pid}/trabajadores/crear/

    body: {nombres*, apellidos*, dni, telefono, email, cargo_id, fecha_ingreso, anios_experiencia}
    """
    if _proyecto_o_403(request.user, proyecto_id) is None:
        return Response({'detail': 'Sin acceso a este proyecto.'}, status=403)
    if not tiene(request.user, 'puede_gestionar_personal', proyecto_id=proyecto_id):
        return Response({'detail': 'Sin permiso para crear personal.'}, status=403)

    nombres   = (request.data.get('nombres') or '').strip()
    apellidos = (request.data.get('apellidos') or '').strip()
    if not nombres or not apellidos:
        return Response(
            {'detail': 'Nombres y apellidos son obligatorios.'}, status=400,
        )
    trabajador = Trabajador(proyecto_id=proyecto_id, nombres=nombres, apellidos=apellidos)
    _asignar_trabajador(trabajador, request.data)
    trabajador.save()
    return Response(
        TrabajadorSerializer(trabajador, context={'request': request}).data,
        status=201,
    )


@api_view(['GET'])
@authentication_classes([TokenAuthentication])
@permission_classes([IsAuthenticated])
def detalle_trabajador(request, pk):
    """GET /api/trabajadores/{pk}/ — ficha completa."""
    trabajador = get_object_or_404(
        Trabajador.objects.select_related('tipo_personal', 'proyecto'),
        pk=pk,
    )
    if not _trabajador_puede(request, trabajador):
        return Response({'detail': 'Sin acceso.'}, status=403)
    return Response(
        TrabajadorSerializer(trabajador, context={'request': request}).data,
    )


@api_view(['PATCH'])
@authentication_classes([TokenAuthentication])
@permission_classes([IsAuthenticated])
def editar_trabajador(request, pk):
    """PATCH /api/trabajadores/{pk}/editar/ — edita los mismos campos que `crear_trabajador`."""
    trabajador = get_object_or_404(Trabajador, pk=pk)
    if not _trabajador_puede(request, trabajador):
        return Response({'detail': 'Sin permiso.'}, status=403)
    _asignar_trabajador(trabajador, request.data)
    nombres   = (request.data.get('nombres')   or trabajador.nombres).strip()
    apellidos = (request.data.get('apellidos') or trabajador.apellidos).strip()
    if not nombres or not apellidos:
        return Response(
            {'detail': 'Nombres y apellidos son obligatorios.'}, status=400,
        )
    trabajador.nombres   = nombres
    trabajador.apellidos = apellidos
    trabajador.save()
    return Response(
        TrabajadorSerializer(trabajador, context={'request': request}).data,
    )


@api_view(['POST'])
@authentication_classes([TokenAuthentication])
@permission_classes([IsAuthenticated])
def dar_baja_trabajador(request, pk):
    """POST /api/trabajadores/{pk}/dar-baja/"""
    trabajador = get_object_or_404(Trabajador, pk=pk)
    if not _trabajador_puede(request, trabajador):
        return Response({'detail': 'Sin permiso.'}, status=403)
    trabajador.activo = False
    trabajador.save(update_fields=['activo'])
    return Response({'ok': True, 'activo': False})


@api_view(['POST'])
@authentication_classes([TokenAuthentication])
@permission_classes([IsAuthenticated])
def reactivar_trabajador(request, pk):
    """POST /api/trabajadores/{pk}/reactivar/"""
    trabajador = get_object_or_404(Trabajador, pk=pk)
    if not _trabajador_puede(request, trabajador):
        return Response({'detail': 'Sin permiso.'}, status=403)
    trabajador.activo = True
    trabajador.save(update_fields=['activo'])
    return Response({'ok': True, 'activo': True})


# ── Cuadrilla: listado completo (resumen asistencia + cargos + cuadrillas) ─

@api_view(['GET'])
@authentication_classes([TokenAuthentication])
@permission_classes([IsAuthenticated])
def cuadrilla_resumen(request, proyecto_id):
    """GET /api/proyectos/{pid}/cuadrilla-resumen/

    Devuelve en una sola respuesta todo lo que necesita la pantalla
    `Cuadrilla` del mobile: trabajadores activos (con asistidas/faltas del
    mes y cuadrilla asociada), inactivos, cuadrillas y cargos. Replica el
    contexto del `registro_lista` de la web.
    """
    from datetime import date as _date
    from django.db.models import Count

    if _proyecto_o_403(request.user, proyecto_id) is None:
        return Response({'detail': 'Sin acceso a este proyecto.'}, status=403)
    if not tiene(request.user, 'puede_gestionar_personal', proyecto_id=proyecto_id):
        return Response({'detail': 'Sin permiso.'}, status=403)

    trabajadores_all = (
        Trabajador.objects
        .filter(proyecto_id=proyecto_id)
        .select_related('tipo_personal')
    )
    activos    = list(trabajadores_all.filter(activo=True).order_by('apellidos', 'nombres'))
    inactivos  = list(trabajadores_all.filter(activo=False).order_by('apellidos', 'nombres'))

    cuadrillas = (
        Cuadrilla.objects
        .filter(proyecto_id=proyecto_id)
        .select_related('capataz')
        .annotate(n_integrantes=Count('integrantes'))
        .order_by('nombre')
    )

    hoy = _date.today()
    mes_inicio = hoy.replace(day=1)
    asistencia_qs = Asistencia.objects.filter(
        trabajador__proyecto_id=proyecto_id,
        fecha__gte=mes_inicio, fecha__lte=hoy,
    )
    conteo_mes = {}
    for trab_id, estado in asistencia_qs.values_list('trabajador_id', 'estado'):
        entry = conteo_mes.setdefault(trab_id, {'asistidas': 0, 'faltas': 0})
        if estado == Asistencia.PRESENTE:
            entry['asistidas'] += 1
        elif estado == Asistencia.FALTA:
            entry['faltas'] += 1

    cuadrilla_por_trab = {}
    for ic in (IntegranteCuadrilla.objects
               .filter(cuadrilla__proyecto_id=proyecto_id)
               .select_related('cuadrilla')):
        cuadrilla_por_trab.setdefault(ic.trabajador_id, ic.cuadrilla.nombre)

    for t in activos:
        datos = conteo_mes.get(t.pk, {'asistidas': 0, 'faltas': 0})
        t.asistidas_mes    = datos['asistidas']
        t.faltas_mes       = datos['faltas']
        t.cuadrilla_nombre = cuadrilla_por_trab.get(t.pk, '')

    cargos = (
        TipoPersonal.objects
        .annotate(n_trabajadores=Count('trabajadores'))
        .order_by('codigo')
    )

    ctx = {'request': request}
    return Response({
        'proyecto_id': int(proyecto_id),
        'mes':         mes_inicio.isoformat(),
        'activos':     TrabajadorSerializer(activos,    many=True, context=ctx).data,
        'inactivos':   TrabajadorSerializer(inactivos,  many=True, context=ctx).data,
        'cuadrillas':  CuadrillaSerializer(cuadrillas,  many=True).data,
        'cargos':      TipoPersonalSerializer(cargos,   many=True).data,
    })


# ── Cuadrilla: cuadrillas (frentes) ───────────────────────────────────────

@api_view(['GET'])
@authentication_classes([TokenAuthentication])
@permission_classes([IsAuthenticated])
def listar_cuadrillas(request, proyecto_id):
    """GET /api/proyectos/{pid}/cuadrillas/ — lista con n_integrantes."""
    from django.db.models import Count
    if _proyecto_o_403(request.user, proyecto_id) is None:
        return Response({'detail': 'Sin acceso a este proyecto.'}, status=403)
    if not tiene(request.user, 'puede_gestionar_personal', proyecto_id=proyecto_id):
        return Response({'detail': 'Sin permiso.'}, status=403)
    qs = (
        Cuadrilla.objects
        .filter(proyecto_id=proyecto_id)
        .select_related('capataz')
        .annotate(n_integrantes=Count('integrantes'))
        .order_by('nombre')
    )
    return Response(CuadrillaSerializer(qs, many=True).data)


@api_view(['POST'])
@authentication_classes([TokenAuthentication])
@permission_classes([IsAuthenticated])
def crear_cuadrilla(request, proyecto_id):
    """POST /api/proyectos/{pid}/cuadrillas/crear/

    body: {nombre*, descripcion, capataz, ubicacion, fecha_inicio, fecha_fin, activo}
    """
    if _proyecto_o_403(request.user, proyecto_id) is None:
        return Response({'detail': 'Sin acceso a este proyecto.'}, status=403)
    if not tiene(request.user, 'puede_gestionar_personal', proyecto_id=proyecto_id):
        return Response({'detail': 'Sin permiso.'}, status=403)

    nombre = (request.data.get('nombre') or '').strip()
    if not nombre:
        return Response({'detail': 'El nombre es obligatorio.'}, status=400)

    capataz_id = request.data.get('capataz') or None
    capataz = None
    if capataz_id:
        capataz = Trabajador.objects.filter(
            pk=capataz_id, proyecto_id=proyecto_id,
        ).first()
        if not capataz:
            return Response(
                {'detail': 'El capataz no pertenece a este proyecto.'}, status=400,
            )

    cuadrilla = Cuadrilla.objects.create(
        proyecto_id   = proyecto_id,
        nombre        = nombre,
        descripcion   = (request.data.get('descripcion') or '').strip(),
        ubicacion     = (request.data.get('ubicacion')   or '').strip(),
        capataz       = capataz,
        fecha_inicio  = request.data.get('fecha_inicio') or None,
        fecha_fin     = request.data.get('fecha_fin')    or None,
        activo        = request.data.get('activo', True) in (True, 'true', '1', 'on'),
    )
    cuadrilla.n_integrantes = 0
    return Response(CuadrillaSerializer(cuadrilla).data, status=201)


@api_view(['GET'])
@authentication_classes([TokenAuthentication])
@permission_classes([IsAuthenticated])
def detalle_cuadrilla(request, pk):
    """GET /api/cuadrillas/{pk}/ — cuadrilla + integrantes."""
    from django.db.models import Count
    cuadrilla = get_object_or_404(
        Cuadrilla.objects.select_related('capataz', 'proyecto')
        .annotate(n_integrantes=Count('integrantes')),
        pk=pk,
    )
    pid = cuadrilla.proyecto_id
    if _proyecto_o_403(request.user, pid) is None:
        return Response({'detail': 'Sin acceso.'}, status=403)
    if not tiene(request.user, 'puede_gestionar_personal', proyecto_id=pid):
        return Response({'detail': 'Sin permiso.'}, status=403)
    integrantes = (
        cuadrilla.integrantes
        .select_related('trabajador', 'trabajador__tipo_personal')
    )
    ctx = {'request': request}
    data = CuadrillaSerializer(cuadrilla).data
    data['integrantes'] = TrabajadorSerializer(
        [ic.trabajador for ic in integrantes], many=True, context=ctx,
    ).data
    return Response(data)


# ── Cuadrilla: Cargos (TipoPersonal) ──────────────────────────────────────

@api_view(['GET'])
@authentication_classes([TokenAuthentication])
@permission_classes([IsAuthenticated])
def listar_cargos(request):
    """GET /api/cargos/ — catálogo global de cargos (TipoPersonal) con n_trabajadores."""
    from django.db.models import Count
    qs = (
        TipoPersonal.objects
        .annotate(n_trabajadores=Count('trabajadores'))
        .order_by('codigo')
    )
    return Response(TipoPersonalSerializer(qs, many=True).data)


@api_view(['POST'])
@authentication_classes([TokenAuthentication])
@permission_classes([IsAuthenticated])
def crear_cargo(request):
    """POST /api/cargos/crear/  body: {nombre*}

    Autogenera código a partir del nombre, replicando la lógica web.
    Requiere `puede_gestionar_personal` en cualquier proyecto visible.
    """
    import unicodedata as _ud
    visibles = proyectos_visibles(request.user)
    tiene_permiso = any(
        tiene(request.user, 'puede_gestionar_personal', proyecto_id=p.pk)
        for p in visibles[:1]
    ) or request.user.is_superuser
    if not tiene_permiso:
        return Response({'detail': 'Sin permiso.'}, status=403)

    nombre = (request.data.get('nombre') or '').strip()[:100]
    if not nombre:
        return Response({'detail': 'El nombre del cargo es obligatorio.'}, status=400)
    if TipoPersonal.objects.filter(nombre__iexact=nombre).exists():
        return Response(
            {'detail': f'Ya existe un cargo con el nombre "{nombre}".'}, status=400,
        )

    base = _ud.normalize('NFKD', nombre).encode('ASCII', 'ignore').decode('ASCII')
    base = ''.join(ch for ch in base.upper() if ch.isalnum())[:16] or 'CARGO'
    codigo, n = base, 1
    while TipoPersonal.objects.filter(codigo=codigo).exists():
        n += 1
        sufijo = str(n)
        codigo = (base[: max(1, 20 - len(sufijo))]) + sufijo
    cargo = TipoPersonal.objects.create(
        codigo=codigo, nombre=nombre, costo_hora=0, activo=True,
    )
    cargo.n_trabajadores = 0
    return Response(TipoPersonalSerializer(cargo).data, status=201)


@api_view(['DELETE'])
@authentication_classes([TokenAuthentication])
@permission_classes([IsAuthenticated])
def eliminar_cargo(request, pk):
    """DELETE /api/cargos/{pk}/eliminar/ — solo si no hay trabajadores asignados."""
    cargo = get_object_or_404(TipoPersonal, pk=pk)
    if cargo.trabajadores.exists():
        return Response(
            {'detail': f'No se puede eliminar "{cargo.nombre}": hay trabajadores asignados.'},
            status=400,
        )
    cargo.delete()
    return Response({'ok': True})


# ── Cuadrilla: Asistencia masiva ──────────────────────────────────────────

@api_view(['POST'])
@authentication_classes([TokenAuthentication])
@permission_classes([IsAuthenticated])
def asistencia_registrar_masivo(request, proyecto_id):
    """POST /api/proyectos/{pid}/asistencias/masivo/

    body: {
        fecha: 'YYYY-MM-DD',
        presentes: [trab_id, ...],   # ids de trabajadores presentes; el resto activo = FALTA
        observaciones: ''
    }
    Upsert por (trabajador, fecha). Solo toca trabajadores activos del proyecto.
    """
    from datetime import date as _date

    if _proyecto_o_403(request.user, proyecto_id) is None:
        return Response({'detail': 'Sin acceso a este proyecto.'}, status=403)
    if not tiene(request.user, 'puede_gestionar_personal', proyecto_id=proyecto_id):
        return Response({'detail': 'Sin permiso.'}, status=403)

    fecha_str = (request.data.get('fecha') or '').strip()
    try:
        fecha = _date.fromisoformat(fecha_str)
    except (ValueError, TypeError):
        return Response({'detail': 'Fecha inválida (usa YYYY-MM-DD).'}, status=400)

    presentes_raw = request.data.get('presentes') or []
    try:
        presentes = {int(x) for x in presentes_raw}
    except (TypeError, ValueError):
        return Response({'detail': 'Lista de presentes inválida.'}, status=400)

    obs = (request.data.get('observaciones') or '').strip()[:200]

    activos = set(
        Trabajador.objects
        .filter(proyecto_id=proyecto_id, activo=True)
        .values_list('pk', flat=True)
    )
    cambios = 0
    for trab_id in activos:
        estado = Asistencia.PRESENTE if trab_id in presentes else Asistencia.FALTA
        Asistencia.objects.update_or_create(
            trabajador_id=trab_id, fecha=fecha,
            defaults={'estado': estado, 'observacion': obs},
        )
        cambios += 1
    return Response({
        'ok':      True,
        'fecha':   fecha.isoformat(),
        'total':   cambios,
        'presentes': len(presentes & activos),
    })


# ── Registro de actividad ─────────────────────────────────────────────────

class ActividadPagination(PageNumberPagination):
    page_size = 50
    page_size_query_param = 'page_size'
    max_page_size = 200


@api_view(['GET'])
@authentication_classes([TokenAuthentication])
@permission_classes([IsAuthenticated])
def listar_actividad(request):
    """GET /api/actividad/?modulo=...&accion=...&page=N

    RegistroAccion no está scopado por proyecto en el modelo; devolvemos el
    log global (filtrable por módulo/acción). Requiere `puede_ver_actividad`.
    """
    if not tiene(request.user, 'puede_ver_actividad'):
        return Response({'detail': 'Sin permiso para ver actividad.'}, status=403)
    qs = RegistroAccion.objects.select_related('usuario').order_by('-fecha')
    modulo = request.GET.get('modulo')
    accion = request.GET.get('accion')
    if modulo:
        qs = qs.filter(modulo=modulo)
    if accion:
        qs = qs.filter(accion=accion)
    paginator = ActividadPagination()
    page = paginator.paginate_queryset(qs, request)
    return paginator.get_paginated_response(
        RegistroAccionSerializer(page, many=True).data,
    )


# ── Configuración de empresa (branding + datos) ────────────────────────────

@api_view(['GET'])
@authentication_classes([TokenAuthentication])
@permission_classes([IsAuthenticated])
def get_empresa(request):
    """GET /api/empresa/ — devuelve config empresa (singleton).

    Autenticado pero sin permiso adicional: la app necesita el color/logo para
    pintarse ni bien el usuario logea. La edición sí requiere permiso.
    """
    emp = ConfigEmpresa.get()
    return Response(ConfigEmpresaSerializer(emp, context={'request': request}).data)


@api_view(['PATCH'])
@authentication_classes([TokenAuthentication])
@permission_classes([IsAuthenticated])
def editar_empresa(request):
    """PATCH /api/empresa/ — edita config empresa. Requiere `puede_configurar_empresa`.

    Nota: la app móvil no edita empresa (es solo lectura — todo se gestiona
    desde la web). Este endpoint sigue existiendo por si en el futuro un
    cliente lo necesita.
    """
    if not tiene(request.user, 'puede_configurar_empresa'):
        return Response({'detail': 'Sin permiso.'}, status=403)
    emp = ConfigEmpresa.get()
    s = ConfigEmpresaSerializer(emp, data=request.data, partial=True,
                                context={'request': request})
    if not s.is_valid():
        return Response(s.errors, status=400)
    s.save()
    return Response(s.data)


# ── Proyecto: configuración y creación ─────────────────────────────────────

@api_view(['GET'])
@authentication_classes([TokenAuthentication])
@permission_classes([IsAuthenticated])
def detalle_proyecto(request, proyecto_id):
    """GET /api/proyectos/{pid}/ — ficha completa del proyecto."""
    proyecto = _proyecto_o_403(request.user, proyecto_id)
    if proyecto is None:
        return Response({'detail': 'Sin acceso a este proyecto.'}, status=403)
    return Response(ProyectoFullSerializer(proyecto).data)


@api_view(['PATCH'])
@authentication_classes([TokenAuthentication])
@permission_classes([IsAuthenticated])
def editar_proyecto(request, proyecto_id):
    """PATCH /api/proyectos/{pid}/ — edita datos del proyecto.

    Requiere `puede_configurar_proyecto` sobre ESE proyecto.
    """
    proyecto = _proyecto_o_403(request.user, proyecto_id)
    if proyecto is None:
        return Response({'detail': 'Sin acceso a este proyecto.'}, status=403)
    if not tiene(request.user, 'puede_configurar_proyecto', proyecto_id=proyecto_id):
        return Response({'detail': 'Sin permiso para configurar este proyecto.'}, status=403)
    s = ProyectoFullSerializer(proyecto, data=request.data, partial=True)
    if not s.is_valid():
        return Response(s.errors, status=400)
    s.save()
    return Response(s.data)


@api_view(['POST'])
@authentication_classes([TokenAuthentication])
@permission_classes([IsAuthenticated])
def crear_proyecto(request):
    """POST /api/proyectos/crear/ — crea un nuevo proyecto. Requiere `puede_crear_proyectos`."""
    if not tiene(request.user, 'puede_crear_proyectos'):
        return Response({'detail': 'Sin permiso para crear proyectos.'}, status=403)
    s = ProyectoFullSerializer(data=request.data)
    if not s.is_valid():
        return Response(s.errors, status=400)
    proyecto = s.save()
    return Response(ProyectoFullSerializer(proyecto).data, status=201)


# ── Catálogo global de productos ──────────────────────────────────────────

class CatalogoPagination(PageNumberPagination):
    page_size = 50
    page_size_query_param = 'page_size'
    max_page_size = 200


@api_view(['GET'])
@authentication_classes([TokenAuthentication])
@permission_classes([IsAuthenticated])
def listar_productos(request):
    """GET /api/catalogo/productos/?q=&categoria=&page=N

    Catálogo compartido entre proyectos. Devuelve activos por default.
    """
    qs = Producto.objects.all().order_by('categoria', 'codigo')
    if request.GET.get('solo_activos', '1') == '1':
        qs = qs.filter(activo=True)
    q = (request.GET.get('q') or '').strip()
    if q:
        from django.db.models import Q
        qs = qs.filter(Q(descripcion__icontains=q) | Q(codigo__icontains=q))
    categoria = request.GET.get('categoria')
    if categoria:
        qs = qs.filter(categoria=categoria)
    paginator = CatalogoPagination()
    page = paginator.paginate_queryset(qs, request)
    return paginator.get_paginated_response(
        ProductoSerializer(page, many=True).data
    )


@api_view(['POST'])
@authentication_classes([TokenAuthentication])
@permission_classes([IsAuthenticated])
def crear_producto(request):
    """POST /api/catalogo/productos/crear/"""
    if not tiene(request.user, 'puede_editar_catalogo'):
        return Response({'detail': 'Sin permiso para editar el catálogo.'}, status=403)
    s = ProductoSerializer(data=request.data)
    if not s.is_valid():
        return Response(s.errors, status=400)
    s.save()
    return Response(s.data, status=201)


@api_view(['PATCH'])
@authentication_classes([TokenAuthentication])
@permission_classes([IsAuthenticated])
def editar_producto(request, pk):
    """PATCH /api/catalogo/productos/{pk}/editar/"""
    if not tiene(request.user, 'puede_editar_catalogo'):
        return Response({'detail': 'Sin permiso para editar el catálogo.'}, status=403)
    producto = get_object_or_404(Producto, pk=pk)
    s = ProductoSerializer(producto, data=request.data, partial=True)
    if not s.is_valid():
        return Response(s.errors, status=400)
    s.save()
    return Response(s.data)


# ── Almacén: Entradas ─────────────────────────────────────────────────────

def _puede_ver_entradas(user, proyecto_id):
    """Entradas las registra el Almacenero, pero Logística (Almacén Log)
    también las consulta. Aceptamos ambas familias de permisos."""
    return (tiene(user, 'puede_gestionar_entradas', proyecto_id=proyecto_id) or
            tiene(user, 'puede_gestionar_almacen_log', proyecto_id=proyecto_id))


@api_view(['GET'])
@authentication_classes([TokenAuthentication])
@permission_classes([IsAuthenticated])
def listar_entradas(request, proyecto_id):
    """GET /api/proyectos/{pid}/entradas/?estado=ACEPTADO"""
    if _proyecto_o_403(request.user, proyecto_id) is None:
        return Response({'detail': 'Sin acceso a este proyecto.'}, status=403)
    if not _puede_ver_entradas(request.user, proyecto_id):
        return Response({'detail': 'Sin permiso.'}, status=403)
    qs = (Entrada.objects.filter(proyecto_id=proyecto_id)
          .order_by('-fecha', '-id'))
    estado = request.GET.get('estado')
    if estado:
        qs = qs.filter(estado=estado)
    return Response(EntradaSerializer(qs[:200], many=True).data)


@api_view(['GET'])
@authentication_classes([TokenAuthentication])
@permission_classes([IsAuthenticated])
def detalle_entrada(request, pk):
    """GET /api/entradas/{pk}/"""
    entrada = get_object_or_404(
        Entrada.objects.prefetch_related('detalles__insumo'), pk=pk,
    )
    if _proyecto_o_403(request.user, entrada.proyecto_id) is None:
        return Response({'detail': 'Sin acceso a este proyecto.'}, status=403)
    if not _puede_ver_entradas(request.user, entrada.proyecto_id):
        return Response({'detail': 'Sin permiso.'}, status=403)
    return Response(EntradaSerializer(entrada).data)


# ── Almacén: Recepción de guías (Almacenero) ──────────────────────────────

def _puede_recepcionar(user, proyecto_id):
    """El Almacenero recepciona guías (puede_gestionar_entradas). Un Superadmin
    o Jefe de Obra también pueden si tienen el permiso."""
    return tiene(user, 'puede_gestionar_entradas', proyecto_id=proyecto_id)


def _stock_actual_por_insumo(proyecto_id):
    """{insumo_id: Decimal} — stock físico calculado (sum(entradas) - sum(salidas))."""
    from django.db.models import Sum
    entradas = {
        r['insumo_id']: r['total']
        for r in DetalleEntrada.objects
        .filter(entrada__proyecto_id=proyecto_id, insumo__isnull=False)
        .values('insumo_id').annotate(total=Sum('cantidad'))
    }
    salidas = {
        r['insumo_id']: r['total']
        for r in DetalleSalida.objects
        .filter(salida__proyecto_id=proyecto_id, insumo__isnull=False)
        .values('insumo_id').annotate(total=Sum('cantidad'))
    }
    out = {}
    for iid, e in entradas.items():
        out[iid] = (e or Decimal('0')) - (salidas.get(iid) or Decimal('0'))
    for iid, s in salidas.items():
        out.setdefault(iid, Decimal('0') - (s or Decimal('0')))
    return out


@api_view(['GET'])
@authentication_classes([TokenAuthentication])
@permission_classes([IsAuthenticated])
def almacen_guias_lista(request, proyecto_id):
    """GET /api/proyectos/{pid}/almacen/guias/

    Lista las guías EN_TRANSITO y ENTREGADO (excluye PENDIENTE y ANULADO)
    del proyecto, pensada para el panel de recepción del Almacenero.

    Cada item devuelve: numero, fechas, origen, destino, transportista,
    conductor, items_n, estado, vista_por_almacen, ya_recepcionada
    (si existe una Entrada ligada a la guía).
    """
    from apps.logistica.models import GuiaRemision

    if _proyecto_o_403(request.user, proyecto_id) is None:
        return Response({'detail': 'Sin acceso a este proyecto.'}, status=403)
    if not _puede_recepcionar(request.user, proyecto_id):
        return Response({'detail': 'Sin permiso.'}, status=403)

    qs = (GuiaRemision.objects
          .filter(proyecto_id=proyecto_id,
                  estado__in=['EN_TRANSITO', 'ENTREGADO'])
          .select_related('transportista', 'requerimiento')
          .prefetch_related('detalles')
          .order_by('-fecha_emision', '-pk'))

    # Qué guías ya tienen Entrada registrada
    ids_recepcionadas = set(
        Entrada.objects.filter(proyecto_id=proyecto_id, guia__in=qs)
        .values_list('guia_id', flat=True)
    )

    data = []
    for g in qs:
        data.append({
            'id':                g.pk,
            'numero':            g.numero,
            'fecha_emision':     g.fecha_emision.isoformat() if g.fecha_emision else '',
            'fecha_traslado':    g.fecha_traslado.isoformat() if g.fecha_traslado else '',
            'motivo':            g.motivo_texto,
            'origen':            g.origen,
            'destino':           g.destino,
            'transportista':     g.transportista.razon_social if g.transportista else '',
            'conductor':         g.conductor,
            'placa':             g.placa,
            'items_n':           g.detalles.count(),
            'estado':            g.estado,
            'vista_por_almacen': g.vista_por_almacen,
            'ya_recepcionada':   g.pk in ids_recepcionadas,
        })
    return Response(data)


@api_view(['GET'])
@authentication_classes([TokenAuthentication])
@permission_classes([IsAuthenticated])
def almacen_guia_recepcion(request, pk):
    """GET /api/almacen/guias/{pk}/recepcion/

    Detalle de la guía para pantalla de recepción. Al abrir, marca la guía
    como `vista_por_almacen=True`. Devuelve items con su DetalleGuia pk,
    descripción, unidad, cantidad de la guía, insumo asociado (match por
    descripción iexact contra `InsumoPresupuesto`) y stock actual.
    """
    from apps.logistica.models import GuiaRemision

    guia = get_object_or_404(
        GuiaRemision.objects.select_related('transportista', 'requerimiento', 'proyecto')
        .prefetch_related('detalles'),
        pk=pk,
    )
    if _proyecto_o_403(request.user, guia.proyecto_id) is None:
        return Response({'detail': 'Sin acceso a este proyecto.'}, status=403)
    if not _puede_recepcionar(request.user, guia.proyecto_id):
        return Response({'detail': 'Sin permiso.'}, status=403)

    if not guia.vista_por_almacen:
        guia.vista_por_almacen = True
        guia.save(update_fields=['vista_por_almacen'])

    ya_recepcionada = Entrada.objects.filter(guia=guia).exists()
    stock_por_insumo = _stock_actual_por_insumo(guia.proyecto_id)

    items = []
    for d in guia.detalles.all():
        ins = None
        try:
            ins = guia.proyecto.presupuesto.insumos.filter(
                descripcion__iexact=d.descripcion,
            ).first()
        except Exception:
            pass
        items.append({
            'detalle_guia_pk': d.pk,
            'descripcion':     d.descripcion,
            'unidad':          d.unidad,
            'cantidad_guia':   str(d.cantidad),
            'insumo_id':       ins.pk if ins else None,
            'stock_actual':    str(stock_por_insumo.get(ins.pk, Decimal('0'))) if ins else None,
        })

    return Response({
        'id':             guia.pk,
        'numero':         guia.numero,
        'fecha_emision':  guia.fecha_emision.isoformat() if guia.fecha_emision else '',
        'fecha_traslado': guia.fecha_traslado.isoformat() if guia.fecha_traslado else '',
        'motivo':         guia.motivo_texto,
        'origen':         guia.origen,
        'destino':        guia.destino,
        'transportista':  guia.transportista.razon_social if guia.transportista else '',
        'conductor':      guia.conductor,
        'placa':          guia.placa,
        'licencia':       guia.licencia,
        'observaciones':  guia.observaciones,
        'estado':         guia.estado,
        'requerimiento_id': guia.requerimiento_id,
        'ya_recepcionada':  ya_recepcionada,
        'items':          items,
    })


@api_view(['POST'])
@authentication_classes([TokenAuthentication])
@permission_classes([IsAuthenticated])
def almacen_guia_recepcionar(request, pk):
    """POST /api/almacen/guias/{pk}/recepcion/

    Registra la recepción de la guía: crea la `Entrada` (una sola por guía)
    y los `DetalleEntrada` de los items marcados. Marca la guía como
    `ENTREGADO`. El stock físico se actualiza automáticamente porque se
    calcula `sum(entradas) - sum(salidas)`.

    body: {
      proveedor?: str,             # default = conductor/transportista
      observaciones?: str,
      items: [                     # solo los que el almacenero acepta
        { detalle_guia_pk, cantidad_recibida, observaciones? }
      ]
    }

    Si la guía ya tenía Entrada, se actualiza (idempotente). Los items que
    no estén en el payload se eliminan de la Entrada.
    """
    from apps.logistica.models import GuiaRemision
    from datetime import date as _date

    guia = get_object_or_404(
        GuiaRemision.objects.select_related('transportista', 'requerimiento', 'proyecto')
        .prefetch_related('detalles'),
        pk=pk,
    )
    if _proyecto_o_403(request.user, guia.proyecto_id) is None:
        return Response({'detail': 'Sin acceso a este proyecto.'}, status=403)
    if not _puede_recepcionar(request.user, guia.proyecto_id):
        return Response({'detail': 'Sin permiso.'}, status=403)

    if guia.estado == 'ANULADO':
        return Response({'detail': 'La guía está anulada.'}, status=400)

    items_raw = request.data.get('items') or []
    if not items_raw:
        return Response(
            {'detail': 'Marca al menos un ítem para recepcionar.'}, status=400,
        )

    # Validar items contra los DetalleGuia de la guía
    detalles_por_pk = {d.pk: d for d in guia.detalles.all()}
    items_validos = []
    for it in items_raw:
        try:
            dg_pk = int(it.get('detalle_guia_pk') or 0)
            cant  = Decimal(str(it.get('cantidad_recibida') or '0'))
        except (InvalidOperation, ValueError, TypeError):
            continue
        dg = detalles_por_pk.get(dg_pk)
        if dg is None or cant <= 0:
            continue
        items_validos.append({
            'detalle_guia': dg,
            'cantidad':     cant,
            'obs':          (it.get('observaciones') or '').strip()[:300],
        })

    if not items_validos:
        return Response(
            {'detail': 'Los ítems enviados no son válidos.'}, status=400,
        )

    with transaction.atomic():
        # Crear o encontrar la Entrada ligada a la guía
        entrada = Entrada.objects.filter(guia=guia).first()
        proveedor = (
            request.data.get('proveedor') or guia.conductor
            or (guia.transportista.razon_social if guia.transportista else '')
        ).strip()[:200]

        if entrada is None:
            entrada = Entrada.objects.create(
                proyecto      = guia.proyecto,
                guia          = guia,
                requerimiento = guia.requerimiento,
                serie         = (guia.numero or '')[:10],
                numero_guia   = guia.numero,
                fecha         = _date.today(),
                proveedor     = proveedor,
                descripcion   = guia.motivo_texto[:300],
                observaciones = (request.data.get('observaciones') or '').strip(),
                estado        = 'ACEPTADO',
            )
        else:
            entrada.proveedor     = proveedor
            if request.data.get('observaciones') is not None:
                entrada.observaciones = (request.data.get('observaciones') or '').strip()
            entrada.save(update_fields=['proveedor', 'observaciones'])
            # Idempotencia: borrar los detalles previos y recrearlos
            entrada.detalles.all().delete()

        # Crear DetalleEntrada por cada item recibido
        for it in items_validos:
            dg = it['detalle_guia']
            # Buscar el insumo por descripción (mismo criterio que la web)
            ins = None
            try:
                ins = guia.proyecto.presupuesto.insumos.filter(
                    descripcion__iexact=dg.descripcion,
                ).first()
            except Exception:
                pass
            det = DetalleEntrada(
                entrada         = entrada,
                insumo          = ins,
                descripcion     = dg.descripcion[:400],
                unidad          = dg.unidad[:20],
                cantidad        = it['cantidad'],
                precio_unitario = Decimal('0'),
                detalle_guia    = dg,
                observaciones   = it['obs'],
            )
            det.save()

        # Marcar la guía como ENTREGADO
        if guia.estado != 'ENTREGADO':
            guia.estado = 'ENTREGADO'
            guia.save(update_fields=['estado'])

    return Response({
        'ok':           True,
        'entrada_id':   entrada.pk,
        'numero_guia':  entrada.numero_guia,
        'items':        entrada.detalles.count(),
        'estado_guia':  guia.estado,
    }, status=201)


# ── Almacén: Salidas ──────────────────────────────────────────────────────

def _siguiente_numero_salida(proyecto):
    """SLD-<correlativo> por proyecto, 3 dígitos."""
    ultima = (Salida.objects.filter(proyecto=proyecto)
              .order_by('-id').first())
    try:
        actual = int((ultima.numero if ultima else '0')) if (ultima and (ultima.numero or '').isdigit()) else 0
    except (ValueError, TypeError):
        actual = 0
    if ultima and not str(actual).strip():
        actual = Salida.objects.filter(proyecto=proyecto).count()
    return str(actual + 1).zfill(3)


@api_view(['GET'])
@authentication_classes([TokenAuthentication])
@permission_classes([IsAuthenticated])
def listar_salidas(request, proyecto_id):
    """GET /api/proyectos/{pid}/salidas/"""
    if _proyecto_o_403(request.user, proyecto_id) is None:
        return Response({'detail': 'Sin acceso a este proyecto.'}, status=403)
    if not tiene(request.user, 'puede_gestionar_salidas', proyecto_id=proyecto_id):
        return Response({'detail': 'Sin permiso.'}, status=403)
    qs = (Salida.objects.filter(proyecto_id=proyecto_id)
          .order_by('-fecha', '-id'))
    return Response(SalidaSerializer(qs[:200], many=True).data)


@api_view(['GET'])
@authentication_classes([TokenAuthentication])
@permission_classes([IsAuthenticated])
def detalle_salida(request, pk):
    """GET /api/salidas/{pk}/"""
    salida = get_object_or_404(
        Salida.objects.prefetch_related('detalles__insumo'), pk=pk,
    )
    if _proyecto_o_403(request.user, salida.proyecto_id) is None:
        return Response({'detail': 'Sin acceso a este proyecto.'}, status=403)
    if not tiene(request.user, 'puede_gestionar_salidas',
                 proyecto_id=salida.proyecto_id):
        return Response({'detail': 'Sin permiso.'}, status=403)
    return Response(SalidaSerializer(salida).data)


@api_view(['POST'])
@authentication_classes([TokenAuthentication])
@permission_classes([IsAuthenticated])
def crear_salida(request, proyecto_id):
    """POST /api/proyectos/{pid}/salidas/crear/

    Crea una Salida (= "Atención" en la web) replicando las validaciones de
    `apps/almacen/views.py::atencion_crear`:
      - ≥ 1 ítem, cada uno con `insumo_id` del proyecto.
      - No permite el mismo insumo repetido.
      - `cantidad > 0` y `cantidad ≤ insumo.stock_almacen`.
      - Correlativo por proyecto en `Salida.numero` con zfill(4).

    body: {
      "fecha":        "YYYY-MM-DD" (default hoy),
      "hora":         "HH:MM" (opcional),
      "destino":      "...",
      "responsable":  "...",   # texto libre
      "trabajador_id": 12,      # opcional (Trabajador del proyecto)
      "observaciones": "...",
      "items": [{ "insumo_id": 7, "cantidad": "2" }]
    }

    Al guardar, los signals post_save de `DetalleSalida` descuentan
    `InsumoPresupuesto.stock_almacen` automáticamente.
    """
    import datetime as _dt
    from django.db.models import Max

    proyecto = _proyecto_o_403(request.user, proyecto_id)
    if proyecto is None:
        return Response({'detail': 'Sin acceso a este proyecto.'}, status=403)
    if not tiene(request.user, 'puede_gestionar_salidas', proyecto_id=proyecto_id):
        return Response({'detail': 'Sin permiso.'}, status=403)

    # Acepta tanto 'items' (nombre nuevo que usa la web) como 'detalles' (legacy).
    items_raw = request.data.get('items') or request.data.get('detalles') or []
    if not items_raw:
        return Response(
            {'detail': 'La atención necesita al menos un material.'}, status=400,
        )

    items = []
    insumos_vistos = set()
    for i, raw in enumerate(items_raw, start=1):
        if not isinstance(raw, dict):
            return Response({'detail': f'Fila {i}: formato inválido.'}, status=400)
        iid = raw.get('insumo_id')
        if not iid:
            return Response(
                {'detail': f'Fila {i}: debes elegir un material.'}, status=400,
            )
        if iid in insumos_vistos:
            return Response(
                {'detail': f'Fila {i}: material repetido en la atención.'}, status=400,
            )
        insumos_vistos.add(iid)
        insumo = InsumoPresupuesto.objects.filter(
            pk=iid, presupuesto__proyecto=proyecto,
        ).first()
        if insumo is None:
            return Response(
                {'detail': f'Fila {i}: el insumo no pertenece al proyecto.'}, status=400,
            )
        try:
            cantidad = Decimal(str(raw.get('cantidad') or '0'))
        except (InvalidOperation, TypeError):
            return Response({'detail': f'Fila {i}: cantidad inválida.'}, status=400)
        if cantidad <= 0:
            return Response({'detail': f'Fila {i}: cantidad debe ser > 0.'}, status=400)
        stock = insumo.stock_almacen or Decimal('0')
        if cantidad > stock:
            return Response({
                'detail': (f'Fila {i} ({insumo.codigo}): cantidad {cantidad} '
                           f'supera el stock disponible ({stock}).')
            }, status=400)
        items.append({'insumo': insumo, 'cantidad': cantidad})

    # Correlativo zfill(4), mismo esquema que atencion_crear web
    ult = proyecto.salidas.aggregate(m=Max('numero'))['m']
    try:
        siguiente = int(ult or '0') + 1
    except (ValueError, TypeError):
        siguiente = (proyecto.salidas.count() or 0) + 1

    fecha_str = (request.data.get('fecha') or '').strip()
    try:
        fecha = _dt.date.fromisoformat(fecha_str) if fecha_str else _dt.date.today()
    except ValueError:
        fecha = _dt.date.today()

    hora = None
    hora_str = (request.data.get('hora') or '').strip()
    if hora_str:
        try:
            hora = _dt.time.fromisoformat(hora_str)
        except ValueError:
            hora = None

    trabajador = None
    trabajador_id = request.data.get('trabajador_id')
    if trabajador_id:
        from apps.maquinaria.models import Trabajador
        trabajador = Trabajador.objects.filter(
            pk=trabajador_id, proyecto=proyecto,
        ).first()

    with transaction.atomic():
        salida = Salida.objects.create(
            proyecto      = proyecto,
            numero        = str(siguiente).zfill(4),
            fecha         = fecha,
            hora          = hora,
            destino       = (request.data.get('destino') or '').strip()[:200],
            responsable   = ((request.data.get('responsable') or '').strip()[:150]
                             or request.user.get_full_name() or request.user.username),
            trabajador    = trabajador,
            observaciones = (request.data.get('observaciones') or '').strip(),
        )
        for it in items:
            DetalleSalida.objects.create(
                salida          = salida,
                insumo          = it['insumo'],
                descripcion     = it['insumo'].descripcion,
                unidad          = it['insumo'].unidad,
                cantidad        = it['cantidad'],
                precio_unitario = Decimal('0'),
            )
    # Los signals post_save descuentan stock_almacen de cada insumo.
    return Response(SalidaSerializer(salida).data, status=201)


# ── Almacén: Salidas — autocompletes para el form "Nueva atención" ────────

@api_view(['GET'])
@authentication_classes([TokenAuthentication])
@permission_classes([IsAuthenticated])
def salida_insumos_buscar(request, proyecto_id):
    """GET /api/proyectos/{pid}/salidas/insumos-buscar/?q=

    Autocomplete de insumos del proyecto con `stock_almacen > 0`
    (disponibles para despachar). Replica `api_insumos_buscar` web.
    """
    from django.db.models import Q
    if _proyecto_o_403(request.user, proyecto_id) is None:
        return Response({'detail': 'Sin acceso a este proyecto.'}, status=403)
    if not tiene(request.user, 'puede_gestionar_salidas', proyecto_id=proyecto_id):
        return Response({'detail': 'Sin permiso.'}, status=403)

    q = (request.GET.get('q') or '').strip()
    qs = InsumoPresupuesto.objects.filter(
        presupuesto__proyecto_id=proyecto_id,
        stock_almacen__gt=0,
    )
    if q:
        qs = qs.filter(Q(codigo__icontains=q) | Q(descripcion__icontains=q))
    qs = qs.order_by('codigo', 'descripcion')[:50]
    return Response({'items': [{
        'id':            i.pk,
        'codigo':        i.codigo,
        'descripcion':   i.descripcion,
        'unidad':        i.unidad,
        'stock_almacen': str(i.stock_almacen or 0),
    } for i in qs]})


@api_view(['GET'])
@authentication_classes([TokenAuthentication])
@permission_classes([IsAuthenticated])
def salida_trabajadores_buscar(request, proyecto_id):
    """GET /api/proyectos/{pid}/salidas/trabajadores-buscar/?q=

    Autocomplete de responsables = integrantes de alguna Cuadrilla del
    proyecto. Replica `api_trabajadores_buscar` web.
    """
    from django.db.models import Q
    from apps.maquinaria.models import Trabajador

    if _proyecto_o_403(request.user, proyecto_id) is None:
        return Response({'detail': 'Sin acceso a este proyecto.'}, status=403)
    if not tiene(request.user, 'puede_gestionar_salidas', proyecto_id=proyecto_id):
        return Response({'detail': 'Sin permiso.'}, status=403)

    q = (request.GET.get('q') or '').strip()
    qs = Trabajador.objects.filter(
        proyecto_id=proyecto_id,
        membresias__cuadrilla__proyecto_id=proyecto_id,
    ).distinct()
    if q:
        qs = qs.filter(Q(nombres__icontains=q) | Q(apellidos__icontains=q) |
                       Q(dni__icontains=q))
    qs = qs.order_by('apellidos', 'nombres')[:20]
    return Response({'items': [{
        'id':     t.pk,
        'nombre': f'{t.apellidos}, {t.nombres}'.strip(', '),
        'dni':    t.dni or '',
    } for t in qs]})


# ── Almacén: Cotizaciones y Órdenes de Compra (solo lectura) ──────────────

def _puede_ver_cotizaciones(user, proyecto_id):
    """Cotizaciones las opera Logística. El permiso `puede_gestionar_cotizaciones`
    del grupo Almacén es vestigio histórico pero sigue aceptado."""
    return (tiene(user, 'puede_gestionar_cotizaciones_log', proyecto_id=proyecto_id) or
            tiene(user, 'puede_gestionar_cotizaciones',     proyecto_id=proyecto_id))


def _puede_ver_oc(user, proyecto_id):
    """OC viene de la COT aprobada: lo opera Logística."""
    return (tiene(user, 'puede_gestionar_oc',               proyecto_id=proyecto_id) or
            tiene(user, 'puede_gestionar_cotizaciones_log', proyecto_id=proyecto_id) or
            tiene(user, 'puede_gestionar_logistica',        proyecto_id=proyecto_id))


@api_view(['GET'])
@authentication_classes([TokenAuthentication])
@permission_classes([IsAuthenticated])
def listar_cotizaciones(request, proyecto_id):
    """GET /api/proyectos/{pid}/cotizaciones/?estado=APROBADA"""
    if _proyecto_o_403(request.user, proyecto_id) is None:
        return Response({'detail': 'Sin acceso a este proyecto.'}, status=403)
    if not _puede_ver_cotizaciones(request.user, proyecto_id):
        return Response({'detail': 'Sin permiso.'}, status=403)
    qs = (Cotizacion.objects.filter(proyecto_id=proyecto_id)
          .order_by('-fecha', '-id'))
    estado = request.GET.get('estado')
    if estado:
        qs = qs.filter(estado=estado)
    return Response(CotizacionSerializer(qs[:200], many=True).data)


@api_view(['GET'])
@authentication_classes([TokenAuthentication])
@permission_classes([IsAuthenticated])
def detalle_cotizacion(request, pk):
    """GET /api/cotizaciones/{pk}/"""
    cot = get_object_or_404(
        Cotizacion.objects.prefetch_related('detalles__insumo'), pk=pk,
    )
    if _proyecto_o_403(request.user, cot.proyecto_id) is None:
        return Response({'detail': 'Sin acceso a este proyecto.'}, status=403)
    if not _puede_ver_cotizaciones(request.user, cot.proyecto_id):
        return Response({'detail': 'Sin permiso.'}, status=403)
    return Response(CotizacionSerializer(cot).data)


def _puede_gestionar_cotizaciones(user, proyecto_id):
    """Para acciones de escritura (aprobar / rechazar). Acepta tanto el
    permiso de Logística como el vestigio de Almacén."""
    return (tiene(user, 'puede_gestionar_cotizaciones_log', proyecto_id=proyecto_id) or
            tiene(user, 'puede_gestionar_cotizaciones',     proyecto_id=proyecto_id))


@api_view(['POST'])
@authentication_classes([TokenAuthentication])
@permission_classes([IsAuthenticated])
def aprobar_cotizacion(request, pk):
    """POST /api/cotizaciones/{pk}/aprobar/

    Acepta `items` para editar cantidades y precios antes de aprobar —
    mismo contrato que el form web `cot_aprobar`:

      body:
        {
          "items": [
            {"id": <detalle_id>, "cantidad": "N", "precio_unitario": "M"},
            {"id": <detalle_id>, "eliminar": true},          // elimina el ítem
            ...
          ]
        }

    Si `items` no se envía, aprueba usando los valores actualmente persistidos
    (útil para apenas "tocar aprobar" cuando ya está todo cargado).

    Validaciones (idénticas a `apps.almacen.views.cot_aprobar`):
      - estado actual = PENDIENTE
      - al menos 1 ítem debe quedar (si se eliminarían todos → error)
      - cantidad > 0 y ≤ cantidad actualmente persistida (no se puede subir)
      - precio_unitario > 0 en los ítems que quedan
      - saldo cotizable por REQ no superado
    """
    from decimal import Decimal, InvalidOperation
    from django.db import transaction
    from apps.almacen.models import Cotizacion as CotModel

    cot = get_object_or_404(
        CotModel.objects.prefetch_related('detalles'), pk=pk,
    )
    if _proyecto_o_403(request.user, cot.proyecto_id) is None:
        return Response({'detail': 'Sin acceso a este proyecto.'}, status=403)
    if not _puede_gestionar_cotizaciones(request.user, cot.proyecto_id):
        return Response({'detail': 'Sin permiso para aprobar cotizaciones.'},
                        status=403)
    if cot.estado == 'APROBADA':
        return Response({'detail': f'COT{cot.numero} ya estaba aprobada.'},
                        status=400)
    if cot.estado == 'RECHAZADA':
        return Response({'detail': f'COT{cot.numero} está rechazada: no se puede aprobar.'},
                        status=400)

    detalles = list(cot.detalles.all())
    if not detalles:
        return Response({'detail': 'La cotización no tiene ítems.'}, status=400)

    # ── Parsear el body si viene con items editables ──
    por_id = {}
    for raw in (request.data.get('items') or []):
        try:
            did = int(raw.get('id'))
        except (TypeError, ValueError):
            continue
        por_id[did] = raw

    eliminados = []
    cambios = []   # (detalle, cantidad_nueva, precio_nuevo)
    errores = []
    for det in detalles:
        raw = por_id.get(det.pk)
        if raw and raw.get('eliminar') is True:
            eliminados.append(det)
            continue

        rotulo = det.descripcion or (det.insumo.descripcion if det.insumo_id else f'ítem #{det.pk}')

        # Default: valores actuales de la DB. Solo pisar si viene en body.
        try:
            cantidad = Decimal(str(raw.get('cantidad'))) if (raw and raw.get('cantidad') is not None) \
                       else (det.cantidad or Decimal('0'))
        except (InvalidOperation, TypeError):
            errores.append(f'"{rotulo}": cantidad inválida.')
            continue
        try:
            precio = Decimal(str(raw.get('precio_unitario'))) if (raw and raw.get('precio_unitario') is not None) \
                     else (det.precio_unitario or Decimal('0'))
        except (InvalidOperation, TypeError):
            errores.append(f'"{rotulo}": precio unitario inválido.')
            continue

        if cantidad <= 0:
            errores.append(f'"{rotulo}": cantidad debe ser mayor a 0.')
            continue
        # La web permite BAJAR cantidad pero no subirla (es la respuesta real del proveedor).
        if cantidad > (det.cantidad or Decimal('0')):
            errores.append(
                f'"{rotulo}": aprobada ({cantidad}) no puede superar la solicitada ({det.cantidad}).'
            )
            continue
        if precio <= 0:
            errores.append(f'"{rotulo}": el precio unitario es obligatorio.')
            continue

        cambios.append((det, cantidad, precio))

    if not cambios:
        return Response({'detail':
            'No queda ningún ítem para aprobar. Si el proveedor no atiende nada, '
            'usa Rechazar cotización.'}, status=400)
    if errores:
        return Response({'detail': errores[0], 'errores': errores}, status=400)

    # ── Validar saldo cotizable por REQ origen (con las nuevas cantidades) ──
    if cot.requerimiento_origen_id:
        from apps.almacen.views import _errores_contra_saldo
        items = [{
            'insumo_id':   d.insumo_id,
            'descripcion': d.descripcion,
            'cantidad':    cant,
        } for d, cant, _prec in cambios]
        errores_saldo = _errores_contra_saldo(
            cot.requerimiento_origen, items, excluir_cot_pk=cot.pk,
        )
        if errores_saldo:
            return Response({
                'detail': errores_saldo[0], 'errores': errores_saldo,
            }, status=400)

    # ── Persistir ──
    with transaction.atomic():
        for det in eliminados:
            det.delete()
        for det, cant, prec in cambios:
            fields = []
            if det.cantidad != cant:
                det.cantidad = cant
                fields.append('cantidad')
            if det.precio_unitario != prec:
                det.precio_unitario = prec
                fields.append('precio_unitario')
            if fields:
                det.save(update_fields=fields)
        cot.estado = 'APROBADA'
        cot.save(update_fields=['estado'])

    if cot.requerimiento_origen_id:
        from apps.logistica.views import _recalcular_estado_req
        _recalcular_estado_req(cot.requerimiento_origen)

    cot.refresh_from_db()
    return Response(CotizacionSerializer(cot).data)


# ── Guías de Remisión: Anular ─────────────────────────────────────────────

@api_view(['POST'])
@authentication_classes([TokenAuthentication])
@permission_classes([IsAuthenticated])
def anular_guia(request, pk):
    """POST /api/guias/{pk}/anular/

    body: { "justificacion": "texto opcional" }

    Pasa la guía a ANULADO. Si venía de EN_TRANSITO/ENTREGADO, devuelve el
    stock descontado (reusa `_revertir_descuento`) y recalcula el estado de
    los REQs origen. Una guía ANULADA no se puede reactivar — hay que
    generar una nueva (regla de dominio).
    """
    from django.db import transaction
    from apps.logistica.models import GuiaRemision as GR

    guia = get_object_or_404(GR, pk=pk)
    if _proyecto_o_403(request.user, guia.proyecto_id) is None:
        return Response({'detail': 'Sin acceso a este proyecto.'}, status=403)
    if not tiene(request.user, 'puede_gestionar_logistica',
                 proyecto_id=guia.proyecto_id):
        return Response({'detail': 'Sin permiso para anular guías.'},
                        status=403)
    if guia.estado == 'ANULADO':
        return Response({'detail': f'La guía {guia.numero} ya está anulada.'},
                        status=400)

    from apps.logistica.views import (
        ESTADOS_GUIA_DESPACHADA, _revertir_descuento, _reqs_de_guia,
    )
    anterior = guia.estado
    with transaction.atomic():
        guia.estado = 'ANULADO'
        guia.save(update_fields=['estado'])
        if anterior in ESTADOS_GUIA_DESPACHADA:
            _revertir_descuento(guia)
        for req in _reqs_de_guia(guia):
            from apps.logistica.views import _recalcular_estado_req
            _recalcular_estado_req(req)

    guia.refresh_from_db()
    return Response(GuiaRemisionSerializer(guia).data)


@api_view(['POST'])
@authentication_classes([TokenAuthentication])
@permission_classes([IsAuthenticated])
def rechazar_cotizacion(request, pk):
    """POST /api/cotizaciones/{pk}/rechazar/

    Pasa la cotización a RECHAZADA. El saldo entero vuelve al REQ para que
    puedan generarse otras cotizaciones. Replica `cot_rechazar` de la web.
    """
    from apps.almacen.models import Cotizacion as CotModel
    cot = get_object_or_404(CotModel, pk=pk)
    if _proyecto_o_403(request.user, cot.proyecto_id) is None:
        return Response({'detail': 'Sin acceso a este proyecto.'}, status=403)
    if not _puede_gestionar_cotizaciones(request.user, cot.proyecto_id):
        return Response({'detail': 'Sin permiso para rechazar cotizaciones.'},
                        status=403)
    if cot.estado == 'RECHAZADA':
        return Response({'detail': f'COT{cot.numero} ya estaba rechazada.'},
                        status=400)
    if cot.estado == 'APROBADA':
        return Response({'detail': f'COT{cot.numero} está aprobada: eliminala desde la web para deshacerla.'},
                        status=400)

    cot.estado = 'RECHAZADA'
    cot.save(update_fields=['estado'])

    if cot.requerimiento_origen_id:
        from apps.logistica.views import _recalcular_estado_req
        _recalcular_estado_req(cot.requerimiento_origen)

    cot.refresh_from_db()
    return Response(CotizacionSerializer(cot).data)


@api_view(['GET'])
@authentication_classes([TokenAuthentication])
@permission_classes([IsAuthenticated])
def listar_oc(request, proyecto_id):
    """GET /api/proyectos/{pid}/oc/?estado=ENVIADA"""
    if _proyecto_o_403(request.user, proyecto_id) is None:
        return Response({'detail': 'Sin acceso a este proyecto.'}, status=403)
    if not _puede_ver_oc(request.user, proyecto_id):
        return Response({'detail': 'Sin permiso.'}, status=403)
    qs = (OrdenCompra.objects.filter(proyecto_id=proyecto_id)
          .order_by('-fecha', '-id'))
    estado = request.GET.get('estado')
    if estado:
        qs = qs.filter(estado=estado)
    return Response(OrdenCompraSerializer(qs[:200], many=True).data)


@api_view(['GET'])
@authentication_classes([TokenAuthentication])
@permission_classes([IsAuthenticated])
def detalle_oc(request, pk):
    """GET /api/oc/{pk}/"""
    oc = get_object_or_404(
        OrdenCompra.objects.prefetch_related('detalles__insumo'), pk=pk,
    )
    if _proyecto_o_403(request.user, oc.proyecto_id) is None:
        return Response({'detail': 'Sin acceso a este proyecto.'}, status=403)
    if not _puede_ver_oc(request.user, oc.proyecto_id):
        return Response({'detail': 'Sin permiso.'}, status=403)
    return Response(OrdenCompraSerializer(oc).data)


# ── Resumen financiero del presupuesto ─────────────────────────────────────

@api_view(['GET'])
@authentication_classes([TokenAuthentication])
@permission_classes([IsAuthenticated])
def presupuesto_resumen(request, proyecto_id):
    """GET /api/proyectos/{pid}/presupuesto-resumen/

    Devuelve los totales financieros del presupuesto del proyecto activo:
    costo directo, GG, utilidad, subtotal, IGV, total de obra, supervisión
    y total general. Incluye también los porcentajes configurados y el
    avance de ejecución (lo mismo que el dashboard).
    """
    proyecto = _proyecto_o_403(request.user, proyecto_id)
    if proyecto is None:
        return Response({'detail': 'Sin acceso a este proyecto.'}, status=403)
    if not tiene(request.user, 'puede_ver_presupuesto', proyecto_id=proyecto_id):
        return Response({'detail': 'Sin permiso.'}, status=403)

    from decimal import Decimal
    from django.db.models import Sum, Q, Value, DecimalField as DFld
    from django.db.models.functions import Coalesce

    try:
        pres = proyecto.presupuesto
    except Exception:
        return Response({
            'tiene_presupuesto': False,
            'total_insumos':    0,
            'detail':           'El proyecto aún no tiene presupuesto cargado.',
        })

    def f(v):
        try: return float(v)
        except Exception: return 0.0

    # Totales del modelo (usa los helpers del Presupuesto).
    costo_directo   = pres.costo_directo()
    gg              = pres.gastos_generales()
    utilidad        = pres.utilidad()
    sub_total       = pres.sub_total()
    igv             = pres.igv()
    costo_obra      = pres.costo_total_obra()
    supervision     = pres.supervision()
    total_presup    = pres.total_presupuesto()

    # Ejecución por insumos (igual al dashboard).
    costo_presupuestado = Decimal('0')
    costo_ejecutado     = Decimal('0')
    qs_ins = pres.insumos.annotate(
        total_aprobado=Coalesce(
            Sum('detallerequerimiento__cantidad_requerida',
                filter=Q(detallerequerimiento__requerimiento__estado__in=[
                    'APROBADO','COTIZADO','ATENDIDO','PARCIAL'])),
            Value(0, output_field=DFld()),
        )
    )
    for ins in qs_ins:
        precio = ins.costo_unitario or Decimal('0')
        cupo   = ins.cantidad_total or ins.cantidad or Decimal('0')
        aprob  = Decimal(ins.total_aprobado or 0)
        costo_presupuestado += cupo * precio
        costo_ejecutado     += aprob * precio
    pct_avance = (
        round(float(costo_ejecutado * 100 / costo_presupuestado), 2)
        if costo_presupuestado > 0 else 0.0
    )

    return Response({
        'tiene_presupuesto': True,
        'nombre':            pres.nombre,
        'total_insumos':     pres.insumos.count(),
        'porcentajes': {
            'gastos_generales': f(pres.gastos_generales_pct),
            'utilidad':         f(pres.utilidad_pct),
            'igv':              f(pres.igv_pct),
            'supervision':      f(pres.supervision_pct),
        },
        'totales': {
            'costo_directo':   f(costo_directo),
            'gastos_generales': f(gg),
            'utilidad':        f(utilidad),
            'sub_total':       f(sub_total),
            'igv':             f(igv),
            'costo_obra':      f(costo_obra),
            'supervision':     f(supervision),
            'total':           f(total_presup),
        },
        'ejecucion': {
            'costo_presupuesto': f(costo_presupuestado),
            'costo_ejecutado':   f(costo_ejecutado),
            'pct_avance':        pct_avance,
        },
    })


# ── Requerimientos: Bandejas de Logística ─────────────────────────────────

# Estados "ya revisados" por Logística — espeja `apps/logistica/views.py`.
_ESTADOS_REV_LOG = ('APROBADO', 'COTIZADO', 'PARCIAL', 'ATENDIDO')


@api_view(['GET'])
@authentication_classes([TokenAuthentication])
@permission_classes([IsAuthenticated])
def req_bandeja_log(request, proyecto_id):
    """GET /api/proyectos/{pid}/req-bandeja/?bandeja=X

    Replica EXACTAMENTE los 5 filtros del sidebar de Logística en la web:
      - ingreso     → estado IN (ENVIADO, EN_REVISION). Por revisar.
      - aprobados   → ya revisados + tiene al menos 1 ítem con `cantidad_aprobada > 0`.
      - por_atender → ya revisados + tiene al menos 1 ítem con `cantidad_aprobada < cantidad_requerida`.
      - anulados    → estado = ANULADO.
      - historial   → estado IN (EN_REVISION, APROBADO, PARCIAL, ANULADO, COTIZADO, ATENDIDO).

    Devuelve la lista de REQs (con sus detalles) usando el mismo serializer
    que el resto de endpoints de requerimientos — así la UI reusa cards.
    """
    proyecto = _proyecto_o_403(request.user, proyecto_id)
    if proyecto is None:
        return Response({'detail': 'Sin acceso a este proyecto.'}, status=403)
    if not tiene(request.user, 'puede_revisar_reqs_log', proyecto_id=proyecto_id):
        return Response({'detail': 'Sin permiso.'}, status=403)

    bandeja = (request.GET.get('bandeja') or 'ingreso').strip().lower()
    base = (proyecto.requerimientos
            .filter(es_ajuste=False)
            .prefetch_related('detalles__insumo')
            .select_related('created_by'))

    if bandeja == 'ingreso':
        qs = base.filter(estado__in=('ENVIADO', 'EN_REVISION')) \
                 .order_by('-fecha', '-numero')

    elif bandeja == 'anulados':
        qs = base.filter(estado='ANULADO').order_by('-fecha', '-numero')

    elif bandeja == 'historial':
        qs = base.filter(estado__in=('EN_REVISION', 'APROBADO', 'PARCIAL',
                                     'ANULADO', 'COTIZADO', 'ATENDIDO')) \
                 .order_by('-fecha', '-numero')

    elif bandeja in ('aprobados', 'por_atender'):
        # Necesita iteración por ítem para incluir solo REQs con al menos
        # un ítem que cumple el criterio. Misma lógica que `_reqs_con_items`
        # de logistica/views.py.
        from decimal import Decimal
        qs_base = base.filter(estado__in=_ESTADOS_REV_LOG) \
                      .order_by('-fecha', '-numero')
        ids_ok = []
        for r in qs_base:
            incluir = False
            for d in r.detalles.all():
                req_cant  = d.cantidad_requerida or Decimal('0')
                apr_real  = d.cantidad_aprobada if d.cantidad_aprobada is not None \
                                                 else Decimal('0')
                if bandeja == 'aprobados' and apr_real > 0:
                    incluir = True; break
                if bandeja == 'por_atender' and apr_real < req_cant:
                    incluir = True; break
            if incluir:
                ids_ok.append(r.pk)
        qs = base.filter(pk__in=ids_ok).order_by('-fecha', '-numero')

    else:
        return Response({'detail': f'Bandeja inválida: {bandeja}'}, status=400)

    data = RequerimientoSerializer(qs[:200], many=True).data
    return Response({
        'bandeja': bandeja,
        'total':   len(data),
        'items':   data,
    })


# ── Requerimientos: Req vs Atenciones ──────────────────────────────────────

@api_view(['GET'])
@authentication_classes([TokenAuthentication])
@permission_classes([IsAuthenticated])
def req_vs_atenciones(request, proyecto_id):
    """GET /api/proyectos/{pid}/req-vs-atenciones/

    Consolidado por insumo: presupuestado, solicitado, atendido y saldo.
    Reusa `consolidar_vs_atenciones` del app requerimientos (misma regla
    de dominio que la web).
    """
    proyecto = _proyecto_o_403(request.user, proyecto_id)
    if proyecto is None:
        return Response({'detail': 'Sin acceso a este proyecto.'}, status=403)
    if not (tiene(request.user, 'puede_crear_requerimientos',   proyecto_id=proyecto_id) or
            tiene(request.user, 'puede_aprobar_requerimientos', proyecto_id=proyecto_id)):
        return Response({'detail': 'Sin permiso.'}, status=403)

    from apps.requerimientos.views import consolidar_vs_atenciones

    def f(v):
        try: return float(v)
        except Exception: return 0.0

    filas = []
    for item in consolidar_vs_atenciones(proyecto):
        filas.append({
            'insumo_id':    item.get('insumo_id'),
            'codigo':       item.get('codigo', '—'),
            'descripcion':  item.get('descripcion', ''),
            'unidad':       item.get('unidad', ''),
            'tipo':         item.get('tipo', ''),
            'presupuestado': f(item.get('presupuestado', 0)),
            'solicitado':   f(item.get('solicitado', 0)),
            'atendido':     f(item.get('atendido', 0)),
            'saldo':        f(item.get('saldo', 0)),
            'observaciones': item.get('observaciones', ''),
        })
    return Response({
        'proyecto': {'id': proyecto.pk, 'codigo': proyecto.codigo,
                     'nombre': proyecto.nombre},
        'filas': filas,
    })


# ── Presupuesto: Actividad (modificaciones + totales vigentes) ─────────────

@api_view(['GET'])
@authentication_classes([TokenAuthentication])
@permission_classes([IsAuthenticated])
def presupuesto_actividad(request, proyecto_id):
    """GET /api/proyectos/{pid}/presupuesto-actividad/

    Totales contractual vs vigente, modificaciones (adicionales / deductivos
    / vinculantes) del proyecto. Reemplaza en mobile la vista web `lista.html`.
    """
    proyecto = _proyecto_o_403(request.user, proyecto_id)
    if proyecto is None:
        return Response({'detail': 'Sin acceso a este proyecto.'}, status=403)
    if not tiene(request.user, 'puede_ver_presupuesto', proyecto_id=proyecto_id):
        return Response({'detail': 'Sin permiso.'}, status=403)

    from decimal import Decimal
    from django.db.models import Count

    def f(v):
        try: return float(v)
        except Exception: return 0.0

    try:
        pres = proyecto.presupuesto
    except Exception:
        return Response({
            'tiene_presupuesto': False,
            'detail': 'El proyecto aún no tiene presupuesto.',
        })

    mods_qs = (proyecto.modificaciones
               .prefetch_related('partidas')
               .order_by('tipo', 'numero'))
    mods_aprobadas = [m for m in mods_qs if m.estado == 'APROBADO']
    total_contractual = pres.total_presupuesto() or Decimal('0')
    total_adicional   = sum((m.total_adicional() for m in mods_aprobadas),
                            Decimal('0'))
    total_deductivo   = sum((m.total_deductivo() for m in mods_aprobadas),
                            Decimal('0'))
    total_vigente     = total_contractual + total_adicional - total_deductivo

    insumos_qs = pres.insumos.values('tipo').annotate(cnt=Count('pk'))
    insumos_por_tipo = {row['tipo'] or 'OTRO': row['cnt'] for row in insumos_qs}
    insumos_total    = sum(insumos_por_tipo.values())

    mods = [{
        'id':         m.pk,
        'tipo':       m.tipo,
        'numero':     m.numero,
        'nombre':     m.nombre,
        'estado':     m.estado,
        'fecha':      m.created_at.date().isoformat(),
        'adicional':  f(m.total_adicional()),
        'deductivo':  f(m.total_deductivo()),
        'neto':       f(m.total_neto()),
    } for m in mods_qs]

    return Response({
        'tiene_presupuesto':  True,
        'totales': {
            'costo_directo':     f(pres.costo_directo()),
            'total_contractual': f(total_contractual),
            'total_adicional':   f(total_adicional),
            'total_deductivo':   f(total_deductivo),
            'total_vigente':     f(total_vigente),
        },
        'insumos': {
            'total':    insumos_total,
            'por_tipo': insumos_por_tipo,
        },
        'modificaciones': mods,
    })


# ── Presupuesto: Avance Físico (lectura + alta) ────────────────────────────

@api_view(['GET'])
@authentication_classes([TokenAuthentication])
@permission_classes([IsAuthenticated])
def avance_fisico(request, proyecto_id):
    """GET /api/proyectos/{pid}/avance-fisico/

    KPIs del último mes registrado + histórico de AvanceMensual (datos para
    curva S) + incidencias/eventos de obra.
    """
    proyecto = _proyecto_o_403(request.user, proyecto_id)
    if proyecto is None:
        return Response({'detail': 'Sin acceso a este proyecto.'}, status=403)
    if not tiene(request.user, 'puede_ver_presupuesto', proyecto_id=proyecto_id):
        return Response({'detail': 'Sin permiso.'}, status=403)

    from decimal import Decimal
    from apps.presupuesto.models import AvanceMensual, IncidenciaObra

    try:
        pres = proyecto.presupuesto
        total_presup = pres.total_presupuesto() or Decimal('0')
        total_partidas = pres.partidas.count()
    except Exception:
        total_presup   = Decimal('0')
        total_partidas = 0

    avances_qs = list(AvanceMensual.objects
                      .filter(proyecto=proyecto)
                      .order_by('anio', 'mes'))
    ultimo = avances_qs[-1] if avances_qs else None
    monto_acum = sum((a.monto_ejecutado for a in avances_qs), Decimal('0'))

    if ultimo:
        kpis = {
            'avance_fisico':     float(ultimo.ejecutado_pct),
            'avance_financiero': float((monto_acum / total_presup * 100)
                                       if total_presup else 0),
            'desviacion':        float(ultimo.ejecutado_pct - ultimo.programado_pct),
            'partidas_total':    total_partidas,
            'valorizacion_mes':  float(ultimo.monto_ejecutado),
            'monto_acumulado':   float(monto_acum),
        }
    else:
        kpis = {
            'avance_fisico': 0, 'avance_financiero': 0, 'desviacion': 0,
            'partidas_total': total_partidas,
            'valorizacion_mes': 0, 'monto_acumulado': 0,
        }

    avances = [{
        'id':               a.pk,
        'anio':             a.anio,
        'mes':              a.mes,
        'mes_label':        a.get_mes_display(),
        'programado_pct':   float(a.programado_pct),
        'ejecutado_pct':    float(a.ejecutado_pct),
        'monto_programado': float(a.monto_programado),
        'monto_ejecutado':  float(a.monto_ejecutado),
        'observaciones':    a.observaciones,
    } for a in avances_qs]

    inc_qs = (IncidenciaObra.objects
              .filter(proyecto=proyecto)
              .order_by('-fecha', '-id')[:30])
    incidencias = [{
        'id':          i.pk,
        'fecha':       i.fecha.isoformat(),
        'tipo':        i.tipo,
        'severidad':   i.severidad,
        'estado':      i.estado,
        'descripcion': i.descripcion,
        'responsable': i.responsable,
    } for i in inc_qs]

    inc_kpis = {
        'abiertas': sum(1 for i in inc_qs if i.estado == 'ABIERTA'),
        'cerradas': sum(1 for i in inc_qs if i.estado == 'CERRADA'),
        'eventos':  sum(1 for i in inc_qs if i.tipo == 'EVENTO'),
        'altas':    sum(1 for i in inc_qs if i.severidad == 'ALTA'),
    }

    return Response({
        'proyecto': {
            'id':     proyecto.pk,
            'codigo': proyecto.codigo,
            'nombre': proyecto.nombre,
        },
        'kpis':             kpis,
        'avances':          avances,
        'incidencias':      incidencias,
        'incidencias_kpis': inc_kpis,
        'total_presupuesto': float(total_presup),
    })


@api_view(['POST'])
@authentication_classes([TokenAuthentication])
@permission_classes([IsAuthenticated])
def avance_fisico_guardar(request, proyecto_id):
    """POST /api/proyectos/{pid}/avance-fisico/crear/

    body: { anio, mes, programado_pct, ejecutado_pct,
            monto_programado, monto_ejecutado, observaciones }

    Upsert por (proyecto, anio, mes). Requiere `puede_editar_presupuesto`.
    """
    proyecto = _proyecto_o_403(request.user, proyecto_id)
    if proyecto is None:
        return Response({'detail': 'Sin acceso a este proyecto.'}, status=403)
    if not tiene(request.user, 'puede_editar_presupuesto',
                 proyecto_id=proyecto_id):
        return Response({'detail': 'Sin permiso para editar el presupuesto.'},
                        status=403)

    from decimal import Decimal, InvalidOperation
    from apps.presupuesto.models import AvanceMensual

    data = request.data
    try:
        anio = int(data.get('anio') or 0)
        mes  = int(data.get('mes') or 0)
        if not (2000 < anio < 2100 and 1 <= mes <= 12):
            raise ValueError
        prog  = Decimal(str(data.get('programado_pct') or '0'))
        ejec  = Decimal(str(data.get('ejecutado_pct') or '0'))
        mprog = Decimal(str(data.get('monto_programado') or '0'))
        mejec = Decimal(str(data.get('monto_ejecutado') or '0'))
    except (ValueError, InvalidOperation, TypeError):
        return Response({'detail': 'Datos inválidos.'}, status=400)
    if not (0 <= prog <= 100) or not (0 <= ejec <= 100):
        return Response({'detail': 'Los % deben estar entre 0 y 100.'},
                        status=400)

    obj, creado = AvanceMensual.objects.update_or_create(
        proyecto=proyecto, anio=anio, mes=mes,
        defaults={
            'programado_pct':   prog,
            'ejecutado_pct':    ejec,
            'monto_programado': mprog,
            'monto_ejecutado':  mejec,
            'observaciones':    (data.get('observaciones') or '').strip(),
            'created_by':       request.user,
        },
    )
    return Response({
        'id':             obj.pk,
        'anio':           obj.anio,
        'mes':            obj.mes,
        'mes_label':      obj.get_mes_display(),
        'programado_pct': float(obj.programado_pct),
        'ejecutado_pct':  float(obj.ejecutado_pct),
        'creado':         creado,
    }, status=201 if creado else 200)


# ── Perfil del usuario autenticado ─────────────────────────────────────────

@api_view(['GET', 'PATCH'])
@authentication_classes([TokenAuthentication])
@permission_classes([IsAuthenticated])
def mi_perfil(request):
    """GET/PATCH /api/perfil/

    GET devuelve los datos del usuario autenticado + su PerfilUsuario.
    PATCH acepta first_name, last_name, email, cargo, telefono. No se puede
    editar username ni rol desde la app.
    """
    user = request.user
    try:
        perfil = user.perfil
    except Exception:
        from apps.configuracion.models import PerfilUsuario
        perfil, _ = PerfilUsuario.objects.get_or_create(usuario=user)

    if request.method == 'PATCH':
        data = request.data
        # User fields
        for campo in ('first_name', 'last_name', 'email'):
            if campo in data:
                setattr(user, campo, data.get(campo) or '')
        user.save(update_fields=['first_name', 'last_name', 'email'])
        # Perfil fields
        for campo in ('cargo', 'telefono', 'cliente', 'ubicacion', 'descripcion'):
            if campo in data:
                setattr(perfil, campo, data.get(campo) or '')
        perfil.save()

    return Response({
        'username':    user.username,
        'first_name':  user.first_name,
        'last_name':   user.last_name,
        'full_name':   user.get_full_name() or user.username,
        'email':       user.email,
        'is_superuser': user.is_superuser,
        'rol':         perfil.rol.nombre if perfil.rol else '',
        'cargo':       perfil.cargo,
        'telefono':    perfil.telefono,
        'cliente':     perfil.cliente,
        'ubicacion':   perfil.ubicacion,
        'descripcion': perfil.descripcion,
    })


# ── Dashboards por rol ─────────────────────────────────────────────────────
#
# El dashboard del Jefe de Obra ya existe en `dashboard_proyecto`. Aquí
# agregamos los dos faltantes para que cada rol operativo tenga su landing
# propia en mobile (ver REGLAS_NEGOCIO.md §6: 3 roles operativos).

@api_view(['GET'])
@authentication_classes([TokenAuthentication])
@permission_classes([IsAuthenticated])
def dashboard_logistica(request, proyecto_id):
    """GET /api/proyectos/{pid}/dashboard-logistica/

    KPIs para el rol Logística:
      - Requerimientos enviados por revisar (ENVIADO / EN_REVISION)
      - Requerimientos aprobados sin cotización completa
      - Cotizaciones pendientes del proyecto
      - Guías en tránsito
    """
    proyecto = _proyecto_o_403(request.user, proyecto_id)
    if proyecto is None:
        return Response({'detail': 'Sin acceso a este proyecto.'}, status=403)
    if not tiene(request.user, 'puede_ver_logistica', proyecto_id=proyecto_id):
        return Response({'detail': 'Sin permiso para ver Logística.'}, status=403)

    from django.db.models import Count

    reqs = proyecto.requerimientos.filter(es_ajuste=False)
    reqs_por_revisar = reqs.filter(estado__in=['ENVIADO', 'EN_REVISION']).count()
    reqs_aprobados   = reqs.filter(estado='APROBADO').count()
    reqs_cotizados   = reqs.filter(estado='COTIZADO').count()
    reqs_atendidos   = reqs.filter(estado__in=['ATENDIDO', 'PARCIAL']).count()

    cot_pendientes = Cotizacion.objects.filter(
        proyecto=proyecto, estado='PENDIENTE',
    ).count()
    cot_aprobadas = Cotizacion.objects.filter(
        proyecto=proyecto, estado='APROBADA',
    ).count()

    # Guías en tránsito (no todas las apps tienen el modelo importado aquí;
    # se usa raw import para no romper si el modelo no existe).
    try:
        from apps.logistica.models import GuiaRemision
        guias_transito = GuiaRemision.objects.filter(
            proyecto=proyecto, estado='EN_TRANSITO',
        ).count()
        guias_entregadas = GuiaRemision.objects.filter(
            proyecto=proyecto, estado='ENTREGADO',
        ).count()
    except Exception:
        guias_transito = 0
        guias_entregadas = 0

    return Response({
        'proyecto': {
            'id': proyecto.pk, 'codigo': proyecto.codigo, 'nombre': proyecto.nombre,
        },
        'reqs': {
            'por_revisar': reqs_por_revisar,
            'aprobados':   reqs_aprobados,
            'cotizados':   reqs_cotizados,
            'atendidos':   reqs_atendidos,
        },
        'cotizaciones': {
            'pendientes': cot_pendientes,
            'aprobadas':  cot_aprobadas,
        },
        'guias': {
            'en_transito': guias_transito,
            'entregadas':  guias_entregadas,
        },
    })


@api_view(['GET'])
@authentication_classes([TokenAuthentication])
@permission_classes([IsAuthenticated])
def dashboard_almacenero(request, proyecto_id):
    """GET /api/proyectos/{pid}/dashboard-almacenero/

    KPIs para el rol Almacenero:
      - Guías en tránsito esperando recepción
      - Entradas registradas recientes del mes
      - Salidas registradas del mes
      - Mis requerimientos en vuelo
    """
    proyecto = _proyecto_o_403(request.user, proyecto_id)
    if proyecto is None:
        return Response({'detail': 'Sin acceso a este proyecto.'}, status=403)
    if not tiene(request.user, 'puede_ver_almacen', proyecto_id=proyecto_id):
        return Response({'detail': 'Sin permiso para ver Almacén.'}, status=403)

    from datetime import date
    hoy = date.today()

    try:
        from apps.logistica.models import GuiaRemision
        guias_por_recibir = GuiaRemision.objects.filter(
            proyecto=proyecto, estado='EN_TRANSITO',
        ).count()
    except Exception:
        guias_por_recibir = 0

    entradas_mes = Entrada.objects.filter(
        proyecto=proyecto, fecha__year=hoy.year, fecha__month=hoy.month,
    ).count()
    salidas_mes = Salida.objects.filter(
        proyecto=proyecto, fecha__year=hoy.year, fecha__month=hoy.month,
    ).count()

    mios_qs = proyecto.requerimientos.filter(
        es_ajuste=False, created_by=request.user,
    )
    mios_en_vuelo = mios_qs.filter(
        estado__in=['SOLICITADO', 'ENVIADO', 'EN_REVISION', 'APROBADO', 'COTIZADO'],
    ).count()
    mios_atendidos = mios_qs.filter(estado__in=['ATENDIDO', 'PARCIAL']).count()

    return Response({
        'proyecto': {
            'id': proyecto.pk, 'codigo': proyecto.codigo, 'nombre': proyecto.nombre,
        },
        'guias': {
            'por_recibir': guias_por_recibir,
        },
        'almacen_mes': {
            'entradas': entradas_mes,
            'salidas':  salidas_mes,
        },
        'mios': {
            'en_vuelo':  mios_en_vuelo,
            'atendidos': mios_atendidos,
        },
    })


# ── Logística: Guías de Remisión ─────────────────────────────────────────

def _puede_ver_guias(user, proyecto_id):
    """Las guías las emite Logística y las recibe el Almacén. Aceptamos
    ambos permisos para que Almacenero y Logística puedan listarlas."""
    return (tiene(user, 'puede_gestionar_logistica', proyecto_id=proyecto_id) or
            tiene(user, 'puede_gestionar_entradas',  proyecto_id=proyecto_id) or
            tiene(user, 'puede_gestionar_almacen_log', proyecto_id=proyecto_id))


@api_view(['GET'])
@authentication_classes([TokenAuthentication])
@permission_classes([IsAuthenticated])
def listar_guias(request, proyecto_id):
    """GET /api/proyectos/{pid}/guias/?estado=EN_TRANSITO"""
    if _proyecto_o_403(request.user, proyecto_id) is None:
        return Response({'detail': 'Sin acceso a este proyecto.'}, status=403)
    if not _puede_ver_guias(request.user, proyecto_id):
        return Response({'detail': 'Sin permiso.'}, status=403)
    qs = (GuiaRemision.objects.filter(proyecto_id=proyecto_id)
          .select_related('transportista', 'requerimiento')
          .order_by('-fecha_emision', '-id'))
    estado = request.GET.get('estado')
    if estado:
        qs = qs.filter(estado=estado)
    return Response(GuiaRemisionSerializer(qs[:200], many=True).data)


@api_view(['GET'])
@authentication_classes([TokenAuthentication])
@permission_classes([IsAuthenticated])
def detalle_guia(request, pk):
    """GET /api/guias/{pk}/"""
    guia = get_object_or_404(
        GuiaRemision.objects
            .select_related('transportista', 'requerimiento')
            .prefetch_related('detalles'),
        pk=pk,
    )
    if _proyecto_o_403(request.user, guia.proyecto_id) is None:
        return Response({'detail': 'Sin acceso a este proyecto.'}, status=403)
    if not _puede_ver_guias(request.user, guia.proyecto_id):
        return Response({'detail': 'Sin permiso.'}, status=403)
    return Response(GuiaRemisionSerializer(guia).data)


# ── Logística: Compras (OrdenCompraLog) ──────────────────────────────────

@api_view(['GET'])
@authentication_classes([TokenAuthentication])
@permission_classes([IsAuthenticated])
def listar_compras_log(request, proyecto_id):
    """GET /api/proyectos/{pid}/compras/?q=<texto>

    Lista las Órdenes de Compra del módulo Compras de Logística (modelo
    OrdenCompraLog, distinto del legacy almacen.OrdenCompra). Excluye las
    eliminadas (soft delete).
    """
    if _proyecto_o_403(request.user, proyecto_id) is None:
        return Response({'detail': 'Sin acceso a este proyecto.'}, status=403)
    if not tiene(request.user, 'puede_ver_logistica', proyecto_id=proyecto_id):
        return Response({'detail': 'Sin permiso para ver Logística.'}, status=403)

    from django.db.models import Q
    qs = (OrdenCompraLog.objects
          .filter(proyecto_id=proyecto_id, deleted_at__isnull=True)
          .select_related('proveedor')
          .prefetch_related('detalles')
          .order_by('-created_at'))
    q = (request.GET.get('q') or '').strip()
    if q:
        qs = qs.filter(Q(numero__icontains=q) |
                       Q(proveedor__razon_social__icontains=q) |
                       Q(proveedor__ruc__icontains=q) |
                       Q(numero_factura__icontains=q))
    return Response(OrdenCompraLogSerializer(qs[:200], many=True).data)


@api_view(['GET'])
@authentication_classes([TokenAuthentication])
@permission_classes([IsAuthenticated])
def detalle_compra_log(request, pk):
    """GET /api/compras/{pk}/"""
    oc = get_object_or_404(
        OrdenCompraLog.objects
            .select_related('proveedor')
            .prefetch_related('detalles__insumo'),
        pk=pk, deleted_at__isnull=True,
    )
    if _proyecto_o_403(request.user, oc.proyecto_id) is None:
        return Response({'detail': 'Sin acceso a este proyecto.'}, status=403)
    if not tiene(request.user, 'puede_ver_logistica', proyecto_id=oc.proyecto_id):
        return Response({'detail': 'Sin permiso.'}, status=403)
    return Response(OrdenCompraLogSerializer(oc).data)


# ── Logística: Proveedores (catálogo global) ──────────────────────────────

@api_view(['GET'])
@authentication_classes([TokenAuthentication])
@permission_classes([IsAuthenticated])
def listar_proveedores(request):
    """GET /api/proveedores/?q=&estado=activos|inactivos

    Catálogo global de proveedores — no está scopado por proyecto.
    Gated por `puede_ver_logistica` global (si lo tiene en algún proyecto).
    """
    if not tiene(request.user, 'puede_ver_logistica'):
        # Si no lo tiene a nivel global, permitir si al menos un proyecto se lo da.
        from apps.proyectos.models import Proyecto
        tiene_en_alguno = any(
            tiene(request.user, 'puede_ver_logistica', proyecto_id=p.pk)
            for p in proyectos_visibles(request.user)
        )
        if not tiene_en_alguno:
            return Response({'detail': 'Sin permiso.'}, status=403)

    from django.db.models import Q
    qs = Proveedor.objects.all()
    q = (request.GET.get('q') or '').strip()
    if q:
        qs = qs.filter(Q(razon_social__icontains=q) | Q(ruc__icontains=q) |
                       Q(nombre_comercial__icontains=q))
    estado = (request.GET.get('estado') or '').strip()
    if estado == 'activos':
        qs = qs.filter(activo=True)
    elif estado == 'inactivos':
        qs = qs.filter(activo=False)
    return Response(ProveedorSerializer(qs[:300], many=True).data)


@api_view(['GET'])
@authentication_classes([TokenAuthentication])
@permission_classes([IsAuthenticated])
def detalle_proveedor(request, pk):
    """GET /api/proveedores/{pk}/"""
    prov = get_object_or_404(Proveedor, pk=pk)
    return Response(ProveedorSerializer(prov).data)


# ── Logística: Compras (OC — CRUD) ────────────────────────────────────────

@api_view(['GET'])
@authentication_classes([TokenAuthentication])
@permission_classes([IsAuthenticated])
def oc_insumos_comprables(request, proyecto_id):
    """GET /api/proyectos/{pid}/compras/insumos-comprables/?q=

    Devuelve insumos del proyecto con saldo_comprable > 0. Replica la lógica
    del helper `_saldos_comprables` de apps/logistica/views.py.
    """
    if _proyecto_o_403(request.user, proyecto_id) is None:
        return Response({'detail': 'Sin acceso a este proyecto.'}, status=403)
    if not tiene(request.user, 'puede_gestionar_logistica', proyecto_id=proyecto_id):
        return Response({'detail': 'Sin permiso.'}, status=403)

    from apps.logistica.views import _saldos_comprables
    from django.db.models import Q
    proyecto = get_object_or_404(Proyecto, pk=proyecto_id)
    saldos = _saldos_comprables(proyecto)
    if not saldos:
        return Response({'items': []})

    q = (request.GET.get('q') or '').strip()
    qs = InsumoPresupuesto.objects.filter(
        proyecto_id=proyecto_id, pk__in=list(saldos.keys()),
    )
    if q:
        qs = qs.filter(Q(descripcion__icontains=q) | Q(codigo__icontains=q))
    qs = qs.order_by('descripcion')[:100]
    items = [{
        'id':                str(i.pk),
        'codigo':            i.codigo,
        'descripcion':       i.descripcion,
        'unidad':            i.unidad,
        'saldo_comprable':   str(saldos.get(i.pk, Decimal('0'))),
    } for i in qs]
    return Response({'items': items})


@api_view(['POST'])
@authentication_classes([TokenAuthentication])
@permission_classes([IsAuthenticated])
def crear_oc(request, proyecto_id):
    """POST /api/proyectos/{pid}/compras/crear/

    Replica `oc_crear_ajax` de la web: valida saldo comprable por insumo,
    no permite el mismo insumo repetido, autogenera número OC{nnnnn}-{YYYY}.

    body: {
      proveedor_id: int,
      fecha_entrega: 'YYYY-MM-DD',
      tipo_pago: 'EFECTIVO'|...,
      numero_factura: '',
      costo_envio: '0',
      observaciones: '',
      items: [{insumo_id?, descripcion, unidad, cantidad, precio_unitario}],
    }
    """
    if _proyecto_o_403(request.user, proyecto_id) is None:
        return Response({'detail': 'Sin acceso a este proyecto.'}, status=403)
    if not tiene(request.user, 'puede_gestionar_logistica', proyecto_id=proyecto_id):
        return Response({'detail': 'Sin permiso.'}, status=403)

    from apps.logistica.views import _siguiente_numero_oc, _saldos_comprables
    from apps.logistica.models import TIPOS_PAGO_OC
    import datetime

    proyecto = get_object_or_404(Proyecto, pk=proyecto_id)
    data = request.data

    prov_id = data.get('proveedor_id') or None
    proveedor = Proveedor.objects.filter(pk=prov_id).first() if prov_id else None
    if not proveedor:
        return Response({'detail': 'Elige un proveedor.'}, status=400)

    try:
        fecha = datetime.date.fromisoformat((data.get('fecha_entrega') or '').strip())
    except (ValueError, TypeError):
        return Response({'detail': 'Fecha de entrega inválida (YYYY-MM-DD).'}, status=400)

    tipo_pago = (data.get('tipo_pago') or 'EFECTIVO').upper()
    if tipo_pago not in dict(TIPOS_PAGO_OC):
        tipo_pago = 'EFECTIVO'

    try:
        costo_envio = Decimal(str(data.get('costo_envio') or '0'))
    except InvalidOperation:
        costo_envio = Decimal('0')
    if costo_envio < 0:
        costo_envio = Decimal('0')

    items_raw = data.get('items') or []
    if not items_raw:
        return Response({'detail': 'Agrega al menos un ítem.'}, status=400)

    items = []
    for it in items_raw:
        try:
            cant = Decimal(str(it.get('cantidad') or '0'))
            pu   = Decimal(str(it.get('precio_unitario') or '0'))
        except InvalidOperation:
            continue
        desc = (it.get('descripcion') or '').strip()
        if cant <= 0 or not desc:
            continue
        ins_id = it.get('insumo_id') or None
        insumo = InsumoPresupuesto.objects.filter(pk=ins_id).first() if ins_id else None
        items.append({
            'insumo':          insumo,
            'descripcion':     desc[:400],
            'unidad':          (it.get('unidad') or '').strip()[:20],
            'cantidad':        cant,
            'precio_unitario': pu,
        })
    if not items:
        return Response({'detail': 'Los ítems enviados no son válidos.'}, status=400)

    # No repetir insumo en la misma OC
    vistos = set()
    for it in items:
        if it['insumo']:
            if it['insumo'].pk in vistos:
                return Response(
                    {'detail': f'El insumo "{it["insumo"].descripcion}" aparece más de una vez.'},
                    status=400,
                )
            vistos.add(it['insumo'].pk)

    # Saldo comprable
    saldos = _saldos_comprables(proyecto)
    errores = []
    for it in items:
        if not it['insumo']:
            continue
        disponible = saldos.get(it['insumo'].pk, Decimal('0'))
        if it['cantidad'] > disponible:
            errores.append(
                f'"{it["insumo"].descripcion}": {it["cantidad"]} > saldo {disponible}.'
            )
    if errores:
        return Response({'detail': ' '.join(errores)}, status=400)

    with transaction.atomic():
        numero = _siguiente_numero_oc(proyecto)
        oc = OrdenCompraLog.objects.create(
            proyecto        = proyecto,
            numero          = numero,
            proveedor       = proveedor,
            fecha_entrega   = fecha,
            tipo_pago       = tipo_pago,
            numero_factura  = (data.get('numero_factura') or '').strip()[:50],
            costo_envio     = costo_envio,
            observaciones   = (data.get('observaciones') or '').strip(),
            created_by      = request.user,
        )
        for it in items:
            DetalleOrdenCompraLog.objects.create(
                orden           = oc,
                insumo          = it['insumo'],
                descripcion     = it['descripcion'],
                unidad          = it['unidad'],
                cantidad        = it['cantidad'],
                precio_unitario = it['precio_unitario'],
            )
    return Response(OrdenCompraLogSerializer(oc).data, status=201)


@api_view(['POST'])
@authentication_classes([TokenAuthentication])
@permission_classes([IsAuthenticated])
def eliminar_oc(request, pk):
    """POST /api/compras/{pk}/eliminar/ — soft delete."""
    import datetime
    oc = get_object_or_404(OrdenCompraLog, pk=pk, deleted_at__isnull=True)
    if _proyecto_o_403(request.user, oc.proyecto_id) is None:
        return Response({'detail': 'Sin acceso.'}, status=403)
    if not tiene(request.user, 'puede_gestionar_logistica', proyecto_id=oc.proyecto_id):
        return Response({'detail': 'Sin permiso.'}, status=403)
    if oc.guias_remision.exclude(estado='ANULADO').exists():
        return Response(
            {'detail': 'No se puede eliminar: la OC está en una guía activa.'},
            status=400,
        )
    oc.deleted_at = datetime.datetime.now()
    oc.deleted_by = request.user
    oc.save(update_fields=['deleted_at', 'deleted_by'])
    return Response({'ok': True, 'numero': oc.numero})


@api_view(['POST'])
@authentication_classes([TokenAuthentication])
@permission_classes([IsAuthenticated])
def restaurar_oc(request, pk):
    """POST /api/compras/{pk}/restaurar/"""
    oc = get_object_or_404(OrdenCompraLog, pk=pk, deleted_at__isnull=False)
    if _proyecto_o_403(request.user, oc.proyecto_id) is None:
        return Response({'detail': 'Sin acceso.'}, status=403)
    if not tiene(request.user, 'puede_gestionar_logistica', proyecto_id=oc.proyecto_id):
        return Response({'detail': 'Sin permiso.'}, status=403)
    oc.deleted_at = None
    oc.deleted_by = None
    oc.save(update_fields=['deleted_at', 'deleted_by'])
    return Response({'ok': True, 'numero': oc.numero})


@api_view(['GET'])
@authentication_classes([TokenAuthentication])
@permission_classes([IsAuthenticated])
def listar_oc_eliminadas(request, proyecto_id):
    """GET /api/proyectos/{pid}/compras/eliminadas/?q="""
    if _proyecto_o_403(request.user, proyecto_id) is None:
        return Response({'detail': 'Sin acceso a este proyecto.'}, status=403)
    if not tiene(request.user, 'puede_ver_logistica', proyecto_id=proyecto_id):
        return Response({'detail': 'Sin permiso.'}, status=403)

    from django.db.models import Q
    qs = (OrdenCompraLog.objects
          .filter(proyecto_id=proyecto_id, deleted_at__isnull=False)
          .select_related('proveedor')
          .prefetch_related('detalles')
          .order_by('-deleted_at'))
    q = (request.GET.get('q') or '').strip()
    if q:
        qs = qs.filter(Q(numero__icontains=q) |
                       Q(proveedor__razon_social__icontains=q) |
                       Q(proveedor__ruc__icontains=q) |
                       Q(numero_factura__icontains=q))
    return Response(OrdenCompraLogSerializer(qs[:200], many=True).data)


# ── Logística: Proveedores (CRUD + toggle + eliminar) ─────────────────────

def _puede_logistica_global(user):
    if tiene(user, 'puede_gestionar_logistica'):
        return True
    return any(
        tiene(user, 'puede_gestionar_logistica', proyecto_id=p.pk)
        for p in proyectos_visibles(user)
    )


@api_view(['GET'])
@authentication_classes([TokenAuthentication])
@permission_classes([IsAuthenticated])
def buscar_proveedores_activos(request):
    """GET /api/proveedores/buscar/?q=  — autocomplete, solo activos, top 20."""
    from django.db.models import Q
    q = (request.GET.get('q') or '').strip()
    qs = Proveedor.objects.filter(activo=True)
    if q:
        qs = qs.filter(Q(razon_social__icontains=q) | Q(ruc__icontains=q))
    qs = qs.order_by('razon_social')[:20]
    return Response(ProveedorSerializer(qs, many=True).data)


@api_view(['POST'])
@authentication_classes([TokenAuthentication])
@permission_classes([IsAuthenticated])
def crear_proveedor(request):
    """POST /api/proveedores/crear/ — crea proveedor nuevo."""
    if not _puede_logistica_global(request.user):
        return Response({'detail': 'Sin permiso.'}, status=403)
    return _guardar_proveedor(request, pk=None)


@api_view(['PATCH'])
@authentication_classes([TokenAuthentication])
@permission_classes([IsAuthenticated])
def editar_proveedor(request, pk):
    """PATCH /api/proveedores/{pk}/editar/"""
    if not _puede_logistica_global(request.user):
        return Response({'detail': 'Sin permiso.'}, status=403)
    return _guardar_proveedor(request, pk=pk)


def _guardar_proveedor(request, pk):
    data = request.data
    ruc              = (data.get('ruc') or '').strip()
    razon_social     = (data.get('razon_social') or '').strip()
    if not razon_social:
        return Response({'detail': 'La razón social es obligatoria.'}, status=400)
    if ruc and not (len(ruc) in (8, 11) and ruc.isdigit()):
        return Response({'detail': 'RUC = 11 dígitos, DNI = 8.'}, status=400)
    if pk:
        prov = get_object_or_404(Proveedor, pk=pk)
    else:
        prov = Proveedor()
    for campo in [
        'ruc', 'razon_social', 'nombre_comercial', 'telefono', 'email',
        'persona_contacto', 'direccion', 'referencia',
        'estado_sunat', 'condicion_sunat', 'tipo_contribuyente',
        'fecha_inicio_actividades',
    ]:
        if campo in data:
            setattr(prov, campo, (data.get(campo) or '').strip())
    prov.save()
    return Response(ProveedorSerializer(prov).data,
                    status=200 if pk else 201)


@api_view(['POST'])
@authentication_classes([TokenAuthentication])
@permission_classes([IsAuthenticated])
def toggle_proveedor(request, pk):
    """POST /api/proveedores/{pk}/toggle/ — alterna activo/inactivo."""
    if not _puede_logistica_global(request.user):
        return Response({'detail': 'Sin permiso.'}, status=403)
    prov = get_object_or_404(Proveedor, pk=pk)
    prov.activo = not prov.activo
    prov.save(update_fields=['activo'])
    return Response({'ok': True, 'activo': prov.activo})


@api_view(['DELETE'])
@authentication_classes([TokenAuthentication])
@permission_classes([IsAuthenticated])
def eliminar_proveedor(request, pk):
    """DELETE /api/proveedores/{pk}/eliminar/"""
    if not _puede_logistica_global(request.user):
        return Response({'detail': 'Sin permiso.'}, status=403)
    prov = get_object_or_404(Proveedor, pk=pk)
    prov.delete()
    return Response({'ok': True})


# ── Catálogos / Lookups: SUNAT (RUC/DNI via Factiliza) ────────────────────

@api_view(['POST'])
@authentication_classes([TokenAuthentication])
@permission_classes([IsAuthenticated])
def consulta_sunat(request):
    """POST /api/consulta-doc/  body: {numero}

    Proxy autenticado a Factiliza para consultar RUC (11 dígitos) o DNI (8).
    Mismo payload de respuesta que `maquinaria:consulta_doc` (web).
    """
    import requests as _requests
    from django.conf import settings

    numero = str((request.data.get('numero') or '')).strip()
    if len(numero) == 8 and numero.isdigit():
        tipo = 'dni'
    elif len(numero) == 11 and numero.isdigit():
        tipo = 'ruc'
    else:
        return Response({'ok': False, 'detail': 'DNI = 8 dígitos, RUC = 11 dígitos.'}, status=400)

    token = getattr(settings, 'FACTILIZA_TOKEN', '')
    if not token:
        return Response({'ok': False, 'detail': 'Servicio no configurado.'}, status=500)

    url = f'https://api.factiliza.com/pe/v1/{tipo}/info/{numero}'
    try:
        r = _requests.get(
            url,
            headers={'Authorization': f'Bearer {token}', 'Accept': 'application/json'},
            timeout=20,
        )
    except _requests.RequestException as e:
        return Response({'ok': False, 'detail': f'Error de conexión: {e}'}, status=502)

    try:
        body = r.json()
    except (ValueError,):
        return Response({'ok': False, 'detail': 'Respuesta inválida del servicio.'}, status=502)

    if r.status_code >= 400 or int(body.get('status') or 200) >= 400:
        return Response(
            {'ok': False,
             'detail': body.get('message') or 'No se encontró información.'},
            status=404,
        )

    data = body.get('data') or {}
    nombres          = (data.get('nombres') or '').strip()
    apellido_paterno = (data.get('apellido_paterno') or '').strip()
    apellido_materno = (data.get('apellido_materno') or '').strip()
    if tipo == 'ruc':
        razon = (data.get('nombre_o_razon_social') or '').strip()
    else:
        razon = ' '.join(filter(None, [nombres, apellido_paterno, apellido_materno])).strip()

    return Response({
        'ok':                       True,
        'tipo':                     tipo,
        'razon_social':             razon,
        'nombre_comercial':         (data.get('nombre_comercial') or '').strip(),
        'direccion':                (data.get('direccion') or '').strip(),
        'nombres':                  nombres,
        'apellido_paterno':         apellido_paterno,
        'apellido_materno':         apellido_materno,
        'departamento':             (data.get('departamento') or '').strip(),
        'provincia':                (data.get('provincia') or '').strip(),
        'distrito':                 (data.get('distrito') or '').strip(),
        'estado_sunat':             (data.get('estado') or '').strip(),
        'condicion_sunat':          (data.get('condicion') or '').strip(),
        'tipo_contribuyente':       (data.get('tipo') or data.get('tipo_contribuyente') or '').strip(),
        'fecha_inicio_actividades': (data.get('fecha_inicio_actividades') or data.get('actividad_inicio') or '').strip(),
    })


# ── Logística: Reportes / Análisis ───────────────────────────────────────

@api_view(['GET'])
@authentication_classes([TokenAuthentication])
@permission_classes([IsAuthenticated])
def reporte_cuadrilla_log(request, proyecto_id):
    """GET /api/proyectos/{pid}/reportes/cuadrilla/

    Vista read-only de personal y cuadrillas del proyecto (réplica de
    `logistica:cuadrilla_log`). Devuelve dos listas: trabajadores (con
    cargo) y cuadrillas (con conteo de integrantes).
    """
    if _proyecto_o_403(request.user, proyecto_id) is None:
        return Response({'detail': 'Sin acceso a este proyecto.'}, status=403)
    if not tiene(request.user, 'puede_ver_logistica', proyecto_id=proyecto_id):
        return Response({'detail': 'Sin permiso.'}, status=403)

    from django.db.models import Count
    from apps.maquinaria.models import Trabajador, Cuadrilla

    tr = (Trabajador.objects.filter(proyecto_id=proyecto_id)
          .select_related('tipo_personal')
          .order_by('apellidos', 'nombres'))
    cu = (Cuadrilla.objects.filter(proyecto_id=proyecto_id)
          .select_related('capataz')
          .annotate(n_integrantes=Count('integrantes'))
          .order_by('nombre'))

    trabajadores = [{
        'id':       t.pk,
        'nombres':  t.nombres,
        'apellidos': t.apellidos,
        'nombre_completo': t.nombre_completo(),
        'dni':      t.dni,
        'telefono': t.telefono,
        'cargo':    t.tipo_personal.nombre if t.tipo_personal else '',
        'activo':   t.activo,
    } for t in tr]

    cuadrillas = [{
        'id':             c.pk,
        'nombre':         c.nombre,
        'capataz':        c.capataz.nombre_completo() if c.capataz else '',
        'n_integrantes':  c.n_integrantes,
        'activo':         c.activo,
    } for c in cu]

    return Response({
        'trabajadores':   trabajadores,
        'cuadrillas':     cuadrillas,
        'total_trabaj':   len(trabajadores),
        'activos_trabaj': sum(1 for x in trabajadores if x['activo']),
        'total_cuadr':    len(cuadrillas),
        'activas_cuadr':  sum(1 for x in cuadrillas if x['activo']),
    })


@api_view(['GET'])
@authentication_classes([TokenAuthentication])
@permission_classes([IsAuthenticated])
def reporte_maquinaria_log(request, proyecto_id):
    """GET /api/proyectos/{pid}/reportes/maquinaria/

    Catálogo de máquinas activas con horas acumuladas y turnos registrados
    en este proyecto (réplica de `logistica:maquinaria_log`).
    """
    if _proyecto_o_403(request.user, proyecto_id) is None:
        return Response({'detail': 'Sin acceso a este proyecto.'}, status=403)
    if not tiene(request.user, 'puede_ver_logistica', proyecto_id=proyecto_id):
        return Response({'detail': 'Sin permiso.'}, status=403)

    from django.db.models import Sum, Count, Q
    from apps.maquinaria.models import Maquinaria, RegistroMaquinaria

    maquinas = (Maquinaria.objects.filter(activo=True)
                .annotate(
                    total_hm=Sum('registromaquinaria__horas',
                                 filter=Q(registromaquinaria__proyecto_id=proyecto_id)),
                    n_turnos=Count('registromaquinaria',
                                   filter=Q(registromaquinaria__proyecto_id=proyecto_id)),
                )
                .order_by('codigo'))

    total_hm = RegistroMaquinaria.objects.filter(proyecto_id=proyecto_id) \
        .aggregate(t=Sum('horas'))['t'] or 0

    def f(v):
        try: return float(v)
        except Exception: return 0.0

    items = [{
        'id':         m.pk,
        'codigo':     m.codigo,
        'nombre':     m.nombre,
        'tipo_equipo': m.tipo_equipo,
        'placa':      m.placa,
        'operador':   m.operador,
        'total_hm':   f(m.total_hm),
        'n_turnos':   m.n_turnos or 0,
    } for m in maquinas]

    return Response({
        'maquinas':         items,
        'total_hm_proyecto': f(total_hm),
        'con_uso':          sum(1 for x in items if x['n_turnos'] > 0),
        'total_maquinas':   len(items),
    })


# ── Requerimientos: Acciones Aprobar / Anular ─────────────────────────────

def _puede_revisar_req(user, proyecto_id):
    """Para aprobar/anular un REQ. Logística con `puede_revisar_reqs_log`
    o Jefe de Obra con `puede_aprobar_requerimientos`."""
    return (tiene(user, 'puede_revisar_reqs_log',        proyecto_id=proyecto_id) or
            tiene(user, 'puede_aprobar_requerimientos', proyecto_id=proyecto_id))


@api_view(['POST'])
@authentication_classes([TokenAuthentication])
@permission_classes([IsAuthenticated])
def aprobar_requerimiento(request, pk):
    """POST /api/requerimientos/{pk}/aprobar/

    body: { "items": [ {"id": <detalle_id>, "cantidad_aprobada": "N"}, ... ] }

    Si falta un ítem en el body, se asume `cantidad_aprobada = cantidad_requerida`.
    Replica la lógica de `logistica:req_revisar_log` (modo normal, sin añadir
    ni sustituir ítems — eso queda en la web).
    """
    from decimal import Decimal, InvalidOperation
    from apps.requerimientos.models import Requerimiento

    req = get_object_or_404(Requerimiento.objects.prefetch_related('detalles'), pk=pk)
    if _proyecto_o_403(request.user, req.proyecto_id) is None:
        return Response({'detail': 'Sin acceso a este proyecto.'}, status=403)
    if not _puede_revisar_req(request.user, req.proyecto_id):
        return Response({'detail': 'Sin permiso para aprobar requerimientos.'},
                        status=403)

    ESTADOS_EDITABLES = ('ENVIADO', 'EN_REVISION', 'APROBADO')
    if req.estado not in ESTADOS_EDITABLES:
        return Response({'detail': f'REQ en estado {req.estado} no se puede aprobar.'},
                        status=400)

    # Si viene de ENVIADO, pasa a EN_REVISION como en la web.
    if req.estado == 'ENVIADO':
        req.estado = 'EN_REVISION'
        req.save(update_fields=['estado'])

    # Parsear body.
    body_items = {}
    for it in (request.data.get('items') or []):
        try:
            did = int(it.get('id'))
            c   = Decimal(str(it.get('cantidad_aprobada', '0')))
            body_items[did] = c
        except (TypeError, ValueError, InvalidOperation):
            continue

    detalles = list(req.detalles.all())
    aprobaciones = {}
    errores = []
    for det in detalles:
        req_cant = det.cantidad_requerida or Decimal('0')
        # Default: se aprueba lo requerido.
        aprobada = body_items.get(det.pk, req_cant)
        if aprobada < 0:
            errores.append(f'"{det.descripcion or det.pk}": cantidad negativa.')
        elif aprobada > req_cant:
            errores.append(
                f'"{det.descripcion or det.pk}": {aprobada} supera lo requerido ({req_cant}).'
            )
        else:
            aprobaciones[det.pk] = aprobada
    if errores:
        return Response({'detail': errores[0], 'errores': errores}, status=400)

    # Validar saldo global del presupuesto por insumo.
    from apps.presupuesto.services import saldo_disponible_insumo, consolidar_por_insumo
    pares = [(d.insumo_id, aprobaciones[d.pk]) for d in detalles
             if d.insumo_id and aprobaciones.get(d.pk)]
    pedido = consolidar_por_insumo(pares)
    from apps.presupuesto.models import InsumoPresupuesto as _Ins
    errores_saldo = []
    for ins_id, cant in pedido.items():
        try: ins = _Ins.objects.get(pk=ins_id)
        except _Ins.DoesNotExist: continue
        disp = saldo_disponible_insumo(ins, excluir_req_pk=req.pk)
        if cant > disp:
            errores_saldo.append(
                f'"{ins.descripcion}": aprobación ({cant}) supera el saldo '
                f'disponible ({disp} {ins.unidad or "und"}).'
            )
    if errores_saldo:
        return Response({'detail': errores_saldo[0],
                         'errores': errores_saldo}, status=400)

    # Persistir aprobaciones.
    from django.db import transaction
    es_parcial = False
    with transaction.atomic():
        for det in detalles:
            cant_apr = aprobaciones[det.pk]
            det.cantidad_aprobada = cant_apr
            det.save(update_fields=['cantidad_aprobada'])
            if cant_apr < (det.cantidad_requerida or Decimal('0')):
                es_parcial = True
        req.estado = 'PARCIAL' if es_parcial else 'APROBADO'
        req.aprobacion_vista = False
        req.save(update_fields=['estado', 'aprobacion_vista'])
        # Limpia guías PENDIENTE heredadas (mismo comportamiento que web).
        GuiaRemision.objects.filter(requerimiento=req, estado='PENDIENTE').delete()

    return Response(RequerimientoSerializer(req).data)


@api_view(['POST'])
@authentication_classes([TokenAuthentication])
@permission_classes([IsAuthenticated])
def anular_requerimiento(request, pk):
    """POST /api/requerimientos/{pk}/anular/

    body: { "justificacion": "texto obligatorio" }

    Reglas (igual que `logistica:req_anular_log`):
      - Solo si estado IN (APROBADO, PARCIAL).
      - Justificación obligatoria.
      - No se puede si hay guía con estado EN_TRANSITO o ENTREGADO.
      - Guías PENDIENTE pasan a ANULADO.
    """
    from decimal import Decimal
    from apps.requerimientos.models import Requerimiento, HistorialRevisionReq

    req = get_object_or_404(Requerimiento, pk=pk)
    if _proyecto_o_403(request.user, req.proyecto_id) is None:
        return Response({'detail': 'Sin acceso a este proyecto.'}, status=403)
    if not _puede_revisar_req(request.user, req.proyecto_id):
        return Response({'detail': 'Sin permiso para anular requerimientos.'},
                        status=403)
    if req.estado not in ('APROBADO', 'PARCIAL'):
        return Response({'detail': 'Solo se pueden anular REQs APROBADO/PARCIAL.'},
                        status=400)

    # Guía bloqueante.
    guia_bloq = req.guias_remision.filter(
        estado__in=('EN_TRANSITO', 'ENTREGADO'),
    ).first()
    if guia_bloq:
        return Response({'detail':
            f'No se puede anular: la guía {guia_bloq.numero} está {guia_bloq.estado}.'
        }, status=400)

    justif = (request.data.get('justificacion') or '').strip()
    if not justif:
        return Response({'detail': 'La justificación es obligatoria.'}, status=400)

    req.estado = 'ANULADO'
    req.save(update_fields=['estado'])
    req.guias_remision.filter(estado='PENDIENTE').update(estado='ANULADO')
    HistorialRevisionReq.objects.create(
        requerimiento=req, accion='ANULAR',
        descripcion=f'Requerimiento REQ{req.numero} anulado',
        unidad='', cantidad=Decimal('0'),
        justificacion=justif, usuario=request.user,
    )

    return Response(RequerimientoSerializer(req).data)


# ── Almacén: Consumo (agregado por insumo) ────────────────────────────────

@api_view(['GET'])
@authentication_classes([TokenAuthentication])
@permission_classes([IsAuthenticated])
def consumo_almacen(request, proyecto_id):
    """GET /api/proyectos/{pid}/consumo/?tipo=&desde=YYYY-MM-DD&hasta=YYYY-MM-DD

    Agregado del consumo de almacén por insumo (sumando salidas del proyecto).
    Replica la vista web `almacen:consumo`.
    """
    proyecto = _proyecto_o_403(request.user, proyecto_id)
    if proyecto is None:
        return Response({'detail': 'Sin acceso a este proyecto.'}, status=403)
    if not tiene(request.user, 'puede_ver_almacen', proyecto_id=proyecto_id):
        return Response({'detail': 'Sin permiso.'}, status=403)

    from decimal import Decimal
    from apps.almacen.models import DetalleSalida

    tipo_sel = (request.GET.get('tipo')  or '').strip()
    desde    = (request.GET.get('desde') or '').strip()
    hasta    = (request.GET.get('hasta') or '').strip()

    qs = (DetalleSalida.objects
          .filter(salida__proyecto_id=proyecto_id)
          .select_related('insumo', 'salida'))
    if desde:
        qs = qs.filter(salida__fecha__gte=desde)
    if hasta:
        qs = qs.filter(salida__fecha__lte=hasta)
    if tipo_sel:
        qs = qs.filter(insumo__tipo=tipo_sel)

    agg = {}
    for det in qs:
        key = det.insumo_id if det.insumo_id else f'__{det.descripcion}'
        if key not in agg:
            agg[key] = {
                'insumo_id':     det.insumo_id,
                'descripcion':   det.insumo.descripcion if det.insumo else
                                 (det.descripcion or '—'),
                'unidad':        det.insumo.unidad if det.insumo else det.unidad,
                'tipo':          det.insumo.tipo if det.insumo else '',
                'tipo_display':  det.insumo.get_tipo_display()
                                 if det.insumo else '—',
                'total_cantidad': Decimal('0'),
                'total_costo':    Decimal('0'),
                'num_registros':  0,
            }
        agg[key]['total_cantidad'] += det.cantidad or Decimal('0')
        agg[key]['total_costo']    += det.subtotal()
        agg[key]['num_registros']  += 1

    def f(v):
        try: return float(v)
        except Exception: return 0.0

    items = sorted(agg.values(),
                   key=lambda x: (x['descripcion'] or '').lower())
    items_out = [{
        'insumo_id':      it['insumo_id'],
        'descripcion':    it['descripcion'],
        'unidad':         it['unidad'],
        'tipo':           it['tipo'],
        'tipo_display':   it['tipo_display'],
        'total_cantidad': f(it['total_cantidad']),
        'total_costo':    f(it['total_costo']),
        'num_registros':  it['num_registros'],
    } for it in items]
    total_costo = sum(f(it['total_costo']) for it in items)

    return Response({
        'items':       items_out,
        'total_costo': total_costo,
        'total_insumos': len(items_out),
        'filtros': {'tipo': tipo_sel, 'desde': desde, 'hasta': hasta},
    })


# ── Logística: Crear Guía de Remisión ─────────────────────────────────────

@api_view(['GET'])
@authentication_classes([TokenAuthentication])
@permission_classes([IsAuthenticated])
def ocs_disponibles_guia(request, proyecto_id):
    """GET /api/proyectos/{pid}/guias/ocs-disponibles/

    Órdenes de Compra del módulo Logística aún NO asignadas a una guía
    activa (no eliminadas). Es la lista base para "Crear Guía". Replica el
    helper `_ocs_disponibles` de la web.
    """
    if _proyecto_o_403(request.user, proyecto_id) is None:
        return Response({'detail': 'Sin acceso a este proyecto.'}, status=403)
    if not tiene(request.user, 'puede_gestionar_logistica', proyecto_id=proyecto_id):
        return Response({'detail': 'Sin permiso.'}, status=403)

    from apps.logistica.views import _ocs_disponibles

    disponibles = list(_ocs_disponibles(_proyecto_o_403(request.user, proyecto_id)))
    out = []
    for oc in disponibles:
        items = []
        for d in oc.detalles.all():
            items.append({
                'descripcion': d.descripcion or (d.insumo.descripcion if d.insumo else ''),
                'unidad':      d.unidad or (d.insumo.unidad if d.insumo else ''),
                'cantidad':    str(d.cantidad or 0),
            })
        out.append({
            'id':              oc.pk,
            'numero':          oc.numero,
            'proveedor':       oc.proveedor.razon_social if oc.proveedor else '',
            'proveedor_ruc':   oc.proveedor.ruc if oc.proveedor else '',
            'fecha_entrega':   oc.fecha_entrega.isoformat() if oc.fecha_entrega else '',
            'items':           items,
        })

    # Sugerimos el próximo número de guía para que la UI lo muestre.
    from apps.logistica.views import _siguiente_numero_guia
    proyecto = _proyecto_o_403(request.user, proyecto_id)
    siguiente = _siguiente_numero_guia(proyecto)

    return Response({
        'ocs':               out,
        'siguiente_numero':  siguiente,
    })


@api_view(['POST'])
@authentication_classes([TokenAuthentication])
@permission_classes([IsAuthenticated])
def crear_guia(request, proyecto_id):
    """POST /api/proyectos/{pid}/guias/crear/

    body:
      {
        "ocs":            [<id>, <id>, ...],           # obligatorio ≥1
        "fecha_traslado": "YYYY-MM-DD",                # obligatorio
        "motivo":         "TRASLADO_OBRA|OTRO|...",    # default TRASLADO_OBRA
        "motivo_otro":    "texto si motivo=OTRO",
        "origen":         "...",                        # obligatorio
        "destino":        "...",                        # obligatorio
        "conductor":      "...",
        "placa":          "...",
        "licencia":       "...",
        "peso_kg":        "numérico opcional",
        "observaciones":  "...",
        "unir_duplicados": false
      }

    Crea la guía directamente en EN_TRANSITO y descuenta el stock en obra
    (misma lógica que `logistica:guia_crear_ajax`).
    """
    import datetime
    from decimal import Decimal, InvalidOperation
    from django.db import transaction

    proyecto = _proyecto_o_403(request.user, proyecto_id)
    if proyecto is None:
        return Response({'detail': 'Sin acceso a este proyecto.'}, status=403)
    if not tiene(request.user, 'puede_gestionar_logistica', proyecto_id=proyecto_id):
        return Response({'detail': 'Sin permiso para crear guías.'}, status=403)

    from apps.logistica.models import MOTIVOS_TRASLADO
    from apps.logistica.views import (
        _ocs_disponibles, _despachar_ocs, _siguiente_numero_guia,
    )

    data = request.data
    # ── Validar OCs ──
    raw_ocs = data.get('ocs') or []
    if not isinstance(raw_ocs, list):
        return Response({'detail': 'ocs debe ser lista.'}, status=400)
    ids = []
    for v in raw_ocs:
        try:
            iv = int(v)
            if iv not in ids: ids.append(iv)
        except (TypeError, ValueError):
            continue
    if not ids:
        return Response({'detail': 'Selecciona al menos una orden de compra.'},
                        status=400)
    disponibles = list(_ocs_disponibles(proyecto))
    elegidas = [oc for oc in disponibles if oc.pk in ids]
    if len(elegidas) != len(ids):
        return Response({'detail': 'Alguna orden de compra ya no está disponible '
                                   '(ya viaja en otra guía).'},
                        status=400)

    # ── Validar campos ──
    fecha_traslado = (data.get('fecha_traslado') or '').strip()
    if not fecha_traslado:
        return Response({'detail': 'La fecha de traslado es obligatoria.'},
                        status=400)
    origen  = (data.get('origen')  or '').strip()
    destino = (data.get('destino') or '').strip()
    if not origen or not destino:
        return Response({'detail': 'Punto de partida y punto de llegada son '
                                   'obligatorios.'}, status=400)
    motivo = (data.get('motivo') or 'TRASLADO_OBRA').strip()
    if motivo not in dict(MOTIVOS_TRASLADO):
        motivo = 'TRASLADO_OBRA'
    motivo_otro = (data.get('motivo_otro') or '').strip()
    if motivo == 'OTRO' and not motivo_otro:
        return Response({'detail': 'Indica el motivo cuando eliges "Otro".'},
                        status=400)
    peso_raw = (str(data.get('peso_kg') or '')).strip()
    peso_kg = None
    if peso_raw:
        try: peso_kg = Decimal(peso_raw)
        except InvalidOperation:
            return Response({'detail': 'Peso bruto inválido.'}, status=400)

    # ── Crear ──
    with transaction.atomic():
        guia = GuiaRemision.objects.create(
            proyecto=proyecto,
            numero=_siguiente_numero_guia(proyecto),
            fecha_emision=datetime.date.today(),
            fecha_traslado=fecha_traslado,
            motivo=motivo, motivo_otro=motivo_otro,
            origen=origen, destino=destino,
            conductor=(data.get('conductor') or '').strip(),
            placa=(data.get('placa') or '').strip(),
            licencia=(data.get('licencia') or '').strip(),
            peso_kg=peso_kg,
            observaciones=(data.get('observaciones') or '').strip(),
            estado='EN_TRANSITO',
        )
        guia.ocs.set(elegidas)
        unir = data.get('unir_duplicados') is True
        _despachar_ocs(guia, elegidas, unir_duplicados=unir)

    return Response(GuiaRemisionSerializer(guia).data, status=201)


# ── Cotizaciones: Crear desde REQ ─────────────────────────────────────────

@api_view(['GET'])
@authentication_classes([TokenAuthentication])
@permission_classes([IsAuthenticated])
def saldo_cotizable_req(request, pk):
    """GET /api/requerimientos/{pk}/saldo-cotizable/

    Devuelve los ítems APROBADOS del REQ con:
      - cantidad_aprobada (total aprobado en revisión)
      - ya_cotizado   (Σ cantidad en COT APROBADAS de este REQ)
      - saldo         (aprobada − ya_cotizado) → el tope cotizable aún disponible

    Base para el formulario "Nueva cotización desde REQ". Ítems con saldo ≤ 0
    se incluyen pero el frontend puede ocultarlos o deshabilitarlos.
    """
    from decimal import Decimal
    from apps.requerimientos.models import Requerimiento

    req = get_object_or_404(
        Requerimiento.objects.prefetch_related('detalles__insumo'), pk=pk,
    )
    if _proyecto_o_403(request.user, req.proyecto_id) is None:
        return Response({'detail': 'Sin acceso a este proyecto.'}, status=403)
    if not _puede_gestionar_cotizaciones(request.user, req.proyecto_id):
        return Response({'detail': 'Sin permiso para cotizar.'}, status=403)

    from apps.almacen.views import _saldo_cotizable, _clave_item_cot
    saldos = _saldo_cotizable(req)  # {clave: saldo}

    items = []
    for d in req.detalles.all():
        aprob = d.cantidad_aprobada or Decimal('0')
        if aprob <= 0:
            continue
        clave = _clave_item_cot(d.insumo_id, d.descripcion)
        saldo = saldos.get(clave, aprob)
        items.append({
            'detalle_id':         d.pk,
            'insumo_id':          d.insumo_id,
            'descripcion':        d.descripcion or (d.insumo.descripcion if d.insumo else ''),
            'unidad':             d.unidad or (d.insumo.unidad if d.insumo else ''),
            'cantidad_aprobada':  float(aprob),
            'ya_cotizado':        float(aprob - saldo),
            'saldo':              float(saldo) if saldo > 0 else 0.0,
        })

    return Response({
        'req_id':        req.pk,
        'req_numero':    req.numero,
        'proyecto_id':   req.proyecto_id,
        'items':         items,
        'siguiente_numero_cot': _sugerir_numero_cot(req),
    })


def _sugerir_numero_cot(req):
    """Replica la numeración de web: base = req.numero; si ya hay COT previas,
    agrega sufijo -2, -3, etc. (mismo criterio que `cot_desde_req`)."""
    from apps.almacen.models import Cotizacion as _Cot
    base = str(req.numero)
    previas = req.cotizaciones_origen.count()
    n = base if previas == 0 else f'{base}-{previas + 1}'
    while _Cot.objects.filter(proyecto_id=req.proyecto_id, numero=n).exists():
        previas += 1
        n = f'{base}-{previas + 1}'
    return n


@api_view(['POST'])
@authentication_classes([TokenAuthentication])
@permission_classes([IsAuthenticated])
def crear_cotizacion_desde_req(request, pk):
    """POST /api/requerimientos/{pk}/cotizar/

    body:
      {
        "proveedor": "Razón social",
        "ruc":       "",
        "direccion": "",
        "celular":   "",
        "items": [
          {"detalle_id": N, "cantidad": "X", "descripcion": "...", "unidad": "..."},
          ...
        ]
      }

    Validaciones (idénticas a `almacen:cot_desde_req`):
      - ≥1 ítem con cantidad > 0.
      - Saldo cotizable por REQ no superado (mismo helper `_errores_contra_saldo`).
      - Numeración espeja N° del REQ.
    """
    from decimal import Decimal, InvalidOperation
    from django.utils.timezone import now
    from apps.requerimientos.models import Requerimiento

    req = get_object_or_404(
        Requerimiento.objects.prefetch_related('detalles__insumo'), pk=pk,
    )
    if _proyecto_o_403(request.user, req.proyecto_id) is None:
        return Response({'detail': 'Sin acceso a este proyecto.'}, status=403)
    if not _puede_gestionar_cotizaciones(request.user, req.proyecto_id):
        return Response({'detail': 'Sin permiso para cotizar.'}, status=403)

    # ── Normalizar ítems ──
    from apps.presupuesto.models import InsumoPresupuesto as _Ins
    detalle_por_pk = {d.pk: d for d in req.detalles.all()}

    items_candidatos = []
    for raw in (request.data.get('items') or []):
        try:
            cant = Decimal(str(raw.get('cantidad') or '0'))
        except (InvalidOperation, TypeError):
            continue
        if cant <= 0:
            continue
        det_id = raw.get('detalle_id')
        det = detalle_por_pk.get(int(det_id)) if det_id is not None else None
        insumo = None
        insumo_id = None
        descripcion = (raw.get('descripcion') or '').strip()
        unidad = (raw.get('unidad') or '').strip()
        if det:
            insumo = det.insumo
            insumo_id = det.insumo_id
            if not descripcion:
                descripcion = det.descripcion or (det.insumo.descripcion if det.insumo else '')
            if not unidad:
                unidad = det.unidad or (det.insumo.unidad if det.insumo else '')
        items_candidatos.append({
            'insumo':      insumo,
            'insumo_id':   insumo_id,
            'descripcion': descripcion,
            'cantidad':    cant,
            'unidad':      unidad,
        })

    if not items_candidatos:
        return Response({'detail': 'La cotización necesita al menos un ítem.'},
                        status=400)

    # ── Validar saldo cotizable ──
    from apps.almacen.views import _errores_contra_saldo
    errores = _errores_contra_saldo(req, items_candidatos)
    if errores:
        return Response({'detail': errores[0], 'errores': errores}, status=400)

    # ── Numeración ──
    numero = _sugerir_numero_cot(req)

    # ── Crear ──
    from apps.almacen.models import Cotizacion, DetalleCotizacion
    from django.db import transaction
    with transaction.atomic():
        cot = Cotizacion.objects.create(
            proyecto_id=req.proyecto_id,
            requerimiento_origen=req,
            numero=numero,
            fecha=now().date(),
            proveedor=(request.data.get('proveedor') or '').strip()[:200],
            ruc=(request.data.get('ruc') or '').strip()[:11],
            direccion=(request.data.get('direccion') or '').strip()[:255],
            celular=(request.data.get('celular') or '').strip()[:20],
            estado='PENDIENTE',
            observaciones=f'Solicitud de cotización generada desde REQ{req.numero}',
        )
        for it in items_candidatos:
            DetalleCotizacion.objects.create(
                cotizacion=cot,
                insumo=it['insumo'],
                descripcion=it['descripcion'],
                cantidad=it['cantidad'],
                precio_unitario=Decimal('0'),
                unidad=it['unidad'],
            )

    return Response(CotizacionSerializer(cot).data, status=201)

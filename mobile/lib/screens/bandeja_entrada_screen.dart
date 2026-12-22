import 'requerimiento_list_screen.dart';

/// "Ingreso de Requerimiento de almacén" — bandeja del Jefe de Obra con los
/// requerimientos en estado `SOLICITADO` originados por el Almacenero.
/// Reusa `RequerimientoListScreen` con filtros fijos.
class BandejaEntradaScreen extends RequerimientoListScreen {
  const BandejaEntradaScreen({super.key, required super.proyecto})
      : super(
          tituloCustom: 'Ingreso de Requerimientos de almacén',
          estadoFijo:   'SOLICITADO',
          origenFijo:   'ALMACEN',
          soloAjenos:   true,
        );
}

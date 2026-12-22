import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

/// Notificador global del color primario del tema. Lo usa [MaterialApp] en
/// [main.dart] via [ValueListenableBuilder] para re-renderizar la app cuando
/// cambia el branding (por ejemplo, al editar el color desde "Configurar
/// Empresa", o al leer un color nuevo tras login).
///
/// El color del notifier es el **acento** (botones primarios, highlights).
/// La estética base de la app es Polaris (Shopify): blanco, grises cálidos,
/// bordes sutiles. Cambiar el color de la empresa no "pinta" la app entera
/// — solo reemplaza el acento.
final ValueNotifier<Color> colorPrimarioNotifier =
    ValueNotifier<Color>(const Color(0xFF008060)); // verde Shopify default

/// Parsea un string `#RRGGBB` a Color. Fallback al verde Shopify.
Color colorDesdeHex(String hex) {
  var h = hex.trim();
  if (h.startsWith('#')) h = h.substring(1);
  if (h.length == 6) h = 'FF$h';
  if (h.length != 8) return const Color(0xFF008060);
  try {
    return Color(int.parse(h, radix: 16));
  } catch (_) {
    return const Color(0xFF008060);
  }
}

/// Paleta Polaris — tokens grises cálidos y neutros fríos sobre blanco.
class _Polaris {
  static const bg       = Color(0xFFF6F6F7); // Scaffold background
  static const surface  = Color(0xFFFFFFFF); // Cards, AppBar
  static const subtle   = Color(0xFFFAFBFB); // Inputs filled, hover suave
  static const divider  = Color(0xFFE1E3E5); // Bordes de cards, divisores
  static const border   = Color(0xFFC9CCCF); // Borde de inputs
  static const text     = Color(0xFF202223); // Texto principal
  static const subdued  = Color(0xFF6D7175); // Texto secundario / labels
  static const disabled = Color(0xFFBABEC3); // Hints, disabled

  // Estados (para badges / mensajes)
  static const critical = Color(0xFFD72C0D);
  static const warning  = Color(0xFFB98900);
  static const success  = Color(0xFF008060);
  static const info     = Color(0xFF00527C);
}

/// Construye el ThemeData Polaris con el color de la empresa como acento.
ThemeData construirTema(Color accent) {
  final base = ThemeData.light(useMaterial3: true);

  // Tipografía: Inter, pesos 400/500/600/700. Tamaños compactos tipo Polaris.
  final textTheme = GoogleFonts.interTextTheme(base.textTheme).copyWith(
    displayLarge:  const TextStyle(fontSize: 28, fontWeight: FontWeight.w700, color: _Polaris.text,    letterSpacing: -0.3),
    headlineMedium:const TextStyle(fontSize: 20, fontWeight: FontWeight.w600, color: _Polaris.text,    letterSpacing: -0.2),
    titleLarge:    const TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: _Polaris.text),
    titleMedium:   const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: _Polaris.text),
    titleSmall:    const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: _Polaris.text),
    bodyLarge:     const TextStyle(fontSize: 14, fontWeight: FontWeight.w400, color: _Polaris.text),
    bodyMedium:    const TextStyle(fontSize: 13, fontWeight: FontWeight.w400, color: _Polaris.text),
    bodySmall:     const TextStyle(fontSize: 12, fontWeight: FontWeight.w400, color: _Polaris.subdued),
    labelLarge:    const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: _Polaris.text),
    labelMedium:   const TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: _Polaris.subdued, letterSpacing: 0.1),
    labelSmall:    const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: _Polaris.subdued, letterSpacing: 0.3),
  );

  final scheme = ColorScheme.light(
    primary:        accent,
    onPrimary:      Colors.white,
    secondary:      accent,
    onSecondary:    Colors.white,
    error:          _Polaris.critical,
    onError:        Colors.white,
    surface:        _Polaris.surface,
    onSurface:      _Polaris.text,
    surfaceContainerHighest: _Polaris.subtle,
    outline:        _Polaris.border,
    outlineVariant: _Polaris.divider,
  );

  return base.copyWith(
    colorScheme: scheme,
    textTheme:   textTheme,
    primaryTextTheme: textTheme,
    scaffoldBackgroundColor: _Polaris.bg,
    canvasColor: _Polaris.surface,
    dividerColor: _Polaris.divider,

    // AppBar blanco con borde inferior fino (patrón Polaris)
    appBarTheme: AppBarTheme(
      backgroundColor: _Polaris.surface,
      foregroundColor: _Polaris.text,
      elevation: 0,
      scrolledUnderElevation: 0,
      shape: const Border(
        bottom: BorderSide(color: _Polaris.divider, width: 1),
      ),
      titleTextStyle: GoogleFonts.inter(
        fontSize: 15, fontWeight: FontWeight.w600, color: _Polaris.text,
      ),
      iconTheme: const IconThemeData(color: _Polaris.text, size: 20),
      actionsIconTheme: const IconThemeData(color: _Polaris.subdued, size: 20),
      systemOverlayStyle: SystemUiOverlayStyle.dark,
    ),

    // Cards: fondo blanco, borde sutil, radius 10, sin elevación
    cardTheme: CardThemeData(
      color: _Polaris.surface,
      elevation: 0,
      margin: const EdgeInsets.symmetric(vertical: 4),
      shape: RoundedRectangleBorder(
        side: const BorderSide(color: _Polaris.divider, width: 1),
        borderRadius: BorderRadius.circular(10),
      ),
      clipBehavior: Clip.antiAlias,
    ),

    // Botones primarios: acento con radio corto y padding generoso
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: accent,
        foregroundColor: Colors.white,
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
        textStyle: GoogleFonts.inter(fontSize: 14, fontWeight: FontWeight.w600),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        elevation: 0,
      ),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: accent,
        foregroundColor: Colors.white,
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
        textStyle: GoogleFonts.inter(fontSize: 14, fontWeight: FontWeight.w600),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        elevation: 0,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: _Polaris.text,
        side: const BorderSide(color: _Polaris.border, width: 1),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
        textStyle: GoogleFonts.inter(fontSize: 14, fontWeight: FontWeight.w600),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: accent,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        textStyle: GoogleFonts.inter(fontSize: 14, fontWeight: FontWeight.w600),
      ),
    ),

    // Cursor + selección legibles en todos los TextField (evita texto blanco
    // cuando algún TextField no define style explícito).
    textSelectionTheme: TextSelectionThemeData(
      cursorColor:              _Polaris.text,
      selectionColor:           accent.withValues(alpha: 0.25),
      selectionHandleColor:     accent,
    ),

    // Inputs rellenos en gris muy claro, border verde al focus
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: _Polaris.subtle,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      hintStyle: const TextStyle(color: _Polaris.disabled, fontSize: 13),
      labelStyle: const TextStyle(color: _Polaris.subdued, fontSize: 13),
      floatingLabelStyle: TextStyle(color: accent, fontSize: 13, fontWeight: FontWeight.w500),
      border: OutlineInputBorder(
        borderSide: const BorderSide(color: _Polaris.border, width: 1),
        borderRadius: BorderRadius.circular(8),
      ),
      enabledBorder: OutlineInputBorder(
        borderSide: const BorderSide(color: _Polaris.border, width: 1),
        borderRadius: BorderRadius.circular(8),
      ),
      focusedBorder: OutlineInputBorder(
        borderSide: BorderSide(color: accent, width: 1.5),
        borderRadius: BorderRadius.circular(8),
      ),
      errorBorder: OutlineInputBorder(
        borderSide: const BorderSide(color: _Polaris.critical, width: 1),
        borderRadius: BorderRadius.circular(8),
      ),
    ),

    // FAB cuadrado-redondeado con el accent
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: accent,
      foregroundColor: Colors.white,
      elevation: 1,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
    ),

    // Divisores finos y suaves
    dividerTheme: const DividerThemeData(
      color: _Polaris.divider, thickness: 1, space: 1,
    ),

    // ListTiles compactos
    listTileTheme: const ListTileThemeData(
      iconColor: _Polaris.subdued,
      textColor: _Polaris.text,
      contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 2),
      horizontalTitleGap: 12,
      minLeadingWidth: 20,
      dense: true,
    ),

    // Chips tipo tag Polaris
    chipTheme: ChipThemeData(
      backgroundColor: _Polaris.subtle,
      side: const BorderSide(color: _Polaris.divider),
      labelStyle: GoogleFonts.inter(
        fontSize: 12, fontWeight: FontWeight.w500, color: _Polaris.text,
      ),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
    ),

    // Dialogs con radius grande y borde fino
    dialogTheme: DialogThemeData(
      backgroundColor: _Polaris.surface,
      elevation: 8,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: _Polaris.divider, width: 1),
      ),
    ),

    // SnackBars más sobrias
    snackBarTheme: SnackBarThemeData(
      backgroundColor: _Polaris.text,
      contentTextStyle: GoogleFonts.inter(
        fontSize: 13, color: Colors.white, fontWeight: FontWeight.w500,
      ),
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
    ),

    // Drawer con borde derecho sutil
    drawerTheme: const DrawerThemeData(
      backgroundColor: _Polaris.surface,
      elevation: 0,
      shape: Border(right: BorderSide(color: _Polaris.divider, width: 1)),
    ),

  );
}

/// Tokens Polaris expuestos para que las pantallas puedan acceder a los
/// colores de estado sin re-inventarlos (badges, estados, bordes, etc.).
class PolarisColors {
  static const bg       = _Polaris.bg;
  static const surface  = _Polaris.surface;
  static const subtle   = _Polaris.subtle;
  static const divider  = _Polaris.divider;
  static const border   = _Polaris.border;
  static const text     = _Polaris.text;
  static const subdued  = _Polaris.subdued;
  static const disabled = _Polaris.disabled;
  static const critical = _Polaris.critical;
  static const warning  = _Polaris.warning;
  static const success  = _Polaris.success;
  static const info     = _Polaris.info;
}

import 'package:material_ui/material_ui.dart';

import '../datos/api.dart';

const colorMarca = Color(0xFF0F8A5F);
const colorMarcaOscuro = Color(0xFF0B6E4B);

class PaletaCultura extends ThemeExtension<PaletaCultura> {
  const PaletaCultura({
    required this.fondo,
    required this.superficie,
    required this.superficieAlt,
    required this.borde,
    required this.tinta,
    required this.tenue,
    required this.marca,
    required this.marcaOscuro,
    required this.marcaSuave,
    required this.barra,
    required this.verdeFondo,
    required this.verdeTexto,
    required this.verdeBorde,
    required this.ambarFondo,
    required this.ambarTexto,
    required this.ambarBorde,
    required this.rojoFondo,
    required this.rojoTexto,
    required this.rojoBorde,
    required this.azulFondo,
    required this.azulTexto,
    required this.azulBorde,
    required this.grisFondo,
    required this.grisTexto,
    required this.grisBorde,
  });

  final Color fondo, superficie, superficieAlt, borde, tinta, tenue, marca, marcaOscuro, marcaSuave, barra;
  final Color verdeFondo, verdeTexto, verdeBorde;
  final Color ambarFondo, ambarTexto, ambarBorde;
  final Color rojoFondo, rojoTexto, rojoBorde;
  final Color azulFondo, azulTexto, azulBorde;
  final Color grisFondo, grisTexto, grisBorde;

  static const claro = PaletaCultura(
    fondo: Color(0xFFF6F7F5),
    superficie: Color(0xFFFFFFFF),
    superficieAlt: Color(0xFFF0F2EE),
    borde: Color(0xFFE4E6E1),
    tinta: Color(0xFF18201A),
    tenue: Color(0xFF66706A),
    marca: Color(0xFF0F8A5F),
    marcaOscuro: Color(0xFF0B6E4B),
    marcaSuave: Color(0xFFE7F5EF),
    barra: Color(0xFF0F1A14),
    verdeFondo: Color(0xFFECFDF5),
    verdeTexto: Color(0xFF047857),
    verdeBorde: Color(0xFFA7F3D0),
    ambarFondo: Color(0xFFFFFBEB),
    ambarTexto: Color(0xFFB45309),
    ambarBorde: Color(0xFFFDE68A),
    rojoFondo: Color(0xFFFEF2F2),
    rojoTexto: Color(0xFFB91C1C),
    rojoBorde: Color(0xFFFECACA),
    azulFondo: Color(0xFFF0F9FF),
    azulTexto: Color(0xFF0369A1),
    azulBorde: Color(0xFFBAE6FD),
    grisFondo: Color(0xFFF4F4F5),
    grisTexto: Color(0xFF3F3F46),
    grisBorde: Color(0xFFE4E4E7),
  );

  static const oscuro = PaletaCultura(
    fondo: Color(0xFF0B110D),
    superficie: Color(0xFF131C17),
    superficieAlt: Color(0xFF1A2620),
    borde: Color(0xFF24332B),
    tinta: Color(0xFFEEF3EF),
    tenue: Color(0xFF95A59C),
    marca: Color(0xFF0F8A5F),
    marcaOscuro: Color(0xFF0A6B4A),
    marcaSuave: Color(0xFF122D22),
    barra: Color(0xFF080D0A),
    verdeFondo: Color(0xFF0A2E20),
    verdeTexto: Color(0xFF6EE7B7),
    verdeBorde: Color(0xFF065F46),
    ambarFondo: Color(0xFF2E1E09),
    ambarTexto: Color(0xFFFCD34D),
    ambarBorde: Color(0xFF92400E),
    rojoFondo: Color(0xFF331010),
    rojoTexto: Color(0xFFFCA5A5),
    rojoBorde: Color(0xFF991B1B),
    azulFondo: Color(0xFF0B2538),
    azulTexto: Color(0xFF7DD3FC),
    azulBorde: Color(0xFF075985),
    grisFondo: Color(0xFF27272A),
    grisTexto: Color(0xFFD4D4D8),
    grisBorde: Color(0xFF3F3F46),
  );

  @override
  PaletaCultura copyWith() => this;

  @override
  PaletaCultura lerp(PaletaCultura? other, double t) => t < 0.5 ? this : (other ?? this);
}

extension PaletaContexto on BuildContext {
  PaletaCultura get paleta =>
      Theme.of(this).extension<PaletaCultura>() ?? (Theme.of(this).brightness == Brightness.dark ? PaletaCultura.oscuro : PaletaCultura.claro);
}

ThemeData _tema(Brightness brillo) {
  final p = brillo == Brightness.dark ? PaletaCultura.oscuro : PaletaCultura.claro;
  final esquema = ColorScheme.fromSeed(
    seedColor: p.marca,
    brightness: brillo,
    surface: p.superficie,
    primary: p.marca,
    onPrimary: Colors.white,
    error: p.rojoTexto,
  );
  return ThemeData(
    colorScheme: esquema,
    useMaterial3: true,
    scaffoldBackgroundColor: p.fondo,
    extensions: [p],
    dividerColor: p.borde,
    dividerTheme: DividerThemeData(color: p.borde, thickness: 1),
    appBarTheme: AppBarTheme(
      backgroundColor: p.superficie,
      foregroundColor: p.tinta,
      elevation: 0,
      scrolledUnderElevation: 0.5,
      surfaceTintColor: Colors.transparent,
      shape: Border(bottom: BorderSide(color: p.borde)),
    ),
    cardTheme: CardThemeData(
      color: p.superficie,
      elevation: 0,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: p.borde),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: p.superficie,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: p.borde),
      ),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: p.superficie,
      surfaceTintColor: Colors.transparent,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: p.superficie,
      indicatorColor: p.marcaSuave,
      labelTextStyle: WidgetStateProperty.resolveWith((states) {
        final sel = states.contains(WidgetState.selected);
        return TextStyle(fontSize: 11, fontWeight: FontWeight.w500, color: sel ? p.marca : p.tenue);
      }),
      iconTheme: WidgetStateProperty.resolveWith((states) {
        final sel = states.contains(WidgetState.selected);
        return IconThemeData(size: 20, color: sel ? p.marca : p.tenue);
      }),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: p.superficie,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: BorderSide(color: p.borde),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: BorderSide(color: p.borde),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: BorderSide(color: p.marca, width: 1.5),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: p.marca,
        foregroundColor: Colors.white,
        minimumSize: const Size(64, 46),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: p.tinta,
        minimumSize: const Size(64, 46),
        side: BorderSide(color: p.borde),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
      ),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: p.superficieAlt,
      selectedColor: p.marcaSuave,
      side: BorderSide(color: p.borde),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
    ),
    listTileTheme: const ListTileThemeData(contentPadding: EdgeInsets.symmetric(horizontal: 16)),
  );
}

ThemeData temaClaro() => _tema(Brightness.light);
ThemeData temaOscuro() => _tema(Brightness.dark);

/// Pantallas cuyo lado corto es menor a esto se tratan como celular.
const anchoCelular = 600.0;

/// Variante compacta del tema para celulares: controles más bajos, márgenes
/// y títulos más chicos, para que entre más contenido en pantalla.
ThemeData temaCompacto(ThemeData base) {
  const tamBoton = WidgetStatePropertyAll(Size(48, 40));
  const relleno = WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 14));
  final t = base.textTheme;
  return base.copyWith(
    visualDensity: VisualDensity.compact,
    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
    textTheme: t.copyWith(
      headlineSmall: t.headlineSmall?.copyWith(fontSize: 20),
      titleLarge: t.titleLarge?.copyWith(fontSize: 18),
      titleMedium: t.titleMedium?.copyWith(fontSize: 15),
    ),
    appBarTheme: base.appBarTheme.copyWith(
      toolbarHeight: 50,
      titleSpacing: 12,
      titleTextStyle: (t.titleLarge ?? const TextStyle()).copyWith(fontSize: 17, fontWeight: FontWeight.w600, color: base.appBarTheme.foregroundColor),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: base.filledButtonTheme.style?.copyWith(minimumSize: tamBoton, padding: relleno),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: base.outlinedButtonTheme.style?.copyWith(minimumSize: tamBoton, padding: relleno),
    ),
    inputDecorationTheme: base.inputDecorationTheme.copyWith(isDense: true, contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10)),
    listTileTheme: base.listTileTheme.copyWith(dense: true, contentPadding: const EdgeInsets.symmetric(horizontal: 12)),
    chipTheme: base.chipTheme.copyWith(padding: const EdgeInsets.symmetric(horizontal: 4), labelPadding: const EdgeInsets.symmetric(horizontal: 6)),
    navigationBarTheme: base.navigationBarTheme.copyWith(height: 62),
  );
}

void avisar(BuildContext context, String mensaje, {bool error = false}) {
  final p = context.paleta;
  final m = ScaffoldMessenger.of(context);
  m.hideCurrentSnackBar();
  m.showSnackBar(
    SnackBar(
      content: Text(mensaje, style: TextStyle(color: error ? p.rojoTexto : p.verdeTexto)),
      behavior: SnackBarBehavior.floating,
      backgroundColor: error ? p.rojoFondo : p.verdeFondo,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(color: error ? p.rojoBorde : p.verdeBorde),
      ),
      duration: Duration(seconds: error ? 5 : 2),
    ),
  );
}

void avisarError(BuildContext context, Object e) => avisar(context, ErrorApi.de(e).toString(), error: true);

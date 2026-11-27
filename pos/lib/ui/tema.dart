import 'package:material_ui/material_ui.dart';

import '../datos/api.dart';

/// Verde de marca, el mismo del panel web (`--color-marca`).
const colorMarca = Color(0xFF0F8A5F);

ThemeData _tema(Brightness brillo) {
  final esquema = ColorScheme.fromSeed(seedColor: colorMarca, brightness: brillo);
  return ThemeData(
    colorScheme: esquema,
    useMaterial3: true,
    visualDensity: VisualDensity.standard,
    inputDecorationTheme: const InputDecorationTheme(border: OutlineInputBorder()),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(minimumSize: const Size(64, 52), textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
    ),
    listTileTheme: const ListTileThemeData(contentPadding: EdgeInsets.symmetric(horizontal: 16)),
  );
}

ThemeData temaClaro() => _tema(Brightness.light);
ThemeData temaOscuro() => _tema(Brightness.dark);

void avisar(BuildContext context, String mensaje, {bool error = false}) {
  final m = ScaffoldMessenger.of(context);
  m.hideCurrentSnackBar();
  m.showSnackBar(SnackBar(
    content: Text(mensaje),
    behavior: SnackBarBehavior.floating,
    backgroundColor: error ? Theme.of(context).colorScheme.error : null,
    duration: Duration(seconds: error ? 5 : 2),
  ));
}

/// Muestra un error de la API en un aviso.
void avisarError(BuildContext context, Object e) => avisar(context, ErrorApi.de(e).toString(), error: true);

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';

import 'estado/sesion.dart';
import 'ui/inicio.dart';
import 'ui/login.dart';
import 'ui/tema.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('es_PE');
  runApp(const ProviderScope(child: CulturaPos()));
}

class CulturaPos extends ConsumerWidget {
  const CulturaPos({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sesion = ref.watch(sesionProvider);
    final themeMode = ref.watch(temaProvider);
    return MaterialApp(
      title: 'Cultura Fit POS',
      debugShowCheckedModeBanner: false,
      theme: temaClaro(),
      darkTheme: temaOscuro(),
      themeMode: themeMode,
      home: switch (sesion) {
        AsyncData(value: null) => const PantallaLogin(),
        AsyncData() => const PantallaInicio(),
        AsyncError(:final error) => Scaffold(body: Center(child: Text('No se pudo abrir la base local: $error'))),
        _ => const Scaffold(body: Center(child: CircularProgressIndicator())),
      },
    );
  }
}

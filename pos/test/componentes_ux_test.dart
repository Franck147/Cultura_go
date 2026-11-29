import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:cultura_pos/ui/componentes.dart';
import 'package:cultura_pos/ui/dashboard.dart';
import 'package:cultura_pos/ui/tema.dart';

Widget _envolver(Widget hijo, {bool oscuro = false}) => MaterialApp(
      theme: temaClaro(),
      darkTheme: temaOscuro(),
      themeMode: oscuro ? ThemeMode.dark : ThemeMode.light,
      home: Scaffold(body: Padding(padding: const EdgeInsets.all(16), child: SingleChildScrollView(child: hijo))),
    );

void main() {
  group('variacionVsAyer', () {
    test('sin ventas ayer no muestra comparación', () {
      expect(variacionVsAyer(120, 0), isNull);
    });
    test('por encima de ayer sube', () {
      final v = variacionVsAyer(112, 100)!;
      expect(v.texto, '12% sobre ayer');
      expect(v.tono, TonoVariacion.sube);
    });
    test('igual que ayer es neutro', () {
      expect(variacionVsAyer(100, 100)!.texto, 'Igual que ayer');
    });
    test('por debajo de ayer es neutro porque el día no terminó', () {
      final v = variacionVsAyer(62, 100)!;
      expect(v.texto, '62% de lo vendido ayer');
      expect(v.tono, TonoVariacion.neutro);
    });
  });

  testWidgets('KPI con variación y minigráfico se dibuja en claro y oscuro', (t) async {
    for (final oscuro in [false, true]) {
      await t.pumpWidget(_envolver(
        const SizedBox(
          width: 260,
          child: KpiCultura(
            etiqueta: 'Vendido hoy',
            valor: 'S/ 4,820.00',
            icono: Icons.trending_up,
            variacion: VariacionKpi('12% sobre ayer', TonoVariacion.sube),
            serie: [100, 140, 90, 0, 160, 120, 180],
            detalle: '31 ventas',
          ),
        ),
        oscuro: oscuro,
      ));
      await t.pumpAndSettle();
      expect(find.text('12% sobre ayer'), findsOneWidget);
      expect(find.byType(MiniGrafico), findsOneWidget);
      expect(t.takeException(), isNull);
    }
  });

  testWidgets('minigráfico tolera una serie plana', (t) async {
    await t.pumpWidget(_envolver(const MiniGrafico(valores: [0, 0, 0, 0], etiqueta: 'plana')));
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
  });

  testWidgets('esqueleto de lista se dibuja y respeta reducir movimiento', (t) async {
    await t.pumpWidget(_envolver(const EsqueletoLista(filas: 4)));
    await t.pump(const Duration(milliseconds: 450));
    expect(find.byType(BloqueEsqueleto), findsNWidgets(12));
    expect(find.bySemanticsLabel('Cargando'), findsOneWidget);

    await t.pumpWidget(MediaQuery(
      data: const MediaQueryData(disableAnimations: true),
      child: _envolver(const EsqueletoLista(filas: 2)),
    ));
    await t.pump();
    expect(t.takeException(), isNull);
  });

  testWidgets('estado vacío con título muestra la acción y responde al toque', (t) async {
    var tocado = false;
    await t.pumpWidget(_envolver(EstadoVacio(
      icono: Icons.people_outline,
      titulo: 'Registra tu primer cliente',
      texto: 'Guarda sus datos para emitir comprobantes.',
      accion: FilledButton(onPressed: () => tocado = true, child: const Text('Nuevo cliente')),
    )));
    expect(find.text('Registra tu primer cliente'), findsOneWidget);
    await t.tap(find.text('Nuevo cliente'));
    expect(tocado, isTrue);
  });
}

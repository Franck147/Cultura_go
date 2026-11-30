import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:cultura_pos/nucleo/xlsx.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('letras de columna de Excel', () {
    expect(columnaExcel(0), 'A');
    expect(columnaExcel(25), 'Z');
    expect(columnaExcel(26), 'AA');
    expect(columnaExcel(27), 'AB');
  });

  test('libro con autofiltro, encabezado fijo, números y textos escapados', () {
    final bytes = crearXlsx([
      const HojaXlsx(
        nombre: 'Resumen por producto',
        columnas: [
          ColumnaXlsx('Producto', ancho: 30),
          ColumnaXlsx('Precio', formato: FormatoCelda.soles),
          ColumnaXlsx('Stock Centro', formato: FormatoCelda.cantidad),
        ],
        filas: [
          ['Whey & Co <1kg> "á"', 160, 2],
          ['Alfajor', 4.5, 17.5],
          ['Vacío', null, 0],
        ],
      ),
      const HojaXlsx(nombre: 'Detalle por sucursal', columnas: [ColumnaXlsx('Producto'), ColumnaXlsx('Sucursal')], filas: [
        ['Whey', 'Centro'],
      ]),
    ]);
    final zip = ZipDecoder().decodeBytes(bytes);
    final nombres = zip.files.map((f) => f.name).toSet();
    expect(nombres, containsAll(['[Content_Types].xml', 'xl/workbook.xml', 'xl/styles.xml', 'xl/worksheets/sheet1.xml', 'xl/worksheets/sheet2.xml']));
    final hoja = utf8.decode(zip.findFile('xl/worksheets/sheet1.xml')!.content);
    expect(hoja, contains('<autoFilter ref="A1:C4"/>'));
    expect(hoja, contains('state="frozen"'));
    expect(hoja, contains('Whey &amp; Co &lt;1kg&gt; &quot;á&quot;'));
    expect(hoja, contains('<c r="B2" s="4"><v>160</v></c>'));
    expect(hoja, isNot(contains('r="B4"')), reason: 'las celdas vacías no se escriben');
    final libro = utf8.decode(zip.findFile('xl/workbook.xml')!.content);
    expect(libro, contains('name="Detalle por sucursal"'));

    // Copia para abrirla con Excel en una revisión manual (opcional)
    final destino = Platform.environment['XLSX_PRUEBA'];
    if (destino != null && destino.isNotEmpty) File(destino).writeAsBytesSync(bytes);
  });
}

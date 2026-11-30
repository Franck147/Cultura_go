import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';

/// Generador mínimo de libros Excel (.xlsx): cada hoja lleva el encabezado
/// fijo, autofiltro en todas las columnas (para filtrar y ordenar en Excel),
/// anchos de columna y números como números. Igual al exportador de la web.

enum FormatoCelda { texto, entero, cantidad, soles }

class ColumnaXlsx {
  const ColumnaXlsx(this.titulo, {this.ancho, this.formato = FormatoCelda.texto});
  final String titulo;
  final double? ancho; // en caracteres
  final FormatoCelda formato;
}

class HojaXlsx {
  const HojaXlsx({required this.nombre, required this.columnas, required this.filas});
  final String nombre;
  final List<ColumnaXlsx> columnas;
  final List<List<Object?>> filas;
}

const _estilo = {FormatoCelda.texto: 0, FormatoCelda.entero: 2, FormatoCelda.cantidad: 3, FormatoCelda.soles: 4};

String _escapar(String s) => s
    .replaceAll(RegExp(r'[\u0000-\u0008\u000B\u000C\u000E-\u001F]'), '')
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;');

/// Letra de columna de Excel (0 → A, 26 → AA).
String columnaExcel(int i) {
  var s = '';
  for (var n = i + 1; n > 0; n = (n - 1) ~/ 26) {
    s = String.fromCharCode(65 + (n - 1) % 26) + s;
  }
  return s;
}

String _nombreHoja(String n) {
  final limpio = n.replaceAll(RegExp(r'[\\/?*\[\]:]'), ' ');
  return limpio.isEmpty ? 'Hoja' : (limpio.length > 31 ? limpio.substring(0, 31) : limpio);
}

String _xmlHoja(HojaXlsx h) {
  final ultima = columnaExcel(h.columnas.isEmpty ? 0 : h.columnas.length - 1);
  final total = h.filas.length + 1;
  final b = StringBuffer()
    ..write('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>')
    ..write('<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" '
        'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">')
    ..write('<sheetViews><sheetView workbookViewId="0"><pane ySplit="1" topLeftCell="A2" activePane="bottomLeft" state="frozen"/></sheetView></sheetViews>')
    ..write('<sheetFormatPr defaultRowHeight="15"/><cols>');
  for (var i = 0; i < h.columnas.length; i++) {
    final c = h.columnas[i];
    final ancho = c.ancho ?? (c.titulo.length + 4).clamp(10, 60).toDouble();
    b.write('<col min="${i + 1}" max="${i + 1}" width="$ancho" customWidth="1"/>');
  }
  b.write('</cols><sheetData><row r="1">');
  for (var i = 0; i < h.columnas.length; i++) {
    b.write('<c r="${columnaExcel(i)}1" t="inlineStr" s="1"><is><t>${_escapar(h.columnas[i].titulo)}</t></is></c>');
  }
  b.write('</row>');
  for (var f = 0; f < h.filas.length; f++) {
    final r = f + 2;
    b.write('<row r="$r">');
    final fila = h.filas[f];
    for (var c = 0; c < fila.length; c++) {
      final v = fila[c];
      if (v == null || (v is String && v.isEmpty)) continue;
      final ref = '${columnaExcel(c)}$r';
      final formato = c < h.columnas.length ? h.columnas[c].formato : FormatoCelda.texto;
      if (v is num && v.isFinite && formato != FormatoCelda.texto) {
        b.write('<c r="$ref" s="${_estilo[formato]}"><v>$v</v></c>');
      } else {
        b.write('<c r="$ref" t="inlineStr"><is><t xml:space="preserve">${_escapar('$v')}</t></is></c>');
      }
    }
    b.write('</row>');
  }
  b
    ..write('</sheetData>')
    ..write('<autoFilter ref="A1:$ultima$total"/>')
    ..write('</worksheet>');
  return b.toString();
}

const _estilos = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
    '<styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
    '<numFmts count="2"><numFmt numFmtId="164" formatCode="#,##0.###"/><numFmt numFmtId="165" formatCode="&quot;S/&quot; #,##0.00"/></numFmts>'
    '<fonts count="2"><font><sz val="11"/><name val="Calibri"/></font><font><b/><sz val="11"/><color rgb="FFFFFFFF"/><name val="Calibri"/></font></fonts>'
    '<fills count="3"><fill><patternFill patternType="none"/></fill><fill><patternFill patternType="gray125"/></fill>'
    '<fill><patternFill patternType="solid"><fgColor rgb="FF0F7B56"/><bgColor indexed="64"/></patternFill></fill></fills>'
    '<borders count="1"><border><left/><right/><top/><bottom/><diagonal/></border></borders>'
    '<cellStyleXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/></cellStyleXfs>'
    '<cellXfs count="5">'
    '<xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0"/>'
    '<xf numFmtId="0" fontId="1" fillId="2" borderId="0" xfId="0" applyFont="1" applyFill="1"/>'
    '<xf numFmtId="1" fontId="0" fillId="0" borderId="0" xfId="0" applyNumberFormat="1"/>'
    '<xf numFmtId="164" fontId="0" fillId="0" borderId="0" xfId="0" applyNumberFormat="1"/>'
    '<xf numFmtId="165" fontId="0" fillId="0" borderId="0" xfId="0" applyNumberFormat="1"/>'
    '</cellXfs>'
    '<cellStyles count="1"><cellStyle name="Normal" xfId="0" builtinId="0"/></cellStyles>'
    '</styleSheet>';

/// Arma el archivo .xlsx con una o más hojas.
Uint8List crearXlsx(List<HojaXlsx> hojas) {
  final nombres = [for (final h in hojas) _nombreHoja(h.nombre)];
  final archivos = <String, String>{
    '[Content_Types].xml': '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
        '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
        '<Default Extension="xml" ContentType="application/xml"/>'
        '<Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>'
        '<Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/>'
        '${[for (var i = 0; i < hojas.length; i++) '<Override PartName="/xl/worksheets/sheet${i + 1}.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>'].join()}'
        '</Types>',
    '_rels/.rels': '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
        '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/>'
        '</Relationships>',
    'xl/workbook.xml': '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">'
        '<sheets>${[for (var i = 0; i < hojas.length; i++) '<sheet name="${_escapar(nombres[i])}" sheetId="${i + 1}" r:id="rId${i + 1}"/>'].join()}</sheets>'
        '<definedNames>${[
          for (var i = 0; i < hojas.length; i++)
            '<definedName name="_xlnm._FilterDatabase" localSheetId="$i" hidden="1">'
                "'${_escapar(nombres[i].replaceAll("'", "''"))}'!\$A\$1:\$${columnaExcel(hojas[i].columnas.isEmpty ? 0 : hojas[i].columnas.length - 1)}\$${hojas[i].filas.length + 1}"
                '</definedName>',
        ].join()}</definedNames>'
        '</workbook>',
    'xl/_rels/workbook.xml.rels': '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
        '${[for (var i = 0; i < hojas.length; i++) '<Relationship Id="rId${i + 1}" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet${i + 1}.xml"/>'].join()}'
        '<Relationship Id="rId${hojas.length + 1}" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/>'
        '</Relationships>',
    'xl/styles.xml': _estilos,
    for (var i = 0; i < hojas.length; i++) 'xl/worksheets/sheet${i + 1}.xml': _xmlHoja(hojas[i]),
  };
  final zip = Archive();
  archivos.forEach((nombre, xml) => zip.addFile(ArchiveFile.bytes(nombre, utf8.encode(xml))));
  return ZipEncoder().encodeBytes(zip);
}

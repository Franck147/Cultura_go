import 'package:cultura_pos/datos/base_local.dart';
import 'package:cultura_pos/estado/ventas.dart';
import 'package:cultura_pos/nucleo/dinero.dart';
import 'package:cultura_pos/nucleo/fechas.dart';
import 'package:cultura_pos/ui/preparados.dart' show cantidadEditable;
import 'package:flutter_test/flutter_test.dart';

ItemCatalogo item(String id, {String? sku, double factor = 1, double? stock}) =>
    ItemCatalogo(varianteId: id, nombre: id, codigos: ' ', precio: 1000, skuId: sku, factor: factor, stockSku: stock, busqueda: id);

void main() {
  test('costos con hasta 6 decimales, sin pasar por céntimos', () {
    expect(Dinero.costoApi('0.0125'), '0.0125');
    expect(Dinero.costoApi('0,0125'), '0.0125');
    expect(Dinero.costoApi('12'), '12.00');
    expect(Dinero.costoApi('1.234,567'), '1234.567');
    expect(Dinero.costoApi('3.1234567'), isNull, reason: 'el contrato admite 6 decimales');
    expect(Dinero.costoApi('abc'), isNull);
  });

  test('cantidades editables de recetas sin separador de miles', () {
    expect(cantidadEditable('1500'), '1500', reason: '«1,500» se leía como 1.5 al guardar');
    expect(cantidadEditable(1500.0), '1500');
    expect(cantidadEditable('0.25'), '0.25');
    expect(cantidadEditable('2,5'), '2.5');
  });

  test('stock del carrito: variantes que comparten SKU consumen del mismo saldo', () {
    // Saldo: 100 g de whey; scoop = 30 g, pote = 100 g
    final scoop = item('scoop', sku: 'whey', factor: 30, stock: 100);
    final pote = item('pote', sku: 'whey', factor: 100, stock: 100);
    expect(limiteStockCarrito(const [], scoop, 3), isNull, reason: '90 g caben');
    expect(limiteStockCarrito(const [], scoop, 4), 3, reason: '120 g no: caben 3 scoops');
    final conScoop = [LineaCarrito(scoop, 1)];
    expect(limiteStockCarrito(conScoop, pote, 1), 0, reason: '30 g + 100 g superan el saldo');
    expect(limiteStockCarrito(const [], item('servicio'), 99), isNull, reason: 'sin SKU no se controla');
  });

  test('hora de Lima (UTC−5) sin importar la zona del equipo', () {
    final utc = DateTime.utc(2026, 12, 1, 2, 30); // 1 dic 02:30 UTC
    final lima = utc.enLima;
    expect([lima.year, lima.month, lima.day, lima.hour, lima.minute], [2026, 11, 30, 21, 30],
        reason: 'aún es 30 de noviembre en Lima');
  });
}

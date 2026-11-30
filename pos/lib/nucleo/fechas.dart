/// Fechas en hora de Lima, sin depender de la zona horaria del equipo.
///
/// Perú no usa horario de verano: la hora de Lima es siempre UTC−5. Un equipo
/// con la zona mal configurada mostraba otra hora en tickets y filtraba el día
/// equivocado en reportes (p. ej. después de las 7 p. m. ya era «mañana» en UTC).
library;

const _desfaseLima = Duration(hours: -5);

extension FechaLima on DateTime {
  /// La misma hora expresada en Lima (para mostrarla o tomar su fecha).
  DateTime get enLima => toUtc().add(_desfaseLima);
}

/// Fecha y hora actuales en Lima.
DateTime ahoraLima() => DateTime.now().enLima;

package shared

import "time"

// ZonaNegocio es la hora de Perú (UTC−5 todo el año, sin horario de verano):
// la misma regla que usa la base para fecha_negocio (America/Lima). Fija en
// lugar de time.LoadLocation para no depender de tzdata en Windows.
var ZonaNegocio = time.FixedZone("America/Lima", -5*60*60)

// FechaNegocio devuelve el día de negocio (en Lima) de un instante, como fecha
// sin hora en UTC (lo que espera una columna date).
func FechaNegocio(t time.Time) time.Time {
	y, m, d := t.In(ZonaNegocio).Date()
	return time.Date(y, m, d, 0, 0, 0, 0, time.UTC)
}

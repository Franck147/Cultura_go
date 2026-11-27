package shared

import "github.com/shopspring/decimal"

// Importes y cantidades se manejan siempre como decimales exactos, nunca float.
type Decimal = decimal.Decimal

var Cero = decimal.Zero

// RedondearMoneda redondea a 2 decimales (half-up), como exige SUNAT en totales.
func RedondearMoneda(d Decimal) Decimal { return d.Round(2) }

func DecimalDe(s string) (Decimal, error) { return decimal.NewFromString(s) }

func DecimalEntero(n int) Decimal { return decimal.NewFromInt(int64(n)) }

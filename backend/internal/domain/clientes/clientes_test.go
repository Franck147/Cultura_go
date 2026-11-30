package clientes

import (
	"testing"

	"github.com/shopspring/decimal"

	"culturafit/backend/internal/domain/shared"
)

func TestRucValido(t *testing.T) {
	validos := []string{"20100070970", "20000000001", "10462818497"}
	for _, r := range validos {
		if !RucValido(r) {
			t.Errorf("%s debería ser válido", r)
		}
	}
	invalidos := []string{"20100070971", "2010007097", "30100070970", "2010007097A", ""}
	for _, r := range invalidos {
		if RucValido(r) {
			t.Errorf("%s debería ser inválido", r)
		}
	}
}

func TestNormalizarCliente(t *testing.T) {
	c := Cliente{NombreRazonSocial: "  juan   pérez  ", NumeroDocumento: " 12345678 ", Email: " Juan@Correo.PE ",
		Direccion: " jr. las ñustas 123 ", NombreComercial: "bodega rosa", Notas: "prefiere yape"}
	if err := c.Normalizar(); err != nil {
		t.Fatal(err)
	}
	if c.TipoDocumento != DNI || c.NombreRazonSocial != "JUAN PÉREZ" || c.Direccion != "JR. LAS ÑUSTAS 123" ||
		c.NombreComercial != "BODEGA ROSA" || c.Notas != "PREFIERE YAPE" || c.Email != "juan@correo.pe" || c.FuenteDatos != "MANUAL" {
		t.Errorf("normalización: %+v", c)
	}
	sinDoc := Cliente{NombreRazonSocial: "Cliente de mostrador"}
	if err := sinDoc.Normalizar(); err != nil || sinDoc.TipoDocumento != SinDocumento {
		t.Errorf("sin documento: %+v %v", sinDoc, err)
	}

	casos := map[string]Cliente{
		"nombre corto":        {NombreRazonSocial: "J", NumeroDocumento: "12345678"},
		"DNI con 7 dígitos":   {NombreRazonSocial: "Ana", NumeroDocumento: "1234567"},
		"RUC mal verificador": {NombreRazonSocial: "Gym SAC", TipoDocumento: RUC, NumeroDocumento: "20100070971"},
		"RUC sin número":      {NombreRazonSocial: "Gym SAC", TipoDocumento: RUC},
		"correo inválido":     {NombreRazonSocial: "Ana", Email: "ana@"},
		"crédito negativo":    {NombreRazonSocial: "Ana", LimiteCredito: decimal.NewFromInt(-1)},
	}
	for nombre, c := range casos {
		if err := c.Normalizar(); shared.Como(err).Tipo != shared.TipoValidacion {
			t.Errorf("%s: se esperaba validación, se obtuvo %v", nombre, err)
		}
	}
}

func TestDocumentoValido(t *testing.T) {
	if !DocumentoValido(CarnetExtr, "001234567") || DocumentoValido(CarnetExtr, "123") || !DocumentoValido(Pasaporte, "AB12345") {
		t.Error("carnet de extranjería / pasaporte")
	}
}

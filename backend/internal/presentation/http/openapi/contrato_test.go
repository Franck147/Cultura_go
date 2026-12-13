package openapi_test

import (
	"context"
	"encoding/json"
	"os"
	"strings"
	"testing"

	"github.com/getkin/kin-openapi/openapi3"

	"culturafit/backend/internal/presentation/http/openapi"
)

const rutaContrato = "../../../../../api/openapi.yaml"

func cargarArchivo(t *testing.T) *openapi3.T {
	t.Helper()
	doc, err := openapi3.NewLoader().LoadFromFile(rutaContrato)
	if err != nil {
		t.Fatalf("no se pudo cargar %s: %v", rutaContrato, err)
	}
	return doc
}

func TestContratoEsValido(t *testing.T) {
	doc := cargarArchivo(t)
	if err := doc.Validate(context.Background()); err != nil {
		t.Fatalf("openapi.yaml inválido: %v", err)
	}
}

// Falla si alguien editó api/openapi.yaml y olvidó `go generate ./...`.
// oapi-codegen capitaliza los operationId en la copia embebida; se normalizan.
func TestCodigoGeneradoAlDia(t *testing.T) {
	embebido, err := openapi.GetSwagger()
	if err != nil {
		t.Fatal(err)
	}
	normalizar := func(doc *openapi3.T) string {
		for _, item := range doc.Paths.Map() {
			for _, op := range item.Operations() {
				op.OperationID = strings.ToLower(op.OperationID)
			}
		}
		b, _ := json.Marshal(doc)
		return string(b)
	}
	if normalizar(cargarArchivo(t)) != normalizar(embebido) {
		t.Fatal("openapi.gen.go está desactualizado: ejecute `go generate ./...`")
	}
}

// Toda operación tiene operationId y, salvo las públicas, declara x-permiso o
// es una operación de sesión/contexto que solo exige estar autenticado.
func TestOperacionesBienFormadas(t *testing.T) {
	doc := cargarArchivo(t)
	sinPermisoPermitidas := map[string]bool{
		"health": true, "login": true, "recuperarClave": true, "restablecerClave": true,
		"aceptarInvitacion": true, "refrescarToken": true, "logout": true, "obtenerPerfil": true,
		"actualizarPreferencias": true, "actualizarMisDatos": true, "cambiarPassword": true, "cambiarContexto": true,
		"cambiarCajeroPorPin": true, "obtenerEmpresa": true, "listarSucursales": true,
		"listarMetodosPago": true, "listarSeries": true, "listarUbigeos": true,
		"syncEstado": true, "syncPull": true, "syncPush": true,
		"obtenerTicketPublico": true, // enlace firmado para el cliente, sin sesión
	}
	ids := map[string]bool{}
	total := 0
	for ruta, item := range doc.Paths.Map() {
		for metodo, op := range item.Operations() {
			total++
			if op.OperationID == "" {
				t.Errorf("%s %s sin operationId", metodo, ruta)
				continue
			}
			if ids[op.OperationID] {
				t.Errorf("operationId duplicado: %s", op.OperationID)
			}
			ids[op.OperationID] = true
			if _, ok := op.Extensions["x-permiso"]; !ok && !sinPermisoPermitidas[op.OperationID] {
				t.Errorf("%s (%s %s) no declara x-permiso", op.OperationID, metodo, ruta)
			}
			if p, ok := op.Extensions["x-permiso"].(string); ok && !strings.Contains(p, ".") {
				t.Errorf("%s: x-permiso %q no tiene formato modulo.accion", op.OperationID, p)
			}
			if op.Responses.Default() == nil {
				t.Errorf("%s no declara la respuesta default (Problem)", op.OperationID)
			}
		}
	}
	t.Logf("%d operaciones verificadas", total)
}

// Los permisos que exige el contrato deben existir en el catálogo de la base.
func TestPermisosExistenEnSeed(t *testing.T) {
	seed, err := os.ReadFile("../../../../../database/seeds/001_catalogos.sql")
	if err != nil {
		t.Fatal(err)
	}
	doc := cargarArchivo(t)
	for _, item := range doc.Paths.Map() {
		for _, op := range item.Operations() {
			if p, ok := op.Extensions["x-permiso"].(string); ok && !strings.Contains(string(seed), "'"+p+"'") {
				t.Errorf("%s exige %q, que no está en seeds/001_catalogos.sql", op.OperationID, p)
			}
		}
	}
}

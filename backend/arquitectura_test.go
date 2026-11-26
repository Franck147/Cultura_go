package backend_test

import (
	"os/exec"
	"strings"
	"testing"
)

const modulo = "culturafit/backend/internal/"

// Regla de dependencias de Clean Architecture: cada capa solo importa hacia adentro.
//
//	presentation -> application -> domain <- infrastructure
//
// cmd/ es la raíz de composición y puede importar todo.
var prohibidos = map[string][]string{
	modulo + "domain":         {modulo + "application", modulo + "infrastructure", modulo + "presentation", "github.com/jackc/", "github.com/gin-gonic/"},
	modulo + "application":    {modulo + "infrastructure", modulo + "presentation", "github.com/jackc/", "github.com/gin-gonic/"},
	modulo + "infrastructure": {modulo + "presentation", "github.com/gin-gonic/"},
	modulo + "presentation":   {modulo + "infrastructure", "github.com/jackc/"},
}

func TestReglaDeDependencias(t *testing.T) {
	salida, err := exec.Command("go", "list", "-f", `{{.ImportPath}} {{join .Imports " "}}`, "./internal/...").CombinedOutput()
	if err != nil {
		t.Fatalf("go list: %v\n%s", err, salida)
	}
	revisados := 0
	for _, linea := range strings.Split(strings.TrimSpace(string(salida)), "\n") {
		campos := strings.Fields(linea)
		if len(campos) == 0 {
			continue
		}
		paquete, imports := campos[0], campos[1:]
		for capa, reglas := range prohibidos {
			if !strings.HasPrefix(paquete, capa) {
				continue
			}
			revisados++
			for _, imp := range imports {
				for _, p := range reglas {
					if strings.HasPrefix(imp, p) {
						t.Errorf("%s no puede importar %s", paquete, imp)
					}
				}
			}
		}
	}
	if revisados == 0 {
		t.Fatal("no se revisó ningún paquete")
	}
	t.Logf("%d paquetes cumplen la regla de dependencias", revisados)
}

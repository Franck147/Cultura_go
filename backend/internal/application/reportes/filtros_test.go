package reportes

import (
	"context"
	"errors"
	"testing"

	"github.com/google/uuid"

	"culturafit/backend/internal/application"
	"culturafit/backend/internal/domain/auth"
	"culturafit/backend/internal/domain/shared"
)

type empVarias struct {
	empStub
	sucursales []shared.ID
}

func (e empVarias) PorUsuarioYEmpresa(context.Context, shared.ID, shared.ID) (auth.Empleado, error) {
	return auth.Empleado{Sucursales: e.sucursales}, nil
}

func TestAcotarSucursales(t *testing.T) {
	a, b, c, ajena := uuid.New(), uuid.New(), uuid.New(), uuid.New()
	permitidas := []shared.ID{a, b, c}

	res, err := acotarSucursales(permitidas, nil)
	if err != nil || len(res) != 3 {
		t.Fatalf("sin pedido debe devolver todas las permitidas: %v %v", res, err)
	}

	res, err = acotarSucursales(permitidas, []shared.ID{c, ajena, a, c})
	if err != nil {
		t.Fatalf("error inesperado: %v", err)
	}
	if len(res) != 2 || res[0] != c || res[1] != a {
		t.Fatalf("se esperaba [c a] sin la ajena ni duplicados: %v", res)
	}

	if _, err = acotarSucursales(permitidas, []shared.ID{ajena}); err == nil {
		t.Fatal("pedir solo sedes no asignadas debe ser un error de validación")
	} else {
		var e *shared.Error
		if !errors.As(err, &e) {
			t.Fatalf("se esperaba error de dominio, llegó %T", err)
		}
	}
}

func TestPrepararAplicaFiltrosDelContexto(t *testing.T) {
	empID, usrID := uuid.New(), uuid.New()
	s1, s2, s3 := uuid.New(), uuid.New(), uuid.New()
	cat, prod := uuid.New(), uuid.New()
	svc := NuevoServicio(Dependencias{Reportes: repoDoble{}, Empleados: empVarias{sucursales: []shared.ID{s1, s2, s3}}})

	// Consolidado (sin sucursal en el actor) acotado a dos sedes, con categoría y producto
	ctx := application.ConActor(context.Background(), shared.Actor{UsuarioID: usrID, EmpresaID: empID})
	ctx = ConFiltros(ctx, FiltrosComunes{Sucursales: []shared.ID{s3, s1}, CategoriaID: &cat, ProductoID: &prod})

	f, err := svc.preparar(ctx, nil, nil, 100, nil, nil)
	if err != nil {
		t.Fatalf("preparar: %v", err)
	}
	if len(f.Sucursales) != 2 || f.Sucursales[0] != s3 || f.Sucursales[1] != s1 {
		t.Fatalf("sedes acotadas incorrectas: %v", f.Sucursales)
	}
	if f.CategoriaID == nil || *f.CategoriaID != cat || f.ProductoID == nil || *f.ProductoID != prod {
		t.Fatalf("no llegaron categoría/producto: %+v", f)
	}

	// Sin filtros en el contexto se mantiene el consolidado completo
	f, err = svc.preparar(application.ConActor(context.Background(), shared.Actor{UsuarioID: usrID, EmpresaID: empID}), nil, nil, 100, nil, nil)
	if err != nil || len(f.Sucursales) != 3 || f.CategoriaID != nil || f.ProductoID != nil {
		t.Fatalf("sin filtros: %+v %v", f, err)
	}
}

package auth

import (
	"errors"
	"testing"

	"culturafit/backend/internal/domain/shared"
)

var catalogo = []string{"ventas.crear", "ventas.ver", "roles.gestionar"}

func ptr[T any](v T) *T { return &v }

func TestAdministradorConservaTodo(t *testing.T) {
	admin := Rol{Codigo: RolAdministrador, EsSistema: true, Activo: true, Permisos: catalogo}

	if _, err := admin.Aplicar(CambiosRol{Permisos: &[]string{"ventas.ver"}}, catalogo); err == nil {
		t.Error("quitar permisos al ADMINISTRADOR debe fallar")
	}
	if _, err := admin.Aplicar(CambiosRol{Activo: ptr(false)}, catalogo); err == nil {
		t.Error("desactivar al ADMINISTRADOR debe fallar")
	}
	if _, err := admin.Aplicar(CambiosRol{Codigo: ptr("JEFE")}, catalogo); err == nil {
		t.Error("cambiar el código de un rol del sistema debe fallar")
	}
	r, err := admin.Aplicar(CambiosRol{Nombre: ptr("Dueño")}, catalogo)
	if err != nil || r.Nombre != "Dueño" {
		t.Errorf("renombrar debe funcionar: %v", err)
	}
}

func TestPermisosDesconocidos(t *testing.T) {
	r := Rol{Codigo: "VENDEDOR_JR", Activo: true}
	_, err := r.Aplicar(CambiosRol{Permisos: &[]string{"ventas.crear", "volar.alto"}}, catalogo)
	var e *shared.Error
	if !errors.As(err, &e) || e.Tipo != shared.TipoValidacion || len(e.Campos) != 1 {
		t.Fatalf("se esperaba error de validación con 1 campo, se obtuvo %v", err)
	}
	r2, err := r.Aplicar(CambiosRol{Permisos: &[]string{"ventas.ver", "ventas.crear", "ventas.ver"}}, catalogo)
	if err != nil || len(r2.Permisos) != 2 || r2.Permisos[0] != "ventas.crear" {
		t.Errorf("permisos normalizados: %v %v", r2.Permisos, err)
	}
}

func TestPuedeOperarYSucursalInicial(t *testing.T) {
	s1, s2, s3 := shared.NuevoID(), shared.NuevoID(), shared.NuevoID()
	e := Empleado{Activo: true, RolActivo: true, Sucursales: []shared.ID{s1, s2}, SucursalPredeterminadaID: &s3}
	if !e.PuedeOperar(s2) || e.PuedeOperar(s3) {
		t.Error("PuedeOperar debe usar la lista efectiva de sucursales")
	}
	if *e.SucursalInicial() != s1 {
		t.Error("si la predeterminada no está permitida, se usa la primera permitida")
	}
	e.RolActivo = false
	if e.PuedeOperar(s1) {
		t.Error("con el rol inactivo no puede operar")
	}
}

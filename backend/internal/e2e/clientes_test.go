package e2e

import (
	"context"
	"net/http"
	"testing"

	"culturafit/backend/internal/presentation/http/openapi"
)

func clienteDe(t *testing.T, r resp) openapi.Cliente {
	t.Helper()
	var c openapi.Cliente
	r.json(t, &c)
	return c
}

func TestClientes(t *testing.T) {
	admin := login(t, adminEmail, passwordDemo, nil)
	s1 := sucursalPorCodigo(t, admin.Perfil, "S01")
	ka := como(admin, s1)
	kc := como(login(t, cajeroEmail, passwordDemo, nil), s1)

	// Alta idempotente por id y por documento
	id := nuevoID()
	nuevo := map[string]any{"id": id, "tipo_documento": "1", "numero_documento": "70123456", "nombre_razon_social": "  Rosa   Quispe ",
		"telefono": "966111222", "email": "Rosa@Correo.PE"}
	r := kc.llamar(t, http.MethodPost, "/clientes", nuevo)
	esperar(t, r, http.StatusCreated)
	rosa := clienteDe(t, r)
	if rosa.NombreRazonSocial != "Rosa Quispe" || dineroDe(rosa.Email) != "rosa@correo.pe" || rosa.FuenteDatos != "MANUAL" ||
		rosa.Metricas == nil || *rosa.Metricas.Compras != 0 {
		t.Errorf("cliente creado: %+v", rosa)
	}
	esperar(t, kc.llamar(t, http.MethodPost, "/clientes", nuevo), http.StatusOK)
	nuevo["id"] = nuevoID()
	r = kc.llamar(t, http.MethodPost, "/clientes", nuevo)
	esperar(t, r, http.StatusOK)
	if clienteDe(t, r).Id.String() != id {
		t.Error("el mismo documento devuelve el cliente existente (el POS remapea su id)")
	}
	esperarError(t, kc.llamar(t, http.MethodPost, "/clientes", map[string]any{"tipo_documento": "6", "numero_documento": "20100070971",
		"nombre_razon_social": "RUC con dígito malo"}), http.StatusBadRequest, "VALIDACION")
	r = kc.llamar(t, http.MethodPost, "/clientes", map[string]any{"nombre_razon_social": "Cliente de mostrador"})
	esperar(t, r, http.StatusCreated)
	if c := clienteDe(t, r); c.TipoDocumento != "0" || c.NumeroDocumento != nil {
		t.Errorf("sin documento: %+v", c)
	}

	// Edición parcial
	esperarError(t, kc.llamar(t, http.MethodPatch, "/clientes/"+id, map[string]any{"telefono": "900000000"}), http.StatusForbidden, "SIN_PERMISO")
	r = ka.llamar(t, http.MethodPatch, "/clientes/"+id, map[string]any{"telefono": "955444333", "limite_credito": "300.00", "notas": "Prefiere Yape"})
	esperar(t, r, http.StatusOK)
	if c := clienteDe(t, r); c.NombreRazonSocial != "Rosa Quispe" || dineroDe(c.Telefono) != "955444333" || dineroDe(c.LimiteCredito) != "300.00" {
		t.Errorf("edición parcial: %+v", c)
	}
	esperarError(t, ka.llamar(t, http.MethodPatch, "/clientes/"+id, map[string]any{"numero_documento": "12345678"}), http.StatusConflict, "DUPLICADO")
	esperarError(t, ka.llamar(t, http.MethodGet, "/clientes/"+nuevoID(), nil), http.StatusNotFound, "NO_ENCONTRADO")

	// Listado, búsqueda sin tildes, filtros y paginación
	var pag openapi.PaginaClientes
	kc.llamar(t, http.MethodGet, "/clientes?q=quispe", nil).json(t, &pag)
	if len(pag.Data) != 1 || pag.Data[0].Id.String() != id {
		t.Errorf("búsqueda por nombre: %+v", pag.Data)
	}
	var porDoc openapi.PaginaClientes
	kc.llamar(t, http.MethodGet, "/clientes?q=70123456&activo=true", nil).json(t, &porDoc)
	if len(porDoc.Data) != 1 {
		t.Errorf("búsqueda por documento: %+v", porDoc.Data)
	}
	var deudores openapi.PaginaClientes
	kc.llamar(t, http.MethodGet, "/clientes?con_deuda=true", nil).json(t, &deudores)
	for _, c := range deudores.Data {
		if c.Metricas == nil || dineroDe(c.Metricas.Deuda) == "0.00" {
			t.Errorf("con_deuda devolvió un cliente sin deuda: %+v", c)
		}
	}
	vistos := map[string]bool{}
	cursor := ""
	for i := 0; i < 20; i++ {
		var p openapi.PaginaClientes
		ruta := "/clientes?limit=1"
		if cursor != "" {
			ruta += "&cursor=" + cursor
		}
		kc.llamar(t, http.MethodGet, ruta, nil).json(t, &p)
		for _, c := range p.Data {
			if vistos[c.Id.String()] {
				t.Errorf("cliente repetido entre páginas: %s", c.NombreRazonSocial)
			}
			vistos[c.Id.String()] = true
		}
		if p.NextCursor == nil {
			break
		}
		cursor = *p.NextCursor
	}
	if len(vistos) < 3 {
		t.Errorf("paginación de clientes: %d", len(vistos))
	}

	r = kc.llamar(t, http.MethodGet, "/clientes/kpis", nil)
	esperar(t, r, http.StatusOK)
	var kpis openapi.ClientesKpis
	r.json(t, &kpis)
	if kpis.Total < 3 || kpis.NuevosMes < 2 {
		t.Errorf("KPIs de clientes: %+v", kpis)
	}

	// Consulta DNI/RUC: sin proveedor responde la caché o 503
	esperarError(t, kc.llamar(t, http.MethodGet, "/consultas/documento/DNI/44556677", nil), http.StatusServiceUnavailable, "SERVICIO_EXTERNO")
	esperarError(t, kc.llamar(t, http.MethodGet, "/consultas/documento/RUC/20100070971", nil), http.StatusBadRequest, "VALIDACION")
	if _, err := bd.Exec(context.Background(),
		`INSERT INTO consultas_documentos (tipo_documento, numero, nombre_razon_social, proveedor, respuesta)
		 VALUES ('1', '44556677', 'PEREZ LOPEZ, ANA', 'prueba',
		         '{"normalizada": {"NombreRazonSocial": "PEREZ LOPEZ, ANA", "Nombres": "ANA", "ApellidoPaterno": "PEREZ",
		                           "ApellidoMaterno": "LOPEZ", "Fuente": "RENIEC"}}')`); err != nil {
		t.Fatal(err)
	}
	r = kc.llamar(t, http.MethodGet, "/consultas/documento/DNI/44556677", nil)
	esperar(t, r, http.StatusOK)
	var consulta openapi.ConsultaDocumento
	r.json(t, &consulta)
	if !consulta.DesdeCache || consulta.NombreRazonSocial != "PEREZ LOPEZ, ANA" || dineroDe(consulta.Nombres) != "ANA" || consulta.Fuente != "RENIEC" {
		t.Errorf("consulta desde caché: %+v", consulta)
	}
}

// El dashboard cuadra con el resumen de ventas del mismo día y sucursal.
func TestDashboard(t *testing.T) {
	admin := login(t, adminEmail, passwordDemo, nil)
	ka := como(admin, sucursalPorCodigo(t, admin.Perfil, "S01"))

	r := ka.llamar(t, http.MethodGet, "/dashboard", nil)
	esperar(t, r, http.StatusOK)
	var d openapi.Dashboard
	r.json(t, &d)
	var res openapi.VentasResumen
	ka.llamar(t, http.MethodGet, "/ventas/resumen", nil).json(t, &res)
	if d.TotalVendido != res.Ingresos || d.CantidadVentas != res.CantidadVentas {
		t.Errorf("dashboard (%s, %d) ≠ resumen (%s, %d)", d.TotalVendido, d.CantidadVentas, res.Ingresos, res.CantidadVentas)
	}
	if len(d.Tendencia) != 7 || d.Tendencia[6].Fecha.Format("2006-01-02") != hoy() || d.Tendencia[6].Total != d.TotalVendido {
		t.Errorf("tendencia de 7 días terminando hoy: %+v", d.Tendencia)
	}
	if d.Fecha.Format("2006-01-02") != hoy() || d.ClientesNuevos < 1 {
		t.Errorf("fecha y clientes nuevos: %s %d", d.Fecha, d.ClientesNuevos)
	}

	r = ka.llamar(t, http.MethodGet, "/dashboard?fecha="+hoyMas(-40), nil)
	esperar(t, r, http.StatusOK)
	var antes openapi.Dashboard
	r.json(t, &antes)
	if antes.TotalVendido != "0.00" || antes.CantidadVentas != 0 || antes.Jornada != nil || len(antes.TopProductos) != 0 {
		t.Errorf("un día sin operación: %+v", antes)
	}
	esperar(t, como(login(t, cajeroEmail, passwordDemo, nil), ka.sucursal).llamar(t, http.MethodGet, "/dashboard", nil), http.StatusOK)
}

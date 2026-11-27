package e2e

import (
	"bytes"
	"image"
	"image/color"
	"image/png"
	"io"
	"mime/multipart"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"

	"golang.org/x/image/webp"

	"culturafit/backend/internal/presentation/http/openapi"
)

func crearPNGPrueba(ancho, alto int) []byte {
	img := image.NewRGBA(image.Rect(0, 0, ancho, alto))
	for y := 0; y < alto; y++ {
		for x := 0; x < ancho; x++ {
			img.Set(x, y, color.RGBA{R: 15, G: 138, B: 95, A: 255})
		}
	}
	var buf bytes.Buffer
	_ = png.Encode(&buf, img)
	return buf.Bytes()
}

func subirMultipart(t *testing.T, k cliente, ruta, nombreArchivo string, contenido []byte, extras map[string]string) resp {
	t.Helper()
	var body bytes.Buffer
	mw := multipart.NewWriter(&body)
	part, err := mw.CreateFormFile("archivo", nombreArchivo)
	if err != nil {
		t.Fatal(err)
	}
	if _, err := part.Write(contenido); err != nil {
		t.Fatal(err)
	}
	for clave, val := range extras {
		_ = mw.WriteField(clave, val)
	}
	_ = mw.Close()

	datos := body.Bytes()
	req, err := http.NewRequest(http.MethodPost, servidor.URL+"/api/v1"+ruta, bytes.NewReader(datos))
	if err != nil {
		t.Fatal(err)
	}
	req.Header.Set("Content-Type", mw.FormDataContentType())
	if k.token != "" {
		req.Header.Set("Authorization", "Bearer "+k.token)
	}
	if k.sucursal != "" {
		req.Header.Set("X-Sucursal-Id", k.sucursal)
	}
	res, err := http.DefaultClient.Do(req)
	if err != nil {
		t.Fatal(err)
	}
	defer res.Body.Close()
	raw, _ := io.ReadAll(res.Body)
	if !strings.Contains(ruta, "/logo") || res.StatusCode != http.StatusNotFound {
		validarContrato(t, req, datos, res, raw)
	}
	return resp{status: res.StatusCode, cuerpo: raw}
}

func TestConfiguracionYSubidaImagenes(t *testing.T) {
	admin := login(t, adminEmail, passwordDemo, nil)
	cajero := login(t, cajeroEmail, passwordDemo, nil)
	s1 := sucursalPorCodigo(t, admin.Perfil, "S01")
	ka := como(admin, s1)
	kc := como(cajero, s1)

	// 1. Ubigeos y Suscripción
	var ubs struct{ Data []openapi.Ubigeo }
	ka.llamar(t, http.MethodGet, "/ubigeos?q=huamanga", nil).json(t, &ubs)
	if len(ubs.Data) == 0 || ubs.Data[0].Codigo != "050101" {
		t.Fatalf("ubigeos inesperados: %+v", ubs.Data)
	}
	esperarError(t, kc.llamar(t, http.MethodGet, "/suscripcion", nil), http.StatusForbidden, "SIN_PERMISO")
	var sub openapi.Suscripcion
	ka.llamar(t, http.MethodGet, "/suscripcion", nil).json(t, &sub)
	if sub.Plan.Codigo != "EMPRESARIAL" || sub.Uso.Sucursales < 3 || sub.Uso.Productos == 0 {
		t.Fatalf("suscripcion inesperada: %+v", sub)
	}

	// 2. Empresa, logo WebP y configuración operativa
	esperarError(t, kc.llamar(t, http.MethodPatch, "/empresa", map[string]any{"rubro": "Otro"}), http.StatusForbidden, "SIN_PERMISO")
	esperarError(t, ka.llamar(t, http.MethodPatch, "/empresa", map[string]any{"ruc": "12345678901"}), http.StatusBadRequest, "VALIDACION")
	r := ka.llamar(t, http.MethodPatch, "/empresa", map[string]any{"rubro": "Suplementos & Fitness", "ubigeo": "050101"})
	esperar(t, r, http.StatusOK)
	var emp openapi.Empresa
	r.json(t, &emp)
	if dineroDe(emp.Rubro) != "Suplementos & Fitness" || dineroDe(emp.Ubigeo) != "050101" {
		t.Errorf("empresa actualizada: %+v", emp)
	}

	r = subirMultipart(t, ka, "/empresa/logo", "logo.png", crearPNGPrueba(600, 300), nil)
	esperar(t, r, http.StatusOK)
	r.json(t, &emp)
	if emp.LogoUrl == nil || !strings.HasPrefix(*emp.LogoUrl, "/uploads/empresas/") {
		t.Fatalf("logo_url inesperado: %v", emp.LogoUrl)
	}
	getLogo, err := http.Get(servidor.URL + *emp.LogoUrl)
	if err != nil || getLogo.StatusCode != http.StatusOK {
		t.Fatalf("GET logo falló: %v", err)
	}
	cfgLogo, err := webp.DecodeConfig(getLogo.Body)
	_ = getLogo.Body.Close()
	if err != nil || cfgLogo.Width != 500 || cfgLogo.Height != 250 {
		t.Fatalf("logo debe ser .webp 500x250: err=%v cfg=%+v", err, cfgLogo)
	}

	r = ka.llamar(t, http.MethodPatch, "/empresa/configuracion", map[string]any{"usar_nombre_corto": true, "ticket_nota_pie": "¡Gracias!"})
	esperar(t, r, http.StatusOK)
	var cfg openapi.Configuracion
	r.json(t, &cfg)
	if !cfg.UsarNombreCorto || dineroDe(cfg.TicketNotaPie) != "¡Gracias!" {
		t.Errorf("configuración: %+v", cfg)
	}
	esperar(t, ka.llamar(t, http.MethodPatch, "/empresa/configuracion", map[string]any{"usar_nombre_corto": false}), http.StatusOK)

	// 3. Integraciones cifradas + Decolecta mockeado
	decolectaMock := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, req *http.Request) {
		if req.Header.Get("Authorization") != "Bearer tok-secreto-dni" {
			w.WriteHeader(http.StatusUnauthorized)
			return
		}
		_, _ = w.Write([]byte(`{"nombres":"CARLOS","apellidoPaterno":"MENDOZA","apellidoMaterno":"QUISPE"}`))
	}))
	defer decolectaMock.Close()

	r = ka.llamar(t, http.MethodPut, "/empresa/integraciones/CONSULTA_DNI", map[string]any{
		"activo": true, "configuracion": map[string]any{"url": decolectaMock.URL}, "credenciales": map[string]string{"token": "tok-secreto-dni"},
	})
	esperar(t, r, http.StatusOK)
	var integ openapi.Integracion
	r.json(t, &integ)
	if !integ.Activo || !integ.Configurado || strings.Contains(string(r.cuerpo), "tok-secreto-dni") {
		t.Fatalf("integración no debe exponer credenciales: %s", r.cuerpo)
	}
	r = ka.llamar(t, http.MethodGet, "/consultas/dni/44889900", nil)
	esperar(t, r, http.StatusOK)
	var cons openapi.ConsultaDocumento
	r.json(t, &cons)
	if cons.NombreRazonSocial != "MENDOZA QUISPE CARLOS" || cons.DesdeCache {
		t.Errorf("consulta DNI vía Decolecta: %+v", cons)
	}
	esperar(t, ka.llamar(t, http.MethodPut, "/empresa/integraciones/CONSULTA_DNI", map[string]any{"activo": false}), http.StatusOK)

	// 4. Cuentas de cobro
	esperarError(t, ka.llamar(t, http.MethodPost, "/cuentas-cobro", map[string]any{
		"tipo": "BANCARIA", "entidad": "BCP", "titular": "Cultura Fit",
	}), http.StatusBadRequest, "VALIDACION")
	r = ka.llamar(t, http.MethodPost, "/cuentas-cobro", map[string]any{
		"tipo": "BANCARIA", "entidad": "BBVA", "titular": "Cultura Fit SAC", "numero_cuenta": "0011-0123-0100001234",
	})
	esperar(t, r, http.StatusCreated)
	var cuenta openapi.CuentaCobro
	r.json(t, &cuenta)
	esperar(t, ka.llamar(t, http.MethodPatch, "/cuentas-cobro/"+cuenta.Id.String(), map[string]any{"titular": "Cultura Fit S.A.C."}), http.StatusOK)
	var cuentas struct{ Data []openapi.CuentaCobro }
	ka.llamar(t, http.MethodGet, "/cuentas-cobro", nil).json(t, &cuentas)
	if len(cuentas.Data) < 2 {
		t.Errorf("se esperaban al menos 2 cuentas: %+v", cuentas.Data)
	}
	esperar(t, ka.llamar(t, http.MethodDelete, "/cuentas-cobro/"+cuenta.Id.String(), nil), http.StatusNoContent)

	// 5. Sucursales y métodos por sucursal (deja S04 inactiva al final)
	esperarError(t, ka.llamar(t, http.MethodPatch, "/sucursales/"+s1, map[string]any{"activo": false}), http.StatusUnprocessableEntity, "CF004")
	r = ka.llamar(t, http.MethodPost, "/sucursales", map[string]any{"codigo": "S04", "nombre": "Sucursal 4 Temporal", "ubigeo": "050101"})
	esperar(t, r, http.StatusCreated)
	var s4 openapi.Sucursal
	r.json(t, &s4)
	var todasSuc struct{ Data []openapi.Sucursal }
	ka.llamar(t, http.MethodGet, "/sucursales?todas=true", nil).json(t, &todasSuc)
	if len(todasSuc.Data) < 4 {
		t.Errorf("debe listar S04: %+v", todasSuc.Data)
	}
	var seriesS4 struct{ Data []openapi.Serie }
	como(admin, s4.Id.String()).llamar(t, http.MethodGet, "/series", nil).json(t, &seriesS4)
	if len(seriesS4.Data) == 0 {
		t.Errorf("la nueva sucursal debe nacer con su serie")
	}
	esperar(t, ka.llamar(t, http.MethodPatch, "/sucursales/"+s4.Id.String(), map[string]any{"activo": false}), http.StatusOK)

	// 6. Métodos de pago, series, dispositivos e impresoras
	r = ka.llamar(t, http.MethodPost, "/metodos-pago", map[string]any{
		"codigo": "IZIPAY_TEST", "nombre": "Izipay QR", "tipo": "BILLETERA", "requiere_referencia": true,
	})
	esperar(t, r, http.StatusCreated)
	var mp openapi.MetodoPago
	r.json(t, &mp)
	esperar(t, ka.llamar(t, http.MethodPatch, "/metodos-pago/"+mp.Id.String(), map[string]any{"activo": false}), http.StatusOK)

	var efectivoID string
	var mps struct{ Data []openapi.MetodoPago }
	ka.llamar(t, http.MethodGet, "/sucursales/"+s1+"/metodos-pago", nil).json(t, &mps)
	for _, x := range mps.Data {
		if x.Codigo == "EFECTIVO" {
			efectivoID = x.Id.String()
		}
	}
	esperarError(t, ka.llamar(t, http.MethodPatch, "/metodos-pago/"+efectivoID, map[string]any{"activo": false}), http.StatusUnprocessableEntity, "CF004")

	r = ka.llamar(t, http.MethodPost, "/series", map[string]any{"serie": "T099"})
	esperar(t, r, http.StatusCreated)
	var serieT99 openapi.Serie
	r.json(t, &serieT99)
	esperar(t, ka.llamar(t, http.MethodPatch, "/series/"+serieT99.Id.String(), map[string]any{"activo": false}), http.StatusOK)

	r = ka.llamar(t, http.MethodPost, "/dispositivos", map[string]any{
		"identificador": "win-pos-cfg-001", "nombre": "PC Caja Config", "plataforma": "WINDOWS",
	})
	esperar(t, r, http.StatusOK)
	var disp openapi.Dispositivo
	r.json(t, &disp)
	var disps struct{ Data []openapi.DispositivoDetalle }
	ka.llamar(t, http.MethodGet, "/dispositivos", nil).json(t, &disps)
	if len(disps.Data) == 0 {
		t.Fatal("debe listar dispositivos")
	}
	esperar(t, ka.llamar(t, http.MethodPatch, "/dispositivos/"+disp.Id.String(), map[string]any{"nombre": "PC Config 1"}), http.StatusOK)

	r = ka.llamar(t, http.MethodPost, "/impresoras", map[string]any{
		"dispositivo_id": disp.Id, "nombre": "Térmica 1", "tipo_conexion": "USB", "direccion": "USB001", "es_predeterminada": true,
	})
	esperar(t, r, http.StatusCreated)
	var imp1 openapi.Impresora
	r.json(t, &imp1)
	r = ka.llamar(t, http.MethodPost, "/impresoras", map[string]any{
		"dispositivo_id": disp.Id, "nombre": "Térmica 2", "tipo_conexion": "RED", "direccion": "192.168.1.50:9100", "es_predeterminada": true,
	})
	esperar(t, r, http.StatusCreated)
	var imp2 openapi.Impresora
	r.json(t, &imp2)
	esperar(t, ka.llamar(t, http.MethodDelete, "/impresoras/"+imp1.Id.String(), nil), http.StatusNoContent)
	esperar(t, ka.llamar(t, http.MethodDelete, "/impresoras/"+imp2.Id.String(), nil), http.StatusNoContent)
	esperar(t, ka.llamar(t, http.MethodPatch, "/dispositivos/"+disp.Id.String(), map[string]any{"activo": false}), http.StatusOK)

	// 7. Subida de imagen de producto (.webp <= 500x500) y eliminación
	var prods openapi.PaginaProductos
	ka.llamar(t, http.MethodGet, "/productos?limit=1", nil).json(t, &prods)
	prodID := prods.Data[0].Id.String()
	r = subirMultipart(t, ka, "/productos/"+prodID+"/imagenes", "suplemento.png", crearPNGPrueba(800, 400), map[string]string{"orden": "1"})
	esperar(t, r, http.StatusCreated)
	var img openapi.Imagen
	r.json(t, &img)
	if img.Origen != "LOCAL" || !strings.HasPrefix(img.Url, "/uploads/productos/") {
		t.Fatalf("imagen subida inesperada: %+v", img)
	}
	getImg, err := http.Get(servidor.URL + img.Url)
	if err != nil || getImg.StatusCode != http.StatusOK {
		t.Fatalf("GET imagen producto falló: %v", err)
	}
	cfgImg, err := webp.DecodeConfig(getImg.Body)
	_ = getImg.Body.Close()
	if err != nil || cfgImg.Width != 500 || cfgImg.Height != 250 {
		t.Fatalf("imagen producto debe ser .webp 500x250: err=%v cfg=%+v", err, cfgImg)
	}
	esperar(t, ka.llamar(t, http.MethodDelete, "/productos/"+prodID+"/imagenes/"+img.Id.String(), nil), http.StatusNoContent)
}

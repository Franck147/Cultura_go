package ventas

import (
	"context"
	"crypto/hmac"
	"crypto/sha256"
	"encoding/base64"
	"errors"

	"github.com/google/uuid"

	"culturafit/backend/internal/application/contexto"
	"culturafit/backend/internal/domain/shared"
	domain "culturafit/backend/internal/domain/ventas"
)

// El enlace público del ticket (/t/{token}) lo abre el cliente desde WhatsApp
// sin iniciar sesión. El token lleva la empresa y la venta firmadas con HMAC,
// así nadie puede adivinar ni recorrer tickets de otros.
const largoFirmaTicket = 12

var errTicketInvalido = shared.NoEncontrado("El enlace del ticket no es válido")

func (s *Servicio) claveTicket() []byte {
	m := hmac.New(sha256.New, s.d.SecretoTicket)
	m.Write([]byte("ticket-publico-v1"))
	return m.Sum(nil)
}

func (s *Servicio) firmarTicket(empresaID, ventaID shared.ID) string {
	datos := append(append([]byte{}, empresaID[:]...), ventaID[:]...)
	m := hmac.New(sha256.New, s.claveTicket())
	m.Write(datos)
	return base64.RawURLEncoding.EncodeToString(append(datos, m.Sum(nil)[:largoFirmaTicket]...))
}

func (s *Servicio) leerTicket(token string) (empresaID, ventaID shared.ID, err error) {
	b, err := base64.RawURLEncoding.DecodeString(token)
	if err != nil || len(b) != 32+largoFirmaTicket {
		return uuid.Nil, uuid.Nil, errTicketInvalido
	}
	m := hmac.New(sha256.New, s.claveTicket())
	m.Write(b[:32])
	if !hmac.Equal(m.Sum(nil)[:largoFirmaTicket], b[32:]) {
		return uuid.Nil, uuid.Nil, errTicketInvalido
	}
	copy(empresaID[:], b[:16])
	copy(ventaID[:], b[16:32])
	return empresaID, ventaID, nil
}

// EnlacePublico devuelve el token del ticket de una venta que el usuario puede ver.
func (s *Servicio) EnlacePublico(ctx context.Context, id shared.ID) (string, error) {
	if len(s.d.SecretoTicket) == 0 {
		return "", errors.New("secreto de tickets no configurado")
	}
	v, err := s.Obtener(ctx, id)
	if err != nil {
		return "", err
	}
	return s.firmarTicket(v.EmpresaID, v.ID), nil
}

// TicketPublico resuelve un enlace firmado: no requiere sesión.
func (s *Servicio) TicketPublico(ctx context.Context, token string) (domain.Venta, contexto.Empresa, error) {
	if len(s.d.SecretoTicket) == 0 {
		return domain.Venta{}, contexto.Empresa{}, errTicketInvalido
	}
	empresaID, ventaID, err := s.leerTicket(token)
	if err != nil {
		return domain.Venta{}, contexto.Empresa{}, err
	}
	v, err := s.d.Ventas.PorID(ctx, empresaID, ventaID)
	if err != nil {
		return domain.Venta{}, contexto.Empresa{}, errTicketInvalido
	}
	e, err := s.d.Contexto.Empresa(ctx, empresaID)
	if err != nil {
		return domain.Venta{}, contexto.Empresa{}, err
	}
	return v, e, nil
}

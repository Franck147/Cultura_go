package correo

import (
	"context"
	"crypto/tls"
	"fmt"
	"log/slog"
	"net"
	"net/smtp"
	"strings"
)

type Emisor interface {
	Enviar(ctx context.Context, para, asunto, cuerpoTexto string) error
}

type SMTP struct {
	Host   string
	Puerto int
	Usuario string
	Pass   string
	Desde  string
	Logger *slog.Logger
}

func NuevoSMTP(host string, puerto int, usuario, pass, desde string, logger *slog.Logger) *SMTP {
	if puerto <= 0 {
		puerto = 587
	}
	return &SMTP{
		Host:    strings.TrimSpace(host),
		Puerto:  puerto,
		Usuario: strings.TrimSpace(usuario),
		Pass:    pass,
		Desde:   strings.TrimSpace(desde),
		Logger:  logger,
	}
}

func (s *SMTP) Configurado() bool { return s.Host != "" && s.Desde != "" }

func (s *SMTP) Enviar(_ context.Context, para, asunto, cuerpoTexto string) error {
	if !s.Configurado() {
		if s.Logger != nil {
			s.Logger.Info("correo simulado (SMTP no configurado)", "para", para, "asunto", asunto)
		}
		return nil
	}
	dir := fmt.Sprintf("%s:%d", s.Host, s.Puerto)
	msg := strings.Join([]string{
		"From: " + s.Desde,
		"To: " + para,
		"Subject: " + asunto,
		"MIME-Version: 1.0",
		"Content-Type: text/plain; charset=UTF-8",
		"",
		cuerpoTexto,
	}, "\r\n")

	var auth smtp.Auth
	if s.Usuario != "" {
		auth = smtp.PlainAuth("", s.Usuario, s.Pass, s.Host)
	}
	if s.Puerto == 465 {
		conn, err := tls.Dial("tcp", dir, &tls.Config{ServerName: s.Host, MinVersion: tls.VersionTLS12})
		if err != nil {
			return err
		}
		defer conn.Close()
		c, err := smtp.NewClient(conn, s.Host)
		if err != nil {
			return err
		}
		defer c.Close()
		if auth != nil {
			if err := c.Auth(auth); err != nil {
				return err
			}
		}
		if err := c.Mail(s.Desde); err != nil {
			return err
		}
		if err := c.Rcpt(para); err != nil {
			return err
		}
		w, err := c.Data()
		if err != nil {
			return err
		}
		if _, err := w.Write([]byte(msg)); err != nil {
			return err
		}
		return w.Close()
	}

	hostPort := net.JoinHostPort(s.Host, fmt.Sprintf("%d", s.Puerto))
	return smtp.SendMail(hostPort, auth, s.Desde, []string{para}, []byte(msg))
}

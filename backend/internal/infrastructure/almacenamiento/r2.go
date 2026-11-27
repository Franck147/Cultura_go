package almacenamiento

import (
	"bytes"
	"context"
	"crypto/hmac"
	"crypto/sha256"
	"encoding/hex"
	"fmt"
	"io"
	"net/http"
	"net/url"
	"path"
	"strings"
	"time"
)

type CredencialesR2 struct {
	Endpoint        string
	Bucket          string
	AccessKeyID     string
	SecretAccessKey string
	PublicURL       string
}

func (c CredencialesR2) Valido() bool {
	return c.Endpoint != "" && c.Bucket != "" && c.AccessKeyID != "" && c.SecretAccessKey != ""
}

type ClienteR2 struct {
	HTTP *http.Client
}

func (c *ClienteR2) Guardar(ctx context.Context, cfg CredencialesR2, key string, datos []byte) (string, error) {
	if _, err := c.enviar(ctx, cfg, http.MethodPut, key, datos); err != nil {
		return "", err
	}
	limpia := strings.TrimLeft(key, "/")
	if base := strings.TrimRight(cfg.PublicURL, "/"); base != "" {
		return base + "/" + limpia, nil
	}
	return strings.TrimRight(cfg.Endpoint, "/") + "/" + cfg.Bucket + "/" + limpia, nil
}

func (c *ClienteR2) Eliminar(ctx context.Context, cfg CredencialesR2, key string) error {
	_, err := c.enviar(ctx, cfg, http.MethodDelete, key, nil)
	return err
}

func (c *ClienteR2) enviar(ctx context.Context, cfg CredencialesR2, metodo, key string, datos []byte) (int, error) {
	u, err := url.Parse(strings.TrimRight(cfg.Endpoint, "/"))
	if err != nil {
		return 0, fmt.Errorf("endpoint R2 inválido: %w", err)
	}
	limpia := strings.TrimLeft(key, "/")
	u.Path = path.Join(u.Path, cfg.Bucket, limpia)

	var body io.Reader
	if datos != nil {
		body = bytes.NewReader(datos)
	}
	req, err := http.NewRequestWithContext(ctx, metodo, u.String(), body)
	if err != nil {
		return 0, err
	}
	if metodo == http.MethodPut {
		req.Header.Set("Content-Type", "image/webp")
	}

	ahora := time.Now().UTC()
	amzDate := ahora.Format("20060102T150405Z")
	fechaCorta := ahora.Format("20060102")
	payloadHash := hashSHA256Hex(datos)

	req.Header.Set("Host", u.Host)
	req.Header.Set("X-Amz-Content-Sha256", payloadHash)
	req.Header.Set("X-Amz-Date", amzDate)

	canonicalHeaders := fmt.Sprintf("host:%s\nx-amz-content-sha256:%s\nx-amz-date:%s\n", u.Host, payloadHash, amzDate)
	signedHeaders := "host;x-amz-content-sha256;x-amz-date"
	canonicalRequest := strings.Join([]string{
		metodo,
		u.EscapedPath(),
		u.RawQuery,
		canonicalHeaders,
		signedHeaders,
		payloadHash,
	}, "\n")

	scope := fechaCorta + "/auto/s3/aws4_request"
	stringToSign := strings.Join([]string{
		"AWS4-HMAC-SHA256",
		amzDate,
		scope,
		hashSHA256Hex([]byte(canonicalRequest)),
	}, "\n")

	signingKey := hmacSHA256(
		hmacSHA256(
			hmacSHA256(
				hmacSHA256([]byte("AWS4"+cfg.SecretAccessKey), fechaCorta),
				"auto",
			),
			"s3",
		),
		"aws4_request",
	)
	firma := hex.EncodeToString(hmacSHA256(signingKey, stringToSign))
	auth := fmt.Sprintf("AWS4-HMAC-SHA256 Credential=%s/%s, SignedHeaders=%s, Signature=%s",
		cfg.AccessKeyID, scope, signedHeaders, firma)
	req.Header.Set("Authorization", auth)

	hc := c.HTTP
	if hc == nil {
		hc = &http.Client{Timeout: 15 * time.Second}
	}
	resp, err := hc.Do(req)
	if err != nil {
		return 0, err
	}
	defer resp.Body.Close()
	if resp.StatusCode < 200 || resp.StatusCode >= 300 {
		b, _ := io.ReadAll(io.LimitReader(resp.Body, 4096))
		return resp.StatusCode, fmt.Errorf("R2 HTTP %d: %s", resp.StatusCode, strings.TrimSpace(string(b)))
	}
	return resp.StatusCode, nil
}

func hashSHA256Hex(b []byte) string {
	s := sha256.Sum256(b)
	return hex.EncodeToString(s[:])
}

func hmacSHA256(clave []byte, dato string) []byte {
	m := hmac.New(sha256.New, clave)
	_, _ = m.Write([]byte(dato))
	return m.Sum(nil)
}

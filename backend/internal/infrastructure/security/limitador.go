package security

import (
	"sync"
	"time"
)

// Limitador cuenta intentos fallidos por clave (correo, IP, dispositivo+empleado)
// en memoria. Tras `maximo` fallos dentro de `ventana`, bloquea la clave hasta
// que la ventana expire. Suficiente para una sola instancia de la API; con
// varias réplicas habría que moverlo a Redis o a la base.
type Limitador struct {
	mu      sync.Mutex
	maximo  int
	ventana time.Duration
	ahora   func() time.Time
	claves  map[string]*registro
}

type registro struct {
	fallos int
	desde  time.Time
}

func NuevoLimitador(maximo int, ventana time.Duration) *Limitador {
	return &Limitador{maximo: maximo, ventana: ventana, ahora: time.Now, claves: map[string]*registro{}}
}

func (l *Limitador) Permitido(clave string) bool {
	l.mu.Lock()
	defer l.mu.Unlock()
	r := l.vigente(clave)
	return r == nil || r.fallos < l.maximo
}

func (l *Limitador) RegistrarFallo(clave string) {
	l.mu.Lock()
	defer l.mu.Unlock()
	r := l.vigente(clave)
	if r == nil {
		r = &registro{desde: l.ahora()}
		l.claves[clave] = r
	}
	r.fallos++
	if len(l.claves) > 10_000 {
		l.purgar()
	}
}

func (l *Limitador) Reiniciar(clave string) {
	l.mu.Lock()
	defer l.mu.Unlock()
	delete(l.claves, clave)
}

func (l *Limitador) vigente(clave string) *registro {
	r, ok := l.claves[clave]
	if !ok {
		return nil
	}
	if l.ahora().Sub(r.desde) > l.ventana {
		delete(l.claves, clave)
		return nil
	}
	return r
}

func (l *Limitador) purgar() {
	for k, r := range l.claves {
		if l.ahora().Sub(r.desde) > l.ventana {
			delete(l.claves, k)
		}
	}
}

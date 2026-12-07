FROM golang:1.27-alpine AS builder

ENV GOTOOLCHAIN=auto CGO_ENABLED=0
WORKDIR /src/backend

COPY backend/go.mod backend/go.sum ./
RUN go mod download

COPY backend/ ./
RUN go build -ldflags="-s -w" -o /out/api ./cmd/api \
 && go build -ldflags="-s -w" -o /out/migrate ./cmd/migrate \
 && go build -ldflags="-s -w" -o /out/crear-admin ./cmd/crear-admin

FROM alpine:3.21

RUN apk add --no-cache ca-certificates tzdata wget \
 && addgroup -S appgroup \
 && adduser -S appuser -G appgroup

WORKDIR /app

COPY --from=builder /out/api /app/api
COPY --from=builder /out/migrate /app/migrate
COPY --from=builder /out/crear-admin /app/crear-admin
COPY database/migrations /app/database/migrations
COPY database/seeds /app/database/seeds
COPY backend/uploads /app/uploads-seed
COPY backend/docker-entrypoint.sh /app/docker-entrypoint.sh

RUN sed -i 's/\r$//' /app/docker-entrypoint.sh \
 && chmod +x /app/docker-entrypoint.sh \
 && mkdir -p /app/uploads \
 && chown -R appuser:appgroup /app

ENV HTTP_ADDR=:8080 \
    ZONA_HORARIA=America/Lima \
    UPLOADS_DIR=/app/uploads

EXPOSE 8080

HEALTHCHECK --interval=30s --timeout=5s --start-period=20s --retries=3 \
  CMD wget -qO- http://127.0.0.1:8080/api/v1/health >/dev/null || exit 1

USER appuser
ENTRYPOINT ["/app/docker-entrypoint.sh"]

// Package openapi contiene los modelos y la especificación embebida generados
// desde api/openapi.yaml, que es la fuente única del contrato REST.
//
// Regenerar tras editar el contrato:
//
//	go generate ./...
package openapi

//go:generate go tool oapi-codegen -config ../../../../oapi-codegen.yaml ../../../../../api/openapi.yaml

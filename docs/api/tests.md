# API — Tests de ping

Router: `app/api/tests.py` · prefijo `/tests` · **requiere Bearer token**.

El cliente ejecuta el ping y sube el resultado agregado. El backend no hace
ping por este medio; solo persiste y consulta.

## Modelo de un test

```json
{
  "id": "9b2f1c7a-4d3e-4f10-8a55-6c1d2e3f4a5b",
  "target_ip": "8.8.8.8",
  "avg_latency_ms": 24.7,
  "packets_sent": 10,
  "packets_received": 10,
  "loss_percent": 0.0,
  "ran_at": "2026-10-30T12:00:00+00:00",
  "created_at": "2026-10-30T12:00:03.114502+00:00"
}
```

`ran_at` es cuándo corrió el test en el cliente; `created_at` cuándo se guardó.

## `POST /tests`

**Body**

| Campo | Tipo | Reglas |
|---|---|---|
| `target_ip` | string (IP) | IPv4 o IPv6 válida; se guarda como texto |
| `avg_latency_ms` | float | ≥ 0 |
| `packets_sent` | int | ≥ 0 |
| `packets_received` | int | ≥ 0 y **≤ `packets_sent`** |
| `loss_percent` | float | 0–100 |
| `ran_at` | datetime | ISO 8601 |

```bash
curl -X POST http://localhost:8000/tests \
  -H "Content-Type: application/json" \
  -H "Authorization: Bearer $TOKEN" \
  -d '{"target_ip":"1.1.1.1","avg_latency_ms":18.4,"packets_sent":10,
       "packets_received":9,"loss_percent":10,"ran_at":"2026-10-30T12:00:00Z"}'
```

**201 Created** → objeto del test (shape de arriba).

Errores: `401` sin token; `422` por IP inválida, pérdida fuera de rango o
`packets_received > packets_sent`.

## `GET /tests`

Lista paginada del usuario autenticado, ordenada por `ran_at` **descendente**.

| Query | Default | Límites |
|---|---|---|
| `limit` | 20 | 1–100 |
| `offset` | 0 | ≥ 0 |
| `target_ip` | — | igualdad exacta |

```bash
curl "http://localhost:8000/tests?limit=10&offset=0&target_ip=8.8.8.8" \
  -H "Authorization: Bearer $TOKEN"
```

**200 OK**

```json
{
  "items": [ { "...": "PingTestOut" } ],
  "total": 57,
  "limit": 10,
  "offset": 0
}
```

`total` es el total que matchea el filtro, independiente de la página.

## `GET /tests/export`

Descarga **todo** el historial del usuario en CSV, ordenado por `ran_at`
ascendente.

```bash
curl -L "http://localhost:8000/tests/export" \
  -H "Authorization: Bearer $TOKEN" -o ping_tests.csv
```

Respuesta: `200` con `Content-Type: text/csv` y
`Content-Disposition: attachment; filename="ping_tests.csv"`.

Columnas, en orden:

```
id,target_ip,avg_latency_ms,packets_sent,packets_received,loss_percent,ran_at,created_at
```

Sin filas devuelve solo el header. Las fechas van en ISO 8601. No hay límite de
filas: si el usuario tiene decenas de miles de tests, la respuesta crece en
consecuencia (se genera en memoria).

## `GET /tests/{id}`

Devuelve un test propio.

```bash
curl http://localhost:8000/tests/9b2f1c7a-4d3e-4f10-8a55-6c1d2e3f4a5b \
  -H "Authorization: Bearer $TOKEN"
```

- **200** → `PingTestOut`
- **404** `"Test no encontrado"` si no existe **o pertenece a otro usuario**
- **422** si el `id` de la URL no es un UUID válido

## `DELETE /tests/{id}`

Borra un test propio.

```bash
curl -X DELETE http://localhost:8000/tests/9b2f1c7a-4d3e-4f10-8a55-6c1d2e3f4a5b \
  -H "Authorization: Bearer $TOKEN"
```

- **204** sin body
- **404** si no existe o es de otro usuario

## Reglas de negocio

1. **Aislamiento estricto**: `user_id` sale siempre del token, nunca del body ni
   de la URL. No hay forma de leer o borrar tests ajenos.
2. **Inmutabilidad**: no hay `PUT/PATCH`. Un test guardado no se edita; se borra
   y se sube de nuevo.
3. **Sin deduplicación**: subir dos veces el mismo payload crea dos filas (el
   cliente debe controlar reintentos).
4. **Orden de rutas**: `/export` está declarado antes de `/{test_id}`, por eso
   no colisiona con la ruta paramétrica.

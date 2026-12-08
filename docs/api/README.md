# API — convenciones generales

Base URL local: `http://localhost:8000`. Todas las rutas devuelven y aceptan
`application/json` salvo el export CSV.

## Autenticación

Los endpoints de `/auth/*` son públicos. El resto exige:

```http
Authorization: Bearer <access_token>
```

- El access token dura **30 minutos por defecto** (`JWT_EXPIRATION`).
- El refresh token dura **30 días** (`REFRESH_TOKEN_EXPIRATION_DAYS`) y se
  **rota** en cada uso.
- Sin header o con token inválido/expirado → `401` con
  `WWW-Authenticate: Bearer`.
- Un refresh token en el header de un endpoint protegido → `401` (no es un
  access token).

Ver [auth](auth.md) y [auth-and-security](../auth-and-security.md).

## Formato de errores

Los errores lanzados por la aplicación siguen siempre:

```json
{ "detail": "Mensaje en español" }
```

| Código | Cuándo |
|---|---|
| 401 | Sin token, token inválido/expirado, credenciales incorrectas, refresh revocado |
| 404 | Recurso inexistente **o de otro usuario** |
| 409 | Email ya registrado |
| 422 | Validación de body (Pydantic) |
| 429 | Rate limit de login |
| 500 | Excepción no controlada (handler global) |

### Excepción importante: 422

La validación automática de FastAPI/Pydantic **no** usa un string en `detail`:

```json
{
  "detail": [
    {
      "type": "value_error",
      "loc": ["body", "packets_received"],
      "msg": "Value error, packets_received no puede ser mayor que packets_sent",
      "input": 11
    }
  ]
}
```

El front debe manejar `detail` como `string | array`.

### Rate limit

`POST /auth/login` permite **5 intentos por ventana de 60 s por IP**
(configurable). Al excederse:

```http
HTTP/1.1 429 Too Many Requests
Retry-After: 42
```

```json
{ "detail": "Demasiados intentos de login, intentá de nuevo en un momento" }
```

La IP se toma de `X-Forwarded-For` (primer valor) si existe; si no, del socket.
El contador es **en memoria del proceso**: se reinicia al reiniciar el API y no
se comparte entre réplicas.

## Paginación

`GET /tests` acepta:

| Parámetro | Default | Límites |
|---|---|---|
| `limit` | 20 | 1–100 |
| `offset` | 0 | ≥ 0 |
| `target_ip` | — | filtro exacto por IP |

La respuesta es:

```json
{ "items": [], "total": 0, "limit": 20, "offset": 0 }
```

`total` cuenta todas las filas que matchean el filtro, no solo la página.

## Fechas

Todas las fechas son **ISO 8601**. Las columnas son `timestamptz`; enviar
`ran_at` con offset (`2026-10-30T12:00:00Z` o
`2026-10-30T09:00:00-03:00`). Las respuestas incluyen el offset de la DB
(normalmente `+00:00`).

## IDs

Todos los IDs son **UUID v4** en formato string.

## Documentación viva

- Swagger: `/docs`
- ReDoc: `/redoc`
- OpenAPI: `/openapi.json` (hay un snapshot en `openapi.json` en la raíz)

## Índice de recursos

| Recurso | Prefijo | Auth | Doc |
|---|---|---|---|
| Salud | `/health` | No | este documento |
| Auth | `/auth` | No | [auth.md](auth.md) |
| Tests de ping | `/tests` | Sí | [tests.md](tests.md) |
| Configuración | `/settings` | Sí | [settings.md](settings.md) |
| Perfil | `/me` | Sí | [users.md](users.md) |

`GET /health` → `200 {"status":"ok"}`. No toca la base de datos; sirve como
liveness probe.

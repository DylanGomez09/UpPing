# API — Auth

Router: `app/api/auth.py` · prefijo `/auth` · **sin autenticación**.

## `POST /auth/register`

Crea el usuario y su fila de configuración por defecto.

**Body**

| Campo | Tipo | Reglas |
|---|---|---|
| `email` | string | Email válido; se normaliza a minúsculas |
| `password` | string | 8–128 caracteres |
| `display_name` | string | 1–100 caracteres |

```bash
curl -X POST http://localhost:8000/auth/register \
  -H "Content-Type: application/json" \
  -d '{"email":"ana@example.com","password":"supersecret1","display_name":"Ana"}'
```

**201 Created**

```json
{
  "id": "3f1c9a4e-8b2d-4a71-9d6e-0b7c5f2a1e44",
  "email": "ana@example.com",
  "display_name": "Ana",
  "license_tier": "standard",
  "created_at": "2026-10-30T15:02:11.482931+00:00"
}
```

| Error | Detalle |
|---|---|
| 409 | `"El email ya está registrado"` (chequeo previo o violación de unique) |
| 422 | Body inválido (email, largo de password o de nombre) |

Efectos: inserta en `users` y en `user_settings` con los defaults
(1000 ms / 1500 ms / CSV on / performance off).

## `POST /auth/login`

**Body**

```json
{ "email": "ana@example.com", "password": "supersecret1" }
```

**200 OK**

```json
{
  "access_token": "eyJhbGciOiJIUzI1NiIs...",
  "refresh_token": "eyJhbGciOiJIUzI1NiIs...",
  "token_type": "bearer",
  "expires_in": 1800
}
```

- `expires_in` está en **segundos** (1800 = 30 min).
- Cada login crea una fila nueva en `refresh_tokens` (con `jti`, `expires_at`).

| Error | Detalle |
|---|---|
| 401 | `"Credenciales inválidas"` (mismo mensaje si el email no existe o la password no coincide) |
| 429 | Rate limit por IP, incluye header `Retry-After` |

## `POST /auth/refresh`

Rota el refresh token: revoca el usado y emite un par nuevo.

**Body**

```json
{ "refresh_token": "eyJhbGciOiJIUzI1NiIs..." }
```

**200 OK** → mismo `TokenResponse` que login.

| Error | Detalle |
|---|---|
| 401 | Token inválido/expirado (`"Token inválido o expirado"`) |
| 401 | `"Token inválido"` si es un access token |
| 401 | `"Refresh token inválido o revocado"` |
| 401 | `"Refresh token expirado"` |

**Concurrencia:** el refresh es de un solo uso. Si dos clientes intentan
refrescar con el mismo token, el segundo recibe 401. El cliente debe guardar el
nuevo par y no reintentar con el viejo.

## `POST /auth/logout`

Revoca el refresh token indicado. No invalida el access token vigente (los JWT
son stateless): el cliente debe descartarlo.

**Body**

```json
{ "refresh_token": "eyJhbGciOiJIUzI1NiIs..." }
```

**204 No Content** (sin body).

Notas:

- Es **idempotente**: un token ya revocado o inexistente también devuelve 204.
- Un token ilegible o vencido devuelve **401**.
- No requiere `Authorization`.

## Flujo recomendado en el cliente

```mermaid
sequenceDiagram
    participant App
    participant API

    App->>API: POST /auth/login
    API-->>App: access (30 min) + refresh (30 días)
    App->>API: GET /tests (Bearer access)
    API-->>App: 200
    Note over App: access expira
    App->>API: GET /tests (Bearer access vencido)
    API-->>App: 401
    App->>API: POST /auth/refresh (refresh)
    API-->>App: nuevo par (el anterior queda revocado)
    App->>API: reintentar request
    App->>API: POST /auth/logout (refresh)
    API-->>App: 204
```

Buenas prácticas:

1. Guardar el refresh token en almacenamiento seguro (Keychain / Keystore),
   nunca en `localStorage` de la web si se puede evitar.
2. Refrescar **antes** de que expire el access o ante un 401 puntual, y
   serializar el refresh para no disparar dos en paralelo.
3. Ante 401 de `/auth/refresh`, forzar re-login.

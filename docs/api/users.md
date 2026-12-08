# API — Perfil

Router: `app/api/users.py` · prefijo `/me` · **requiere Bearer token**.

## `GET /me`

Devuelve el perfil del usuario autenticado y su cantidad total de tests.

```bash
curl http://localhost:8000/me -H "Authorization: Bearer $TOKEN"
```

**200 OK**

```json
{
  "id": "3f1c9a4e-8b2d-4a71-9d6e-0b7c5f2a1e44",
  "email": "ana@example.com",
  "display_name": "Ana",
  "license_tier": "standard",
  "created_at": "2026-10-30T15:02:11.482931+00:00",
  "total_tests": 42
}
```

- `license_tier`: `"standard"` | `"professional"` (enum `LicenseTier`, default
  `standard`). Hoy no hay lógica de negocio asociada.
- `total_tests`: `COUNT(*)` de `ping_tests` del usuario (una query extra por
  request).

Errores: `401` sin token, token inválido o usuario eliminado.

## `PATCH /me`

Actualiza el nombre visible.

**Body**

| Campo | Tipo | Reglas |
|---|---|---|
| `display_name` | string | 1–100 caracteres, requerido |

```bash
curl -X PATCH http://localhost:8000/me \
  -H "Content-Type: application/json" \
  -H "Authorization: Bearer $TOKEN" \
  -d '{"display_name":"Ana P."}'
```

**200 OK** → `UserOut` (**sin** `total_tests`, a diferencia de `GET /me`):

```json
{
  "id": "3f1c9a4e-8b2d-4a71-9d6e-0b7c5f2a1e44",
  "email": "ana@example.com",
  "display_name": "Ana P.",
  "license_tier": "standard",
  "created_at": "2026-10-30T15:02:11.482931+00:00"
}
```

Errores: `422` si falta `display_name` o está vacío.

## Lo que no se puede cambiar por API

- `email` (no hay endpoint de cambio de email).
- `password` (no hay endpoint de cambio de contraseña todavía).
- `license_tier` (solo un proceso administrativo podría cambiarlo; no hay
  endpoint).

# API — Configuración

Router: `app/api/settings.py` · prefijo `/settings` · **requiere Bearer token**.

Una fila por usuario (`user_settings`, PK = `user_id`). El registro crea la fila
con los defaults; si por algún motivo no existe, `GET` la crea al vuelo.

## Campos

| Campo | Tipo | Default | Rango | Uso en el cliente |
|---|---|---|---|---|
| `ping_interval_ms` | int | `1000` | 100–60000 | Intervalo entre pings |
| `timeout_ms` | int | `1500` | 100–60000 | Timeout de cada ping |
| `auto_save_csv` | bool | `true` | — | Guardar CSV automáticamente |
| `performance_mode` | bool | `false` | — | Modo de bajo consumo |

El backend **solo persiste** estos valores; no los aplica a ningún ping.

## `GET /settings`

```bash
curl http://localhost:8000/settings -H "Authorization: Bearer $TOKEN"
```

**200 OK**

```json
{
  "ping_interval_ms": 1000,
  "timeout_ms": 1500,
  "auto_save_csv": true,
  "performance_mode": false
}
```

## `PATCH /settings`

Actualización **parcial**: enviá solo los campos a cambiar (se aplican con
`exclude_unset`, los ausentes no se tocan).

```bash
curl -X PATCH http://localhost:8000/settings \
  -H "Content-Type: application/json" \
  -H "Authorization: Bearer $TOKEN" \
  -d '{"timeout_ms": 2000, "performance_mode": true}'
```

**200 OK** → estado completo resultante.

Errores: `422` si un valor sale de rango o tiene el tipo incorrecto; `401` sin
token.

## Notas

- `PATCH` con `{}` es válido y no cambia nada.
- **No envíes `null` explícito**: el schema lo acepta (`int | None`), pero el
  router asigna `None` a una columna `NOT NULL` y Postgres devuelve un
  `IntegrityError` → **500** `"Error interno del servidor"`. Omití el campo en
  lugar de mandarlo en `null`.
- Los defaults también existen en `docker-compose.yml` para el API, pero no son
  configurables por env: están fijos en el modelo.

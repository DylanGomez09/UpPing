# Modelo de datos

PostgreSQL 16, SQLAlchemy 2.0 con `Mapped`/`mapped_column`. Una sola migración:
`ab1cfe3ee7fc_initial_schema` (tablas `users`, `ping_tests`,
`refresh_tokens`, `user_settings`).

## Diagrama entidad-relación

```mermaid
erDiagram
    users ||--o{ ping_tests : "1:N"
    users ||--o{ refresh_tokens : "1:N"
    users ||--|| user_settings : "1:1"

    users {
        uuid id PK
        varchar_255 email UK
        varchar_255 password_hash
        varchar_100 display_name
        enum license_tier
        timestamptz created_at
        timestamptz updated_at
    }

    ping_tests {
        uuid id PK
        uuid user_id FK
        varchar_45 target_ip
        float avg_latency_ms
        int packets_sent
        int packets_received
        float loss_percent
        timestamptz ran_at
        timestamptz created_at
    }

    user_settings {
        uuid user_id PK,FK
        int ping_interval_ms
        int timeout_ms
        bool auto_save_csv
        bool performance_mode
    }

    refresh_tokens {
        uuid id PK
        uuid user_id FK
        varchar_36 jti UK
        timestamptz expires_at
        timestamptz revoked_at
        timestamptz created_at
    }
```

## `users`

| Columna | Tipo | Nulo | Notas |
|---|---|---|---|
| `id` | UUID | no | PK, generado en Python (`uuid4`) |
| `email` | varchar(255) | no | **único**, indexado; se guarda en minúsculas |
| `password_hash` | varchar(255) | no | bcrypt (prefijo `$2b$`), nunca la password |
| `display_name` | varchar(100) | no | editable vía `PATCH /me` |
| `license_tier` | enum `license_tier` | no | `STANDARD` \| `PROFESSIONAL`, default `STANDARD` |
| `created_at` | timestamptz | no | `now()` del servidor |
| `updated_at` | timestamptz | no | `now()`; se actualiza por `onupdate` de SQLAlchemy |

Relaciones: `ping_tests`, `settings`, `refresh_tokens` con
`cascade="all, delete-orphan"`.

> **Ojo con el enum:** en PostgreSQL los valores nativos son `STANDARD` y
> `PROFESSIONAL` (nombre del miembro), aunque la API serializa `standard` /
> `professional` (valor). Una inserción manual en SQL debe usar mayúsculas.

## `ping_tests`

| Columna | Tipo | Nulo | Notas |
|---|---|---|---|
| `id` | UUID | no | PK |
| `user_id` | UUID | no | FK → `users.id` `ON DELETE CASCADE`, indexado |
| `target_ip` | varchar(45) | no | texto, indexado; 45 = largo máximo IPv6 |
| `avg_latency_ms` | float | no | ≥ 0 validado en schema |
| `packets_sent` | int | no | ≥ 0 |
| `packets_received` | int | no | ≥ 0, ≤ `packets_sent` |
| `loss_percent` | float | no | 0–100 |
| `ran_at` | timestamptz | no | indexado; orden por defecto de los listados |
| `created_at` | timestamptz | no | `now()` |

Índices: `ix_ping_tests_user_id`, `ix_ping_tests_target_ip`,
`ix_ping_tests_ran_at`.

## `user_settings`

| Columna | Tipo | Nulo | Notas |
|---|---|---|---|
| `user_id` | UUID | no | **PK y FK** → `users.id` `ON DELETE CASCADE` |
| `ping_interval_ms` | int | no | default 1000 |
| `timeout_ms` | int | no | default 1500 |
| `auto_save_csv` | bool | no | default true |
| `performance_mode` | bool | no | default false |

La relación 1:1 se garantiza por la PK compartida.

## `refresh_tokens`

| Columna | Tipo | Nulo | Notas |
|---|---|---|---|
| `id` | UUID | no | PK |
| `user_id` | UUID | no | FK → `users.id` `ON DELETE CASCADE`, indexado |
| `jti` | varchar(36) | no | **único**, indexado; va como claim en el JWT (`uuid4().hex`, 32 chars) |
| `expires_at` | timestamptz | no | copia de la expiración del token |
| `revoked_at` | timestamptz | sí | `NULL` = activo; se setea en refresh/logout |
| `created_at` | timestamptz | no | `now()` |

Se **acumulan** filas: cada login agrega una. No hay job de limpieza de tokens
expirados (crecen indefinidamente hasta que se borre el usuario).

## Integridad y cascadas

- Borrar un usuario borra en cascada sus tests, settings y refresh tokens.
- No hay `UNIQUE` sobre `ping_tests` → se permiten duplicados.
- No hay tabla de dispositivos todavía (ver [roadmap](diagnostics-roadmap.md)).

## Convenciones

- Timestamps siempre `timestamptz` (UTC en la práctica).
- IDs UUID en toda tabla, generados en la app.
- Nombres en `snake_case`; tablas en plural.
- Sin soft-delete ni auditoría más allá de `created_at`/`updated_at`.

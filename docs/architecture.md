# Arquitectura

El backend es una API REST monolítica en **FastAPI**, sin frontend, organizada en
capas: router → dependencias → schemas → modelos → base de datos. No hay
servicios de dominio separados: la lógica vive en los routers (excepto la
seguridad y el rate limiter, que están en `app/core/`).

## Vista general

```mermaid
flowchart LR
    C["Cliente<br/>Android · iOS · Web"] -->|"HTTPS + JSON"| U["uvicorn"]

    subgraph API["FastAPI (app/main.py)"]
        direction TB
        U --> MW["Middlewares<br/>CORS + logging JSON"]
        MW --> R["Routers<br/>/auth · /tests · /settings · /me"]
        R --> D["Dependencias<br/>get_current_user · get_db"]
        D --> S["Schemas Pydantic v2<br/>validación y serialización"]
        S --> M["Modelos SQLAlchemy 2.0<br/>User · PingTest · UserSettings · RefreshToken"]
    end

    M -->|"asyncpg"| DB[("PostgreSQL 16")]
    R --> RL["RateLimiter<br/>en memoria"]
```

## Estructura de directorios

```
app/
  main.py              # app factory, CORS, logging, handler global, routers
  core/
    config.py          # Settings (pydantic-settings, lee .env)
    security.py        # bcrypt + creación/decodificación de JWT
    rate_limit.py      # RateLimiter en memoria + instancia para login
  db/
    base.py            # DeclarativeBase
    session.py         # engine async, session factory, get_db()
  models/              # tablas (SQLAlchemy 2.0, Mapped/mapped_column)
  schemas/             # contratos de entrada/salida (Pydantic v2)
  api/
    deps.py            # get_current_user / CurrentUser
    auth.py            # /auth/*
    tests.py           # /tests/*
    settings.py        # /settings
    users.py           # /me
alembic/
  env.py
  versions/ab1cfe3ee7fc_initial_schema.py
tests/                 # integración con httpx + PostgreSQL real
```

## Flujo de un request autenticado

Ejemplo: `GET /tests?limit=20`.

```mermaid
sequenceDiagram
    participant C as Cliente
    participant MW as Middleware
    participant R as Router /tests
    participant Dep as get_current_user
    participant DB as PostgreSQL

    C->>MW: GET /tests (Bearer token)
    MW->>R: request
    R->>Dep: Authorization: Bearer ...
    Dep->>Dep: decode_token + type == "access"
    Dep->>DB: SELECT users WHERE id = sub
    DB-->>Dep: User
    Dep-->>R: User
    R->>DB: SELECT count(*) + SELECT ... WHERE user_id = ?
    DB-->>R: filas
    R-->>MW: PingTestList (Pydantic)
    MW->>MW: log JSON (método, path, status, duración)
    MW-->>C: 200 application/json
```

Puntos clave:

- `get_current_user` valida firma y expiración del JWT, exige `type == "access"`
  y **vuelve a buscar el usuario en la DB** (un usuario borrado pierde acceso
  aunque su token siga vigente).
- Toda consulta de datos filtra por `user_id`: no existe acceso cruzado entre
  usuarios. Un recurso ajeno responde **404**, no 403, para no filtrar
  existencia.
- La serialización de salida la define `response_model`, no el ORM.

## Flujo de escritura (ejemplo: `POST /tests`)

1. FastAPI valida el body contra `PingTestCreate` (IP válida, rangos,
   `packets_received <= packets_sent`) → si falla, **422**.
2. El router construye el modelo `PingTest` con `user_id` del token.
3. `db.commit()` + `db.refresh()` y devuelve `PingTestOut` con **201**.

## Dónde va cada cosa nueva

| Necesidad | Archivo |
|---|---|
| Endpoint nuevo | `app/api/<recurso>.py` + `app.include_router(...)` en `main.py` |
| Contrato de entrada/salida | `app/schemas/<recurso>.py` |
| Tabla nueva | `app/models/<tabla>.py` + import en `alembic/env.py` (vía `Base.metadata`) + migración |
| Regla de seguridad | `app/core/security.py` o `deps.py` |
| Tarea de red/bloqueante | `app/services/` (aún no existe; ver [roadmap](diagnostics-roadmap.md)) |
| Configuración nueva | `app/core/config.py` + `.env.example` + `docker-compose.yml` |

## Decisiones de diseño presentes en el código

- **Async de punta a punta**: `AsyncSession`, `asyncpg`, routers `async def`.
  Una operación bloqueante debe ir a `asyncio.to_thread` para no frenar el event
  loop (esto será obligatorio en el módulo de diagnostics).
- **Sin capa de servicios** todavía: los routers son finos, pero la lógica de
  negocio vive ahí. Cuando llegue diagnostics se propone `app/services/`.
- **Errores homogéneos**: `HTTPException(detail="...")` en español. La excepción
  es la validación automática de Pydantic, que devuelve `detail` como lista.
- **Logs JSON a stdout**: pensados para agregadores (CloudWatch en App Runner).
  No hay correlación por request-id ni logging de bodies (evita filtrar
  credenciales).
- **Migraciones al arrancar**: el contenedor ejecuta `alembic upgrade head`
  antes de uvicorn. Simple para una sola instancia; con varias réplicas conviene
  separar el paso de migración.

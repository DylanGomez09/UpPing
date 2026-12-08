# Configuración

La configuración se define en `app/core/config.py` con **pydantic-settings**. Se
lee de variables de entorno y, si existe, del archivo `.env` (UTF-8). Las
variables desconocidas se ignoran (`extra="ignore"`).

## Variables

| Variable | Tipo | Default en código | Descripción |
|---|---|---|---|
| `PROJECT_NAME` | str | `"UpPing API"` | Título mostrado en Swagger/OpenAPI |
| `VERSION` | str | `"1.0.0"` | Versión de la API |
| `DATABASE_URL` | str | `postgresql+asyncpg://postgres:postgrespassword@localhost:5432/app_db` | URL **async** de PostgreSQL (driver `asyncpg`) |
| `JWT_SECRET` | str | `"cambiar-este-secret-en-produccion"` | Secreto HMAC para firmar los JWT |
| `JWT_ALGORITHM` | str | `"HS256"` | Algoritmo de firma |
| `JWT_EXPIRATION` | int | `30` | Vida del access token, en **minutos** |
| `REFRESH_TOKEN_EXPIRATION_DAYS` | int | `30` | Vida del refresh token, en **días** |
| `CORS_ORIGINS` | list[str] | `["http://localhost:3000"]` | Orígenes permitidos; se parsea como **JSON** |
| `LOGIN_MAX_ATTEMPTS` | int | `5` | Intentos de login por ventana |
| `LOGIN_WINDOW_SECONDS` | int | `60` | Ventana del rate limiter, en segundos |

### Sobre `CORS_ORIGINS`

Es una lista: en `.env` o en el entorno debe ir como JSON válido.

```env
CORS_ORIGINS=["http://localhost:3000", "http://localhost:8081"]
```

Si se pasa `*`, el middleware acepta cualquier origen pero queda incompatible
con `allow_credentials=True` (ver [auth-and-security](auth-and-security.md#cors)).

### Sobre `DATABASE_URL`

Debe usar `postgresql+asyncpg://`. Cambia según dónde corra el API:

| Entorno | Host | Puerto |
|---|---|---|
| Fuera de Docker (local) | `localhost` | `5433` (mapeo del compose) |
| Dentro de Docker | `db` | `5432` |
| App Runner | host de RDS | `5432` |

Ejemplos:

```env
# .env local (.env.example)
DATABASE_URL="postgresql+asyncpg://postgres:postgrespassword@localhost:5433/app_db"

# producción
DATABASE_URL="postgresql+asyncpg://USUARIO:PASSWORD@HOST_RDS:5432/postgres"
```

## Archivos que definen valores

| Archivo | Rol |
|---|---|
| `app/core/config.py` | Defaults y modelo de settings |
| `.env.example` | Plantilla versionada (sin secretos reales) |
| `.env` | Valores locales, **ignorado por git** |
| `docker-compose.yml` | Sobrescribe `DATABASE_URL` (host `db`), `JWT_SECRET`, `CORS_ORIGINS`, etc. |
| `apprunner-config.json` | Variables del servicio en AWS App Runner (⚠️ contiene secretos en texto plano) |

Precedencia: variables de entorno del proceso > `.env` > defaults del código.

## Configuración que **no** es variable de entorno

Están fijas en el código y requieren un cambio + deploy:

- Defaults de `user_settings` (1000 ms, 1500 ms, CSV on, performance off) →
  `app/models/user_settings.py`.
- Límites de paginación (`limit` 1–100) → `app/api/tests.py`.
- Reglas de validación de password/nombre → `app/schemas/auth.py`.
- Rate limiter: se instancia una vez al importar `app/core/rate_limit.py`, por lo
  que cambiar las env exige reiniciar el proceso.

## Ejemplo completo de `.env`

```env
PROJECT_NAME="UpPing API"
DATABASE_URL="postgresql+asyncpg://postgres:postgrespassword@localhost:5433/app_db"

JWT_SECRET="cambiar-este-secret-en-produccion"
JWT_ALGORITHM="HS256"
JWT_EXPIRATION=30
REFRESH_TOKEN_EXPIRATION_DAYS=30

CORS_ORIGINS=["http://localhost:3000", "http://localhost:8081"]

LOGIN_MAX_ATTEMPTS=5
LOGIN_WINDOW_SECONDS=60
```

> El `JWT_SECRET` de ejemplo es público. En cualquier entorno real generá uno
> distinto, por ejemplo: `python -c "import secrets; print(secrets.token_urlsafe(48))"`.

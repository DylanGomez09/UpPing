# Troubleshooting

## El API no arranca

```bash
docker compose logs api
```

Buscá la primera excepción, no la última. Causas habituales:

| Síntoma en el log | Causa / solución |
|---|---|
| `Connection refused` a `db:5432` | El contenedor `db` no está healthy; `docker compose ps` y reintentá |
| `password authentication failed` | `DATABASE_URL` con credenciales distintas a las del servicio `db` |
| `relation "users" does not exist` | Migraciones no aplicadas: `docker compose run --rm api alembic upgrade head` |
| `ModuleNotFoundError: app` | Comando ejecutado fuera de `/app` o con `PYTHONPATH` incorrecto |
| `Address already in use` en 8000 | Otro proceso ocupa el puerto: cambiá el mapeo o matá el proceso |

## El puerto 5432 está ocupado

Es el caso típico en Windows con PostgreSQL local instalado. El compose publica
en **5433** justamente por eso. Si igual hay conflicto:

```powershell
Get-NetTCPConnection -LocalPort 5433 -ErrorAction SilentlyContinue |
  Select-Object LocalAddress,LocalPort,OwningProcess
```

Cambiá el mapeo en `docker-compose.yml` y `DATABASE_URL` en `.env` en
consecuencia (los dos lugares).

## `alembic upgrade head` falla

- Verificá que `DATABASE_URL` sea **async** (`postgresql+asyncpg://`). Una URL
  `postgresql://` rompe el `env.py` async.
- Si el error es de conexión, el host cambia según dónde corras: `localhost` en
  el host, `db` dentro de Docker.
- Si el esquema quedó a medias, `alembic current` muestra la revisión aplicada;
  corregí a mano y volvé a migrar. No borres el volumen sin confirmar que podés
  perder los datos.

## Los tests fallan

| Error | Solución |
|---|---|
| `Connection refused` / `could not connect` | `docker compose up -d db` (los tests usan Postgres real) |
| `database "app_db_test" already exists` | Otro `pytest` en paralelo; cerrá el anterior. El conftest la dropea al inicio |
| `permission denied to create database` | El usuario de `DATABASE_URL` necesita `CREATEDB` |
| Timeouts en el primer test | Docker aún arrancando el Postgres; esperá el healthcheck |
| Tests de rate limit inestables | El limiter es global al proceso; el fixture `_clean_state` lo resetea, no lo desactives |

Los tests **no** usan Alembic: crean el esquema con `Base.metadata.create_all`.
Si agregás una tabla y no la importás en `app/models/__init__.py`, los tests no
la verán.

## 401 constante

1. Confirmá el header: `Authorization: Bearer <token>` (con espacio).
2. ¿Usaste el `refresh_token` como Bearer? Solo sirve el `access_token`
   (`type` debe ser `access`).
3. El access token dura 30 min: renová con `POST /auth/refresh`.
4. Si el refresh devuelve 401, fue revocado o ya se usó (rotación de un solo
   uso) → volvé a loguearte.
5. Si borraste y recreaste el usuario, el `sub` viejo ya no existe → 401
   `"Usuario no existe"`.

## 429 en login

Es el rate limit esperado: 5 intentos por minuto por IP. Esperá lo que indique
`Retry-After` o reiniciá el API (los contadores están en memoria). En tests,
`login_rate_limiter.reset()`.

Detrás de un proxy, asegurate de que `X-Forwarded-For` lo setee el proxy y no el
cliente; si no, el límite se puede evadir.

## 422 con `detail` como lista

No es un bug: es la validación automática de Pydantic. El front debe soportar
`detail` string **o** array. Ejemplo:

```json
{"detail":[{"type":"value_error","loc":["body","packets_received"],
            "msg":"Value error, packets_received no puede ser mayor que packets_sent"}]}
```

## 500 al hacer `PATCH /settings`

Síntoma: `PATCH {"timeout_ms": null}` → 500. Causa: el schema acepta `null` pero
la columna es `NOT NULL`. Solución: omitir el campo en lugar de mandarlo nulo.

## El export CSV sale vacío

- Solo trae el header cuando el usuario no tiene tests.
- Verificá que estés usando el token del usuario correcto (el filtro por
  `user_id` es estricto).
- `curl` sin `-L` puede quedar en una redirección si hay proxy; revisá el status
  con `-i`.

## Cómo leer los logs

El middleware emite **una línea JSON por request** a stdout:

```json
{"ts":"2026-10-30T15:04:02.113+00:00","level":"INFO","logger":"uppping",
 "message":"request","method":"GET","path":"/tests","status":200,
 "duration_ms":12.4,"client":"172.18.0.1"}
```

- `status` ≥ 500 con `message: "Excepción no controlada"` incluye `exc_info`
  (stack trace en un string).
- No se loguean bodies, query strings ni headers de autorización: para depurar
  un payload hay que reproducirlo.
- En Docker: `docker compose logs -f api`. En App Runner: CloudWatch Logs.

## Reiniciar limpio

```bash
docker compose down
docker compose up -d --build
# solo si podés perder los datos locales:
docker compose down -v
```

## Antes de pedir ayuda

Adjuntá:

1. Salida de `docker compose ps`.
2. Las líneas relevantes de `docker compose logs api` (no el log completo).
3. El request exacto (método, path, body **sin credenciales**) y el status +
   body de la respuesta.
4. `python --version`, `docker --version` y si corrés en Windows, Linux o macOS.

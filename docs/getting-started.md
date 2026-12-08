# Primeros pasos

Puesta en marcha del backend en local con Docker. Tiempo estimado: 5 minutos.

## Requisitos

- **Docker Desktop** (con Docker Compose v2).
- Opcional: **Python 3.12+** si querés correr la API o los tests fuera de Docker.
- Opcional: `curl` o PowerShell para probar los endpoints.

No necesitás PostgreSQL instalado: el `docker-compose.yml` levanta un
`postgres:16-alpine`.

## 1. Levantar el stack

```bash
docker compose up -d
```

Esto hace tres cosas:

1. Crea el contenedor `postgres_db` y publica la DB en **`localhost:5433`**.
2. Construye la imagen del API y publica en **`localhost:8000`**.
3. Al arrancar el API ejecuta `alembic upgrade head` y luego `uvicorn`.

> ¿Por qué 5433? En Windows el puerto `5432` suele estar ocupado por un
> PostgreSQL local. El contenedor mapea `5433:5432`; dentro de la red de Docker
> el API usa `db:5432`.

Verificá que ambos estén arriba:

```bash
docker compose ps
docker compose logs -f api
```

## 2. Probar que responde

```bash
curl http://localhost:8000/health
# {"status":"ok"}
```

| URL | Qué es |
|---|---|
| http://localhost:8000 | API |
| http://localhost:8000/docs | Swagger UI |
| http://localhost:8000/redoc | ReDoc |
| http://localhost:8000/openapi.json | OpenAPI JSON |

## 3. Primer usuario y primer test

Registrarse:

```bash
curl -X POST http://localhost:8000/auth/register \
  -H "Content-Type: application/json" \
  -d '{"email":"demo@uppping.dev","password":"supersecret1","display_name":"Demo"}'
```

Login (guardá el `access_token`):

```bash
curl -X POST http://localhost:8000/auth/login \
  -H "Content-Type: application/json" \
  -d '{"email":"demo@uppping.dev","password":"supersecret1"}'
```

Subir un resultado de ping:

```bash
curl -X POST http://localhost:8000/tests \
  -H "Content-Type: application/json" \
  -H "Authorization: Bearer <ACCESS_TOKEN>" \
  -d '{
    "target_ip": "8.8.8.8",
    "avg_latency_ms": 24.7,
    "packets_sent": 10,
    "packets_received": 10,
    "loss_percent": 0,
    "ran_at": "2026-10-30T12:00:00Z"
  }'
```

Listar el historial:

```bash
curl "http://localhost:8000/tests?limit=20&offset=0" \
  -H "Authorization: Bearer <ACCESS_TOKEN>"
```

En PowerShell, `curl` es un alias de `Invoke-WebRequest`; usá `curl.exe` o:

```powershell
$body = @{ email = "demo@uppping.dev"; password = "supersecret1" } | ConvertTo-Json
$login = Invoke-RestMethod -Method Post -Uri http://localhost:8000/auth/login `
  -ContentType "application/json" -Body $body
$headers = @{ Authorization = "Bearer $($login.access_token)" }
Invoke-RestMethod -Uri "http://localhost:8000/tests?limit=20" -Headers $headers
```

## 4. Variables de entorno

El repositorio incluye `.env.example`. Para correr fuera de Docker:

```bash
cp .env.example .env
```

Los valores por defecto ya apuntan a `localhost:5433`. Ver
[configuration](configuration.md) para el detalle de cada variable.

## 5. Bajar el stack

```bash
docker compose down          # conserva los datos
docker compose down -v       # borra también el volumen de PostgreSQL
```

## Siguientes pasos

- Entender el código: [architecture](architecture.md).
- Correr los tests: [development](development.md#tests).
- Consumir la API: [api/README](api/README.md).

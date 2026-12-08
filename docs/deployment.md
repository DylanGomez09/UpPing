# Despliegue

Hay dos caminos: Docker Compose para local/staging y **AWS App Runner + RDS**
para producción. No hay infraestructura como código (Terraform/CloudFormation)
en el repo.

## Imagen Docker

`Dockerfile`:

```dockerfile
FROM python:3.12-slim
WORKDIR /app
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt
COPY . .
CMD ["sh", "-c", "alembic upgrade head && uvicorn app.main:app --host 0.0.0.0 --port 8000"]
```

Observaciones:

- Imagen única, sin multi-stage, sin usuario no-root y sin `HEALTHCHECK`.
- `COPY . .` mete todo el contexto (`.dockerignore` excluye `.env`, `.venv`,
  `__pycache__`, `.git`, docs de test, etc. — verificá que `.env` no entre).
- El comando **migra al arrancar**: cada réplica intenta `alembic upgrade head`.
  Con una sola instancia es cómodo; con varias, sacá la migración del `CMD` y
  corréla como paso previo del deploy.

## Docker Compose

`docker-compose.yml` define:

| Servicio | Imagen/construcción | Puerto host | Notas |
|---|---|---|---|
| `db` | `postgres:16-alpine` | 5433 → 5432 | volumen `postgres_data`, healthcheck `pg_isready` |
| `api` | build local | 8000 → 8000 | espera `db` healthy, corre migraciones |

El API recibe por entorno: `DATABASE_URL` con host `db`, `JWT_SECRET`,
`CORS_ORIGINS` con `localhost:3000` y `localhost:8081`, y los límites de rate
limit.

```bash
docker compose up -d --build
docker compose logs -f api
docker compose down          # sin -v para conservar datos
```

## Producción: App Runner + ECR + RDS

Configuración de referencia en `apprunner-config.json`:

- Imagen: `038947448756.dkr.ecr.us-east-1.amazonaws.com/uppening-api:v1`
- Puerto: `8000`
- Auto-deploy: habilitado
- DB: RDS PostgreSQL (`db-uppening-postgres....us-east-1.rds.amazonaws.com:5432`,
  base `postgres`)

Flujo típico:

```bash
aws ecr get-login-password --region us-east-1 | docker login --username AWS --password-stdin 038947448756.dkr.ecr.us-east-1.amazonaws.com
docker build -t uppening-api:v1 .
docker tag uppening-api:v1 038947448756.dkr.ecr.us-east-1.amazonaws.com/uppening-api:v1
docker push 038947448756.dkr.ecr.us-east-1.amazonaws.com/uppening-api:v1
```

Con `AutoDeploymentsEnabled: true`, App Runner redespliega al detectar la nueva
imagen.

Variables que el servicio necesita en App Runner:

| Variable | Valor |
|---|---|
| `DATABASE_URL` | `postgresql+asyncpg://usuario:password@host-rds:5432/postgres` |
| `JWT_SECRET` | secreto de ≥ 32 bytes, distinto por entorno |
| `JWT_ALGORITHM` | `HS256` |
| `CORS_ORIGINS` | JSON con los dominios reales del front |
| `JWT_EXPIRATION`, `REFRESH_TOKEN_EXPIRATION_DAYS`, `LOGIN_*` | opcionales (tienen default) |

Health check: `GET /health` (no toca la DB; no valida conectividad a RDS).

## Checklist antes de desplegar

**Bloqueantes**

- [ ] `JWT_SECRET` propio del entorno, ≥ 32 bytes, fuera del repo.
- [ ] `DATABASE_URL` y credenciales fuera de `apprunner-config.json` (usar
      Secrets Manager / SSM o variables secretas del servicio).
- [ ] `CORS_ORIGINS` con dominios explícitos, **sin `*`**.
- [ ] Confirmar que `.env` no está en la imagen (`docker run --rm imagen ls -a`).
- [ ] RDS no accesible públicamente; Security Group solo desde App Runner/VPC
      connector.
- [ ] Backups automáticos y retención configurados en RDS.
- [ ] Migración revisada (`alembic upgrade head` idempotente y sin locks largos).

**Recomendados**

- [ ] Rotar las credenciales de RDS que estuvieron en texto plano.
- [ ] Usuario no-root en la imagen y `HEALTHCHECK` en el Dockerfile.
- [ ] Rate limiting compartido (Redis/WAF) si hay más de una réplica.
- [ ] Alarmas de CloudWatch sobre 5xx y latencia; los logs ya son JSON.
- [ ] Job de limpieza de `refresh_tokens` vencidos.
- [ ] TLS extremo a extremo hacia RDS (`sslmode` en la URL si aplica).
- [ ] Definir presupuesto/alertas de costo (App Runner + RDS).

## Riesgos conocidos del estado actual

| Riesgo | Impacto |
|---|---|
| Credenciales de RDS y `JWT_SECRET` en `apprunner-config.json` | Cualquiera con acceso al archivo entra a la base o firma tokens |
| `CORS_ORIGINS=["*"]` con credentials | Navegadores rechazan la config; expuesta a orígenes maliciosos si se ajusta mal |
| Migraciones en el arranque | Con réplicas simultáneas puede haber carreras |
| Rate limit por proceso | Límite real = 5 × réplicas; se resetea al reiniciar |
| `/health` no verifica la DB | Un deploy puede quedar "healthy" sin conexión a RDS |
| Sin CI/CD versionado | El build/push es manual; no hay tests antes del deploy |

# Desarrollo

## Entorno local sin Docker (solo la DB en Docker)

```bash
docker compose up -d db

python -m venv .venv
.\.venv\Scripts\activate           # Windows
source .venv/bin/activate          # Linux/macOS

pip install -r requirements.txt
cp .env.example .env               # Windows: Copy-Item .env.example .env
```

Con `.env` apuntando a `localhost:5433`, corré el API con recarga:

```bash
alembic upgrade head
uvicorn app.main:app --reload --port 8000
```

> Si corrés el API en el host, `DATABASE_URL` debe usar `localhost:5433`. El
> valor `db:5432` solo funciona dentro de la red de Docker.

## Migraciones (Alembic)

- Config: `alembic.ini` (sin URL) + `alembic/env.py` (inyecta
  `settings.DATABASE_URL` y usa modo **async**).
- `alembic/env.py` hace `from app import models` para que
  `Base.metadata` conozca todas las tablas. **Cada modelo nuevo debe importarse
  en `app/models/__init__.py`**, o `--autogenerate` no lo verá.
- Hoy hay una sola revisión: `ab1cfe3ee7fc_initial_schema`.

Comandos habituales:

```bash
alembic upgrade head                              # aplicar pendientes
alembic downgrade -1                              # revertir la última
alembic current                                   # revisión aplicada
alembic history                                   # historial
alembic revision --autogenerate -m "add devices"  # nueva migración
```

Siempre **revisá a mano** el archivo generado: `--autogenerate` no detecta
renombres, cambios de enum ni de tipos con precisión.

En Docker, las migraciones corren automáticamente al arrancar el contenedor
(`alembic upgrade head && uvicorn ...`).

## Tests

```bash
docker compose up -d db
.\.venv\Scripts\activate
pytest -v
```

- Config: `pytest.ini` (`asyncio_mode = auto`, `pythonpath = .`,
  `testpaths = tests`).
- **Requieren PostgreSQL real**: `tests/conftest.py` se conecta al servidor de
  `DATABASE_URL`, crea la base `app_db_test`, ejecuta
  `Base.metadata.create_all` y la **borra al terminar** la sesión.
- No usan las migraciones de Alembic: el esquema de test sale de los modelos.
  Si un modelo y una migración divergen, los tests no lo detectan.
- Cada test corre contra una DB limpia: un fixture `autouse` borra todas las
  tablas y resetea el rate limiter después de cada uno.
- El cliente HTTP es `httpx.AsyncClient` con `ASGITransport` (sin red real), y
  `get_db` se reemplaza por `app.dependency_overrides`.

### Cobertura actual (28 tests)

| Archivo | Qué cubre |
|---|---|
| `test_auth.py` (8) | registro, email duplicado, password corta, login, password incorrecta, rate limit, rotación de refresh, logout |
| `test_tests.py` (11) | crear, validación, listar propios, filtro por IP, paginación, detalle, 404, delete, export CSV, aislamiento entre usuarios, auth requerida |
| `test_settings.py` (4) | defaults, patch parcial, validación 422, auth requerida |
| `test_users.py` (5) | `/me`, `total_tests`, update de nombre, validación, auth requerida |

Helpers en `tests/helpers.py`: `register_user`, `login`, `auth_headers`,
`ping_payload`.

## Estilo y convenciones del código

- Python 3.12, type hints modernos (`str | None`, `list[...]`).
- SQLAlchemy 2.0: `Mapped[...]` + `mapped_column`, `from __future__ import
  annotations` en modelos.
- Pydantic v2: `ConfigDict(from_attributes=True)` para schemas de salida desde
  ORM; `Field` para rangos; `model_validator` para reglas cruzadas.
- Routers finos: `async def`, dependencia `CurrentUser`, `db: Annotated[AsyncSession, Depends(get_db)]`.
- Errores con `HTTPException(status_code=..., detail="mensaje en español")`.
- Identificadores y nombres de columnas en inglés; mensajes de error y
  documentación en español.
- No hay linter/formatter configurado (ni ruff, ni black, ni mypy) ni pipeline
  de CI en el repo.

## Cómo agregar un endpoint (receta)

1. **Modelo** (si hace falta tabla nueva): `app/models/mi_tabla.py`, importalo en
   `app/models/__init__.py`.
2. **Migración**: `alembic revision --autogenerate -m "add mi_tabla"` y revisala.
3. **Schemas**: `app/schemas/mi_tabla.py` con `...Create`, `...Out`, `...Update`.
4. **Router**: `app/api/mi_tabla.py` con
   `APIRouter(prefix="/mi-tabla", tags=["mi-tabla"])`, usando `CurrentUser` y
   filtrando siempre por `user.id`.
5. **Wiring**: `app.include_router(mi_tabla.router)` en `create_app()`.
6. **Tests**: `tests/test_mi_tabla.py` con los helpers existentes; incluí el caso
   "otro usuario no puede acceder" y "401 sin token".
7. **Docs**: actualizá `docs/api/` y, si hay env vars nuevas,
   `docs/configuration.md` + `.env.example` + `docker-compose.yml`.

## Operaciones bloqueantes

Todo el stack es async. Una llamada bloqueante (DNS, sockets, subprocess, PDF)
dentro de un `async def` frena el event loop completo. Patrón a usar:

```python
import asyncio

async def handler(...):
    result = await asyncio.to_thread(funcion_bloqueante, args)
```

Esto será obligatorio en el módulo de diagnostics
(ver [roadmap](diagnostics-roadmap.md)).

# Changelog

Formato basado en [Keep a Changelog](https://keepachangelog.com/es-ES/1.1.0/).
El proyecto usa versionado semántico (`PROJECT_NAME`/`VERSION` en
`app/core/config.py`).

## [Unreleased]

### Planeado

- Módulo `diagnostics`: ARP, traceroute, portscan, bandwidth, latency-24h,
  loss-slices y reporte PDF. Ver [diagnostics-roadmap](diagnostics-roadmap.md).
- Tabla `devices` (inventario de dispositivos autorizados).
- Speedtest real de download/upload.
- Rate limiting distribuido (Redis) y extensión a `register`/`refresh`.

### A mejorar

- Mover secretos fuera de `apprunner-config.json`.
- CORS con orígenes explícitos (sin `*`).
- Endpoint de cambio de contraseña.
- Purga de refresh tokens vencidos.
- CI con lint + tests.
- `/health` con verificación de DB (readiness separado de liveness).

## [1.0.0]

Estado actual del backend (commit `b728dc6`), esquema inicial
`ab1cfe3ee7fc`.

### Agregado

- Autenticación JWT con access token (30 min) y refresh token rotativo (30
  días), revocación en logout y `jti` persistido.
- Registro de usuarios con bcrypt y creación automática de su configuración.
- Rate limiting de login por IP (5 intentos / 60 s, en memoria).
- CRUD de tests de ping: crear, listar paginado, filtrar por `target_ip`,
  detalle, borrar y exportar todo el historial a CSV.
- Configuración por usuario: `ping_interval_ms`, `timeout_ms`, `auto_save_csv`,
  `performance_mode`.
- Perfil: `GET /me` con `total_tests`, `PATCH /me` para `display_name`.
- Aislamiento estricto de datos por usuario (404 en recursos ajenos).
- Logs JSON estructurados por request (método, path, status, duración, cliente)
  y handler global de excepciones.
- CORS configurable por entorno.
- Migraciones Alembic en modo async, ejecutadas al arrancar el contenedor.
- Dockerfile y `docker-compose.yml` (Postgres 16 + API, DB publicada en 5433).
- 28 tests de integración contra PostgreSQL real.
- Documentación en `docs/` (esta carpeta) y snapshot `openapi.json`.

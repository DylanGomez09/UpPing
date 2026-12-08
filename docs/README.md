# UpPing — Documentación

Documentación del backend de **UpPing**, app de diagnóstico de red que mide
latencia, pérdida de paquetes y guarda el historial de tests de ping. El test de
red corre en el cliente (Android, iOS y web); este servicio autentica usuarios y
sincroniza los datos entre plataformas.

> Estado verificado contra el código del commit `b728dc6` (`update: backend`),
> versión `1.0.0`, el 2026-10-30.

## Empezá por acá

| Si sos… | Leé en este orden |
|---|---|
| Dev nuevo en el proyecto | [getting-started](getting-started.md) → [architecture](architecture.md) → [development](development.md) |
| Dev de frontend / mobile | [api/README](api/README.md) → [api/auth](api/auth.md) → [api/tests](api/tests.md) |
| Ops / quien despliega | [configuration](configuration.md) → [deployment](deployment.md) → [troubleshooting](troubleshooting.md) |
| Auditoría / seguridad | [auth-and-security](auth-and-security.md) → [deployment](deployment.md) (checklist) |

## Índice

### Guías

- [Primeros pasos](getting-started.md) — levantar el stack y hacer el primer request.
- [Arquitectura](architecture.md) — capas, flujo de un request y dónde va cada cosa.
- [Desarrollo](development.md) — entorno local, migraciones, tests y cómo agregar un endpoint.
- [Configuración](configuration.md) — todas las variables de entorno y sus defaults.
- [Despliegue](deployment.md) — Docker, ECR, App Runner y RDS, con checklist de seguridad.
- [Troubleshooting](troubleshooting.md) — problemas frecuentes y cómo leer los logs.

### Referencia

- [API — convenciones](api/README.md)
- [API — Auth](api/auth.md)
- [API — Tests de ping](api/tests.md)
- [API — Configuración](api/settings.md)
- [API — Perfil](api/users.md)
- [Modelo de datos](data-model.md)
- [Autenticación y seguridad](auth-and-security.md)

### Estado del proyecto

- [Roadmap de diagnostics](diagnostics-roadmap.md) — módulo especificado en
  `UPGRADE.md`, **todavía no implementado**.
- [Changelog](CHANGELOG.md)

## Estado actual en una tabla

| Capacidad | Estado |
|---|---|
| Registro / login / refresh / logout con JWT | ✅ Implementado |
| Rate limiting de login (5/min por IP, en memoria) | ✅ Implementado |
| CRUD de tests de ping + export CSV | ✅ Implementado |
| Configuración por usuario | ✅ Implementado |
| Perfil (`/me`) con contador de tests | ✅ Implementado |
| Logs JSON estructurados | ✅ Implementado |
| Migraciones Alembic | ✅ Implementado (1 migración) |
| Tests de integración (29) | ✅ Implementado |
| Módulo `diagnostics` (ARP, traceroute, portscan, PDF) | ⛔ Solo especificado |
| Inventario de dispositivos (`devices`) | ⛔ Solo especificado |
| Speedtest real de bandwidth | ⛔ Pendiente |
| Rate limiting distribuido | ⛔ Pendiente (es por proceso) |

## Documentos fuente

- `README.md` — resumen del repo y setup rápido.
- `UPGRADE.md` — especificación del módulo `diagnostics` (contratos exactos).
- `openapi.json` — snapshot del OpenAPI generado por la app.

# Roadmap — módulo `diagnostics`

> **Estado: NO implementado.** Este documento resume la especificación de
> `UPGRADE.md` (raíz del repo), que es la fuente de verdad de los contratos. Hoy
> no existen `app/services/`, `app/api/diagnostics.py`,
> `app/schemas/diagnostics.py`, `app/models/device.py`, `reportlab` en
> `requirements.txt` ni tests del módulo.

El frontend ya espera estos endpoints con **nombres de campo exactos**: no
cambiarlos. Todos requieren `Authorization: Bearer <token>` y devuelven
`{"detail": "..."}` en error.

## Endpoints planificados

| Método | Path | Respuesta | Notas |
|---|---|---|---|
| GET | `/diagnostics/arp` | `ArpScanOut` | Escaneo ARP de la subnet local del backend |
| POST | `/diagnostics/traceroute` | `TracerouteOut` | Body `{"target": str}` |
| POST | `/diagnostics/portscan` | `PortscanOut` | Body `{"host": str}` |
| GET | `/diagnostics/bandwidth` | `BandwidthOut` | Latencia agregada + veredicto |
| GET | `/diagnostics/latency-24h` | **array** `LatencyPoint[]` | ~24 puntos, label `"HH:00"` |
| GET | `/diagnostics/loss-slices` | **array** `LossSlice[]` | Valores suman exactamente 100 |
| POST | `/diagnostics/pdf-report` | `PdfReportOut` | Sin body; PDF servido en `/reports/<id>.pdf` |

Advertencia de contrato: `latency-24h` y `loss-slices` devuelven **arrays
directos**, no objetos envueltos (`response_model=list[...]`).

## Contratos resumidos

```json
// GET /diagnostics/arp
{
  "scanned_subnet": "192.168.1.0/24",
  "entries": [{"ip":"192.168.1.1","mac":"AA:BB:CC:DD:EE:FF","hostname":null,"vendor":null,"known":true}],
  "duplicated_ips": ["192.168.1.10 / 192.168.1.10"],
  "unauthorized": [{"ip":"192.168.1.50","mac":"11:22:33:44:55:66","hostname":null,"vendor":null,"known":false}],
  "scanned_at": "2026-09-13T00:00:00+00:00"
}
```

- `duplicated_ips`: un string por IP con >1 MAC, formato exacto
  `"ipA / ipB"` (el front hace `split(" / ")`).
- `known`: la MAC normalizada (`AA:BB:...` mayúsculas) existe en el inventario
  `devices` del usuario.

```json
// POST /diagnostics/traceroute
{
  "target": "8.8.8.8",
  "hops": [{"ttl":1,"ip":"192.168.1.1","hostname":null,"rtt_ms":3,"timed_out":false,"gateway_break":true}],
  "broke_at_hop": null,
  "cause": "unknown",
  "finished_at": "2026-09-13T00:00:00+00:00"
}
```

```json
// POST /diagnostics/portscan
{
  "host": "example.com",
  "ports": [{"port":53,"service":"dns","state":"open"}],
  "scanned_at": "2026-09-13T00:00:00+00:00"
}
```

```json
// GET /diagnostics/bandwidth
{
  "avg_latency_ms": 25.4,
  "bandwidth": {"downlink_mbps":null,"uplink_mbps":null,"activity":"idle","measured_at":"..."},
  "verdict": "ok",
  "message": "Texto corto en español"
}
```

```json
// GET /diagnostics/latency-24h
[{"label":"14:00","ms":42}]

// GET /diagnostics/loss-slices
[{"label":"0%","value":62,"color":"#RRGGBB"}]

// POST /diagnostics/pdf-report
{"report_id":"uuid","title":"UpPing Report","generated_at":"ISO8601","url":"/reports/<id>.pdf"}
```

## Decisiones ya confirmadas en la especificación

1. **Inventario**: tabla nueva `devices` (por usuario), inicialmente vacía. Sin
   CRUD por ahora. `known` = MAC presente en `devices` del usuario.
2. **Modo híbrido con degradación**: `DIAGNOSTICS_MODE` ∈
   `full | hybrid | best-effort`.
   - Con root + `arp-scan`/`nmap` → scan real.
   - Sin privilegios → `ip neigh` (Linux) / `arp -an` (Windows).
   - Traceroute: binario si existe; si no, UDP en Python puro.
3. **Telemetría** (`latency-24h`, `loss-slices`, `bandwidth`) se agrega desde
   `ping_tests` reales del usuario; si no hay datos, placeholder determinista.
4. **Validación de targets**: `traceroute.target` y `portscan.host` deben ser
   públicos (rechazar privados, loopback, link-local, multicast, reservados) →
   `422 {"detail": "Host no permitido (rango interno)"}`. El ARP escanea la
   subnet local porque es su propósito.

## Archivos a crear

| Archivo | Contenido |
|---|---|
| `app/models/device.py` | `Device`: `id`, `user_id` (FK cascade), `mac` (17, index), `hostname`, `created_at`; unique `(user_id, mac)` |
| `app/schemas/diagnostics.py` | `ArpEntry`, `ArpScanOut`, `TracerouteRequest`, `Hop`, `TracerouteOut`, `PortscanRequest`, `PortStatus`, `PortscanOut`, `BandwidthDetail`, `BandwidthOut`, `LatencyPoint`, `LossSlice`, `PdfReportOut` |
| `app/services/diagnostics.py` | `validate_public_target`, `scan_arp`, `run_traceroute`, `scan_ports`, `telemetry_24h`, `loss_slices`, `measure_bandwidth` |
| `app/services/pdf_report.py` | `build_pdf(...)` con `reportlab`; guarda `{REPORT_DIR}/{uuid}.pdf` |
| `app/api/diagnostics.py` | Router `prefix="/diagnostics"` con los 7 endpoints |
| `alembic/versions/*` | Migración de `devices` |
| `tests/test_diagnostics.py` | 10 casos con monkeypatch de las funciones de red |

## Archivos a modificar

- `app/core/config.py`: `DIAGNOSTICS_MODE="hybrid"`,
  `DIAGNOSTIC_PORTS=[53,80,443]`, `TRACEROUTE_MAX_HOPS=20`,
  `DIAGNOSTIC_TIMEOUT_MS=3000`, `REPORT_DIR="./reports"`.
- `app/main.py`: `include_router(diagnostics.router)` y
  `app.mount("/reports", StaticFiles(directory=REPORT_DIR))` (crear el dir al
  arrancar).
- `app/models/__init__.py`: exportar `Device` (necesario para
  `--autogenerate`).
- `requirements.txt`: `reportlab>=4.0`.
- `README.md` y esta doc cuando esté implementado.

## Restricciones de implementación

- Toda operación de red es **bloqueante** → `asyncio.to_thread`; nunca dentro del
  event loop.
- Timeouts acotados (`DIAGNOSTIC_TIMEOUT_MS`, `TRACEROUTE_MAX_HOPS`) para que un
  request no cuelgue el worker.
- Parseo estricto de IPs/hosts con `ipaddress` + `getaddrinfo`.
- No ejecutar comandos con input sin validar (evitar inyección en `subprocess`).
- El PDF se genera en disco: definir limpieza de `reports/` (hoy no está
  especificada).
- En tests, **mockear** las funciones de red: no hacer scans reales en CI.

## Riesgos a resolver antes de producción

- `scan_arp` escanea la red **del servidor**, no la del usuario. En App Runner
  (nube) el resultado no representa la red del cliente; el valor real es en un
  backend on-prem o en el cliente. Definir dónde corre.
- `portscan`/`traceroute` desde la nube pueden ser bloqueados por el proveedor o
  interpretarse como abuso. Considerar rate limiting propio.
- Generar PDFs concurrentemente puede llenar el disco del contenedor (filesystem
  efímero en App Runner): los archivos se pierden en cada deploy.

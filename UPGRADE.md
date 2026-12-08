# UpPing — Plan de implementación: módulo `diagnostics`

> Documento de referencia para implementar el módulo de diagnósticos de red en el
> backend FastAPI. El frontend ya consume estos endpoints (Auth JWT Bearer;
> errores en formato `{"detail": "..."}`). Mantener **exactamente** los nombres de
> campo de cada contrato: el front hace split/parse de los formatos indicados.

---

## Decisiones confirmadas

1. **Inventario ("known")**: crear tabla `devices` nueva (por usuario), vacía por
   ahora. `known` se calcula por MAC presente en la tabla del usuario.
2. **Entorno de red**: híbrido con degradación elegante. Si hay root y
   `arp-scan`/`nmap` presentes → scan real; si no, degradar (tabla `ip neigh` /
   `arp -an`, traceroute UDP en Python puro) sin romper el contrato. Flag
   `DIAGNOSTICS_MODE` ("full" | "hybrid" | "best-effort").
3. **Telemetría (latency-24h, loss-slices, bandwidth)**: agregada desde
   `ping_tests` reales del usuario autenticado; con placeholder determinista
   cuando no hay datos.
4. **Validación de targets**: bloquear rangos no públicos para
   `traceroute.target` y `portscan.host` → `422`. El ARP escanea la subnet local
   (es su propósito) y el traceroute puede reportar el gateway interno en sus
   hops.

---

## Contratos EXACTOS (no cambiar nombres de campo)

TODOS requieren `Authorization: Bearer <token>`. GET sin params. POST con body
JSON.

### 1) `GET /diagnostics/arp` → 200
```json
{
  "scanned_subnet": "192.168.1.0/24",
  "entries": [
    {"ip": "192.168.1.1", "mac": "AA:BB:CC:DD:EE:FF", "hostname": null,
     "vendor": null, "known": true}
  ],
  "duplicated_ips": ["192.168.1.10 / 192.168.1.10"],
  "unauthorized": [
    {"ip": "192.168.1.50", "mac": "11:22:33:44:55:66", "hostname": null,
     "vendor": null, "known": false}
  ],
  "scanned_at": "2026-09-13T00:00:00+00:00"
}
```
- ARP scan real del subnet local del host backend.
- `known` = dispositivo autorizado (inventario). El front marca
  `unauthorized = !known`.
- `duplicated_ips`: cada string **exactamente** `"ipA / ipB"` (separador
  `" / "`). El front hace `split`. Un string por IP con >1 MAC distinto.

### 2) `POST /diagnostics/traceroute` body `{"target": str}` → 200
```json
{
  "target": "8.8.8.8",
  "hops": [
    {"ttl": 1, "ip": "192.168.1.1", "hostname": null, "rtt_ms": 3,
     "timed_out": false, "gateway_break": true}
  ],
  "broke_at_hop": null,
  "cause": "unknown",
  "finished_at": "2026-09-13T00:00:00+00:00"
}
```
- TTL incremental (ICMP traceroute). `ip` null + `timed_out` true = sin respuesta.
- `gateway_break` = true en el primer salto (gateway/router local).

### 3) `POST /diagnostics/portscan` body `{"host": str}` → 200
```json
{
  "host": "example.com",
  "ports": [
    {"port": 53, "service": "dns", "state": "open"},
    {"port": 80, "service": "http", "state": "open"},
    {"port": 443, "service": "https", "state": "blocked"}
  ],
  "scanned_at": "2026-09-13T00:00:00+00:00"
}
```
- Prueba silenciosa DNS + TCP(80) + HTTPS(443) + puertos configurados.
- `state`: `open` | `closed` | `blocked`.

### 4) `GET /diagnostics/bandwidth` → 200
```json
{
  "avg_latency_ms": 25.4,
  "bandwidth": {
    "downlink_mbps": null, "uplink_mbps": null,
    "activity": "idle", "measured_at": "2026-09-13T00:00:00+00:00"
  },
  "verdict": "ok",
  "message": "Texto corto explicando el veredicto (puede ir en español)"
}
```
- `verdict`: `ok` | `warning` | `critical`.

### 5) `GET /diagnostics/latency-24h` → 200 (array directo, no envuelto)
```json
[{"label": "14:00", "ms": 42}]   // ~24 puntos, 1 por hora
```

### 6) `GET /diagnostics/loss-slices` → 200 (array directo, no envuelto)
```json
[{"label": "0%", "value": 62, "color": "#RRGGBB"}]   // valores suman 100
```

### 7) `POST /diagnostics/pdf-report` (sin body) → 200
```json
{"report_id": "uuid", "title": "UpPing Report", "generated_at": "ISO8601", "url": "/reports/<id>.pdf"}
```
- PDF con: latencia-24h, loss-slices, ARP, bandwidth, traceroute, portscan.
- `url` = endpoint estático real para descargar el PDF (montar `StaticFiles`).

---

## Archivos nuevos

### `app/models/device.py`
Inventario de dispositivos autorizados del usuario.

```python
class Device(Base):
    __tablename__ = "devices"
    id: Mapped[uuid.UUID] = mapped_column(Uuid, primary_key=True, default=uuid.uuid4)
    user_id: Mapped[uuid.UUID] = mapped_column(
        ForeignKey("users.id", ondelete="CASCADE"), index=True, nullable=False
    )
    mac: Mapped[str] = mapped_column(String(17), index=True, nullable=False)   # normalizada: AA:BB:CC:...
    hostname: Mapped[str | None] = mapped_column(String(255), nullable=True)
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), server_default=func.now(), nullable=False
    )
    # __table_args__ = (UniqueConstraint("user_id", "mac", name="uq_device_user_mac"),)
    user: Mapped["User"] = relationship(back_populates="devices")  # o relación unidireccional simple
```
- Sin CRUD por ahora (se deja vacía). Relación opcional en `User`.

### `app/schemas/diagnostics.py` — modelos Pydantic v2 (solo contratos)
- `ArpEntry`: `ip: str`, `mac: str`, `hostname: str | None`, `vendor: str | None`, `known: bool`
- `ArpScanOut`: `scanned_subnet: str`, `entries: list[ArpEntry]`, `duplicated_ips: list[str]`, `unauthorized: list[ArpEntry]`, `scanned_at: datetime`
- `TracerouteRequest`: `target: str`
- `Hop`: `ttl: int`, `ip: str | None`, `hostname: str | None`, `rtt_ms: int | None`, `timed_out: bool`, `gateway_break: bool | None`
- `TracerouteOut`: `target: str`, `hops: list[Hop]`, `broke_at_hop: int | None`, `cause: Literal["local", "provider", "unknown"]`, `finished_at: datetime` (~ str ISO)
- `PortscanRequest`: `host: str`
- `PortStatus`: `port: int`, `service: str`, `state: Literal["open", "closed", "blocked"]`
- `PortscanOut`: `host: str`, `ports: list[PortStatus]`, `scanned_at: datetime`
- `BandwidthDetail`: `downlink_mbps: float | None`, `uplink_mbps: float | None`, `activity: Literal["idle", "download", "upload", "saturated"]`, `measured_at: datetime`
- `BandwidthOut`: `avg_latency_ms: float`, `bandwidth: BandwidthDetail`, `verdict: Literal["ok", "warning", "critical"]`, `message: str`
- `LatencyPoint`: `label: str`, `ms: int`
- `LossSlice`: `label: str`, `value: int`, `color: str`
- `PdfReportOut`: `report_id: str`, `title: str`, `generated_at: datetime`, `url: str | None`
- Timestamps serializados en ISO 8601 (FastAPI/Pydantic lo hace).

### `app/services/diagnostics.py` — lógica de red (función por operación)
- Las operaciones de red son bloqueantes → ejecutarlas con `asyncio.to_thread`
  para no bloquear el event loop de uvicorn.
- Timeouts acotados y parse estricto de argumentos (validar IPs/hosts).
- No permitir hosts internos salvo lo necesario (ver validación).

**`validate_public_target(value: str) -> str`**
- Si parsea como IP (`ipaddress.ip_address`): exigir dirección global
  (rechazar private, loopback, link-local, multicast, reserved, unspecified, non-global v6).
- Si es hostname: rechazar literales de IP; resolver con `socket.getaddrinfo` y
  rechazar si **alguna** dirección resuelta no es global, o sin registros → `422`.
- Error: `HTTPException(422, detail="Host no permitido (rango interno)" )` (mensaje en español).

**`scan_arp(db, user) -> ArpScanOut`**
1. Descubrir subnet local:
   - Linux: `ip -o -f inet addr show` (parse). Fallback: `/proc/net/route` (parse de reachable).
   - Si no se puede determinar subnet → usar tabla ARP del sistema + IP propia.
2. Según `DIAGNOSTICS_MODE`:
   - `full` / privilegiado con `arp-scan` (`arp-scan --interface <iface> <cidr>`) o
     `nmap -sn -PR <cidr>` → scan real; parsear IP/MAC y `vendor` (arp-scan lo da).
   - `hybrid` / `best-effort`: `ip neigh` (Linux) o `arp -an` (Windows) → leer cache
     ARP del sistema (incluir IP propia y gateway si aparece).
3. `known` = `mac` normalizada (upper, `:` separador) existe en `devices` del usuario.
4. `duplicated_ips`: agrupar por IP; para cada IP con >1 MAC distinto, string
   `f"{ip} / {ip}"` — **exactamente** ese formato (split por `" / "` en el front).
5. `unauthorized` = entradas con `known=false` (misma estructura `ArpEntry`).

**`run_traceroute(target) -> TracerouteOut`**
- UDP traceroute en Python puro: `socket(AF_INET, SOCK_DGRAM)`,
  `setsockopt(IP_TTL, ttl)`, dest port `33434 + ttl ± 2`, 3 probes/salto.
  - RTT medido por probe. ICMP `time exceeded` → hop intermedio;
    `destination unreachable (port)` desde la IP objetivo → destino alcanzado.
    `socket.timeout` → `timed_out=True`, `ip=None`.
  - Modi híbrido: si `traceroute` binario presente y `DIAGNOSTICS_MODE != "best-effort"`,
    correr `traceroute -n -m <max_hops> -q 3 -w 2 <target>` via subprocess y parsear.
- Max hops: `TRACEROUTE_MAX_HOPS` (default 20). Timeout por probe:
  `DIAGNOSTIC_TIMEOUT_MS` (default 3000). Tiempo total acotado.
- `hostname`: reverse DNS (`socket.gethostbyaddr`) en hops que responden; `None` si falla.
- `gateway_break=True` en el primer salto que responde.
- `broke_at_hop` = índice del primer hop con `timed_out` que corta la cadena
  (si el target no se alcanza). `None` si completa o ambiguo.
- `cause`: `"local"` si corta en hop 1; `"provider"` si corta en hop >1;
  `"unknown"` si completa/sin corte.

**`scan_ports(host) -> PortscanOut`**
- Puerto `53` ("dns"): resolución silenciosa `socket.getaddrinfo(host)` →
  `open` si resuelve, `blocked` si falla.
- Conectores TCP a 80, 443 y `DIAGNOSTIC_PORTS` extras, con timeout
  `DIAGNOSTIC_TIMEOUT_MS`:
  - connect ok → `open`
  - `ConnectionRefusedError` (RST) → `closed`
  - tiempo agotado / sin respuesta → `blocked`
- `service`: `socket.getservbyport` con fallback a mapa `{53: "dns", 80: "http", 443: "https", 22: "ssh", ...}`.

**`telemetry_24h(user, db) -> list[LatencyPoint]`** — `GET /diagnostics/latency-24h`
- Consultar `PingTest` del usuario con `ran_at >= now - 24h`.
- Agrupar en 24 buckets por hora (label `"HH:00"`), `ms = int(round(avg_latency_ms))`.
- Buckets vacíos → `ms = 0` (placeholder determinista).
- Sin datos en absoluto → placeholder determinista (24 puntos, onda estable).

**`loss_slices(user, db) -> list[LossSlice]`** — `GET /diagnostics/loss-slices`
- Consultar `PingTest` del usuario en ventana (últimas 24h o 7d; elegir 24h).
- Rangos de `loss_percent`: `0`, `1-10`, `11-50`, `51-100` → labels legibles
  (ej. `"0%"`, `"1-10%"`, ...).
- `value` = porcentaje de tests en cada rango; redondear con método del resto
  mayor para garantizar **suma exacta = 100**.
- `color` hex por rango (paleta fija).
- Sin datos → placeholder determinista que suma 100.

**`measure_bandwidth(user, db) -> BandwidthOut`** — `GET /diagnostics/bandwidth`
- `avg_latency_ms`: promedio de tests recientes del usuario (últimos 100 o 24h).
  Sin datos → valor determinista.
- `downlink_mbps` / `uplink_mbps`: `None` (por ahora; speedtest real es futuro).
- `activity`: derivado de latencia/media recientes → `"idle"` (baja actividad)
  o `"saturated"` (muchos tests seguidos). El resto de valores reservados.
- `verdict` (umbrales): latencia alta o pérdida → `critical`; media-alta →
  `warning`; si no → `ok`.
- `message`: texto corto en español explicando el veredicto.

### `app/services/pdf_report.py` — generación del PDF
- Dep: `reportlab` (pur Python, sin librerías de sistema).
- `build_pdf(sections: ...) -> Path`:
  - Título + timestamp. Secciones: latencia-24h (line/polyline), loss-slices
    (pie), tabla ARP, bandwidth, traceroute (tabla de hops), portscan (tabla de
    puertos).
  - Guarda como `{REPORT_DIR}/{report_id}.pdf` con `report_id = uuid.uuid4().hex`.
- Devuelve `(report_id, path)`.

### `app/api/diagnostics.py` — router
```python
router = APIRouter(prefix="/diagnostics", tags=["diagnostics"])
```
Todos con `user: CurrentUser` (dependency `app.api.deps`), errores `{"detail": ...}`:

| Método | Path | Notas |
|---|---|---|
| GET | `/arp` | sin params |
| POST | `/traceroute` | body `TracerouteRequest`; validar target |
| POST | `/portscan` | body `PortscanRequest`; validar host |
| GET | `/bandwidth` | sin params |
| GET | `/latency-24h` | **array directo** de `LatencyPoint` (no envuelto) |
| GET | `/loss-slices` | **array directo** de `LossSlice` (no envuelto) |
| POST | `/pdf-report` | sin body; retorna `PdfReportOut` |

- `response_model` con los schemas del contrato (FORZAR forma exacta).
- Vistas que retornan arrays directos: usar `response_model=list[LatencyPoint]`
  y `list[LossSlice]` (¡no envolver!).

### `app/main.py` — wiring
- Importar y `app.include_router(diagnostics.router)`.
- Montar reportes estáticos:
  `app.mount("/reports", StaticFiles(directory=app_settings.REPORT_DIR), name="reports")`
  (crear el directorio si no existe al arrancar).

---

## Archivos a modificar

- `app/core/config.py`:
  - `DIAGNOSTICS_MODE: str = "hybrid"` (full | hybrid | best-effort)
  - `DIAGNOSTIC_PORTS: list[int] = [53, 80, 443]`
  - `TRACEROUTE_MAX_HOPS: int = 20`
  - `DIAGNOSTIC_TIMEOUT_MS: int = 3000`
  - `REPORT_DIR: str = "./reports"`
- `requirements.txt`: agregar `reportlab>=4.0`.
- `alembic/versions/*`: migración autogenerada de `devices`
  (`alembic revision --autogenerate -m "add devices table"`; revisarla a mano).
- `README.md`: documentar los 7 endpoints (opcional, al final).

---

## Concurrencia y timeouts (seguridad)

- Toda operación de red bloqueante va en `asyncio.to_thread` / executor.
- `DIAGNOSTIC_TIMEOUT_MS` acota cada probe/connect.
- `TRACEROUTE_MAX_HOPS` y puertos de portscan acotan el trabajo total.
- Parse estricto: IP/host validado con `ipaddress` + `getaddrinfo`; rangos
  privados/loopback/link-local/multicast/reservados → `422 {"detail": "..."}`.
- No se exponen secretos ni logs de credenciales. Operaciones privilegiadas de red.

---

## Tests (`tests/test_diagnostics.py`)

Usar el patrón existente de `tests/` (`conftest.py`, `register_user`,
`auth_headers`). **Monkeypatch** las funciones de `app.services.diagnostics`
(no correr operaciones de red reales en CI):

1. 401 sin token en los 7 endpoints.
2. `GET /arp` → 200, forma exacta (`scanned_subnet/entries/duplicated_ips/unauthorized/scanned_at`).
3. `duplicated_ips` → formato `"ipA / ipB"` (dentro del string el separador `" / "`).
4. `known`: insertar fila en `devices` → `known=true` para esa MAC; sin fila → `false`.
5. `POST /traceroute` → 200 con contrato; target privado → 422 (validación real).
6. `POST /portscan` → 200; host privado → 422.
7. `GET /bandwidth` → 200 con `verdict/message` presentes.
8. `GET /latency-24h` → 24 puntos, array directo, labels `HH:00`.
9. `GET /loss-slices` → valores suman 100.
10. `POST /pdf-report` → 200, `report_id` + `url`, archivo creado en `REPORT_DIR`.

---

## Verificación final

```bash
docker compose up -d db
.\.venv\Scripts\activate
pytest -v
```
- Smoke manual (fuera de CI) de `scan_arp` / traceroute / portscan contra el host
  real para validar el pipeline con degradación (recordar: en Windows
  `arp -a`; en Linux root + arp-scan/nmap = scan real).

---

## Notas / pendientes confirmados

- `latency-24h`: buckets sin datos → `ms=0` (placeholder determinista).
- `pdf-report`: `url` será real (`/reports/{report_id}.pdf`), montado estáticamente, no `None`.
- Seeds futuros (no incluidos): CRUD de `devices` y speedtest real de
  download/upload para `bandwidth`.
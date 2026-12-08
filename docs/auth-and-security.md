# Autenticación y seguridad

Implementación actual en `app/core/security.py`, `app/core/rate_limit.py`,
`app/api/deps.py` y `app/api/auth.py`.

## Contraseñas

- Hash con **bcrypt** vía `passlib` (`CryptContext(schemes=["bcrypt"])`).
- `bcrypt` está **pinneado a `4.0.1`** en `requirements.txt` por
  incompatibilidad de `passlib 1.7.4` con `bcrypt >= 4.1` (warning de
  `__about__`).
- Nunca se loguea ni se devuelve la password ni el hash.
- Política mínima: 8 caracteres, máximo 128. No hay requisitos de complejidad ni
  verificación de contraseñas filtradas.

## JWT

Firmados con **HS256** (`JWT_SECRET` compartido). Claims:

| Claim | Valor |
|---|---|
| `sub` | UUID del usuario (string) |
| `type` | `"access"` o `"refresh"` |
| `iat` | emisión (UTC) |
| `exp` | expiración (UTC) |
| `jti` | solo en refresh: `uuid4().hex`, correlaciona con `refresh_tokens.jti` |

### Access token

- Vida: `JWT_EXPIRATION` minutos (**30** por defecto).
- **Stateless**: no se puede revocar antes de expirar. No hay blacklist.
- La única validación extra es que el usuario exista en la DB
  (`get_current_user`), por lo que borrar al usuario corta el acceso al instante.

### Refresh token

- Vida: `REFRESH_TOKEN_EXPIRATION_DAYS` días (**30** por defecto).
- **Con estado**: cada token tiene una fila en `refresh_tokens`.
- Se **rota** en cada `POST /auth/refresh`: se marca `revoked_at` en el viejo y
  se emite un par nuevo.
- `POST /auth/logout` revoca el token indicado (idempotente).
- Un refresh token robado y ya usado queda inválido (rotación), pero no hay
  detección de reutilización que invalide toda la familia de tokens.

```mermaid
sequenceDiagram
    participant C as Cliente
    participant A as /auth
    participant DB as refresh_tokens

    C->>A: login(email, password)
    A->>DB: INSERT (jti, expires_at)
    A-->>C: access + refresh
    C->>A: refresh(refresh_token)
    A->>DB: SELECT jti → valida revoked_at/expires_at
    A->>DB: UPDATE revoked_at = now()
    A->>DB: INSERT nuevo (jti)
    A-->>C: access + refresh nuevos
```

## Rate limiting

- Implementación: `RateLimiter` con `dict[str, list[float]]` y `threading.Lock`.
- Aplica **solo a `POST /auth/login`**.
- Clave: IP del cliente. Se prefiere `X-Forwarded-For` (primer valor) y se cae a
  `request.client.host`.
- Límites: `LOGIN_MAX_ATTEMPTS` por `LOGIN_WINDOW_SECONDS` (5 / 60 s).
- Respuesta 429 con `Retry-After` en segundos.

Limitaciones conocidas:

1. **Por proceso**: con N réplicas cada una permite 5/min → límite efectivo
   N×5. Un reinicio limpia los contadores.
2. **`X-Forwarded-For` es spoofable** si el API está expuesto directamente: un
   atacante puede rotar el header y evadir el límite. Solo es confiable detrás
   de un proxy que lo sobrescriba (App Runner / ALB).
3. La memoria crece con cada IP distinta vista (no hay TTL de claves ni purga de
   entradas vacías).
4. Solo cubre login: `register`, `refresh` y el resto de endpoints no están
   limitados.

Para producción multi-réplica: mover a Redis (o al WAF/API Gateway) y limitar
también `register` y `refresh`.

## CORS

`CORSMiddleware` con `allow_origins=CORS_ORIGINS`,
`allow_credentials=True`, `allow_methods=["*"]`, `allow_headers=["*"]`.

- Default: `["http://localhost:3000"]`.
- `docker-compose.yml`: agrega `http://localhost:8081` (Expo/React Native web).
- `apprunner-config.json`: `["*"]` — **incompatible con `allow_credentials`**
  según la spec de CORS (el navegador rechaza el wildcard cuando hay
  credenciales). Además, abrir CORS a cualquier origen es riesgoso. Usar la
  lista explícita de dominios del front.

## Superficie de exposición

| Tema | Estado |
|---|---|
| HTTPS | No en la app; depende del proxy (App Runner lo termina) |
| Security headers (HSTS, CSP, etc.) | No configurados |
| Límite de tamaño de body | No configurado (default de uvicorn) |
| `JWT_SECRET` | Default inseguro en código y en `docker-compose.yml`; en App Runner es un valor del config |
| Credenciales de DB | En `apprunner-config.json` en texto plano (archivo sin trackear) |
| Secretos en logs | No se loguean bodies ni headers de auth |
| SQL injection | Mitigado por ORM/parámetros; no hay SQL armado con input |
| Enumeración de usuarios | Login devuelve el mismo 401 para email inexistente y password incorrecta ✅; `register` revela si un email existe (409) |

## Recomendaciones priorizadas

1. Sacar `JWT_SECRET`, `DATABASE_URL` y demás secretos de
   `apprunner-config.json`; usar Secrets Manager / SSM y variables del servicio.
2. Fijar una lista explícita de orígenes en `CORS_ORIGINS` (sin `*`).
3. Exigir un `JWT_SECRET` de ≥ 32 bytes sin default: fallar al arrancar si falta
   o es el placeholder.
4. Mover el rate limit a un store compartido y ampliarlo a `register`/`refresh`.
5. Agregar endpoint de cambio de contraseña (hoy no existe) y, opcionalmente,
   invalidar todos los refresh tokens del usuario al cambiarla.
6. Rotar las credenciales de RDS que estuvieron en texto plano.
7. Considerar un job de purga de `refresh_tokens` expirados/revocados.

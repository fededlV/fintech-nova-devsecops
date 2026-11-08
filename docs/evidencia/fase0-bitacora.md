# Bitácora de la Fase 0 — Validaciones de Entorno (Grupo 16)

Registro de trabajo para retomar la Fase 0 en otra sesión. Complementa el checklist de [`docs/PLAN.md`](../PLAN.md) (fuente de verdad del estado de cada tarea) y las decisiones de [`docs/ESPECIFICACION.md`](../ESPECIFICACION.md) → *Preguntas abiertas*.

## Sesión 2026-11-07

### 1. Resolución de las Preguntas abiertas

El equipo resolvió las preguntas abiertas de `docs/ESPECIFICACION.md` (commit `72ca616`). Una auditoría posterior detectó inconsistencias, que se corrigieron en el commit `ce0d0a8`:

| Bloqueante | Corrección |
|---|---|
| `cytopia/yamllint:1.35.1` no existe en Docker Hub (el repositorio solo publica `1`, `1.26` y `latest`) | Se fija `pipelinecomponents/yamllint:0.35.0`, que incluye yamllint 1.37.1 (verificado con `yamllint --version`) |
| El healthcheck de `api-clientes` y el job `lint-python` seguían usando `python:3.11-slim` | Se alinean con `python:3.12-slim` |
| El healthcheck de `api-facturas` usaba `eclipse-temurin:21-jre` | Se alinea con `eclipse-temurin:21-jre-alpine` |
| `lint-dotnet` decía "`sdk:8.0` (o `10.0`)" | Se fija `mcr.microsoft.com/dotnet/sdk:10.0` |
| `gitlab-ci-ejemplo.yml` figuraba como base "canónica" | Pasa a ser solo una plantilla estructural: tiene `allow_failure: true`, `:latest` y no ejecuta `docker logout` |
| La tarea 0.6 describía el pipeline v2.1 descartado | Se define la base nueva del pipeline de diagnóstico |

Verificación: se comprobó con `docker manifest inspect` que existen todos los tags fijados de runtimes y herramientas (`trivy:0.75.0`, `semgrep:1.100.0`, `hadolint:v2.15.1`, `gitleaks:v8.30.1`, `golang:1.27-alpine`, `node:24-alpine`, `nginx:1.30-alpine`, `alpine:3.24`, `eclipse-temurin:21-jre-alpine`, `python:3.12-slim`, `dotnet/aspnet:10.0` y `mariadb:11.8.9-ubi9`).

### 2. Estado de las tareas de la Fase 0

| Tarea | Estado | Evidencia o pendiente |
|---|---|---|
| 0.1 Gitleaks sobre el historial | ✅ Cerrada | `gitleaks:v8.30.1 git --log-opts="--all" --redact` → `no leaks found`, exit 0 (commit `62aead6`). El `.env` real nunca fue commiteado. |
| 0.2 Digests y `:parte1` | ✅ Cerrada | [`parte1-digests.md`](parte1-digests.md) |
| 0.3 Tokens de Docker Hub | 🟡 Creados | `DOCKERHUB_TOKEN_RW` y `DOCKERHUB_TOKEN_RO` están guardados en el `.env` local (ignorado por Git). **Falta:** probar `docker login --password-stdin` con ambos y confirmar que están cargados en GitLab. |
| 0.4 Versiones de runtime | ✅ Cerrada | Tabla I.4 y correcciones de la sección 1 |
| 0.5 Ramas, variables y token | 🟡 Parcial | Ver detalle abajo |
| 0.6 Pipeline de diagnóstico | 🟡 En ejecución | Push de `4a72d55` a `test/fase0-diagnostico`. **Falta:** registrar las líneas `RESULT:` de cada job. |
| 0.7 Puerta del puerto 22 hacia AWS | 🟡 En ejecución | Lo resuelve el job `diag-aws-gate`. **Falta:** leer el resultado, actualizar `ADR-007` y borrar la EC2 de prueba. |

#### Detalle de la tarea 0.5

- **Hecho:**
  - `develop` está protegida en GitLab.
  - `DB_USER`, `DB_PASSWORD` y `MYSQL_ROOT_PASSWORD` están cargadas con `Environment scope = staging`. Se renombraron desde `STAGING_*` para usar el mismo nombre por entorno (opción A).
  - `GITLAB_API_TOKEN` está guardado en la máquina local, fuera del repositorio.
- **Hallazgo:** el GitLab del LabSys **soporta Environment Scope** en variables. Se descarta el plan B de prefijos `STAGING_*`/`PROD_*`.
- **Pendiente:**
  - Confirmar la protección de `main` y de los tags `v*`.
  - Confirmar la carga de `DOCKERHUB_USER`, `DOCKERHUB_TOKEN_RW` y `DOCKERHUB_TOKEN_RO`.
  - Cargar `WEB_HTTPS_PORT` (scope `staging`) con el puerto que `diag-staging-vm` informe libre.
  - En la Fase 4: `EC2_IP`, `SSH_PRIVATE_KEY` y las variables de base de datos con scope `production`.
- **Regla operativa:** una variable con scope `staging` solo llega a jobs que declaran `environment: name: staging`.

### 3. Pipeline de diagnóstico (`test/fase0-diagnostico`, commit `4a72d55`)

Rama temporal que **no se mergea**. Toma la estructura de `gitlab-ci-ejemplo.yml` y respeta las reglas de `CLAUDE.md`: guardas fail-fast, imagen `$CI_REGISTRY/fase0-diag-$ALUMNO:$CI_COMMIT_SHORT_SHA`, sin `allow_failure`, sin `:latest`, `DOCKER_CONFIG` por job y `docker logout` en `after_script`.

| Job | Tarea | Qué responde |
|---|---|---|
| `diag-aws-gate` | 0.7 | Prueba TCP 22 y 443 y handshake SSH (`ssh-keyscan`) hacia `EC2_TEST_IP`. Informa la IP de salida del laboratorio y termina en `GATE PORT 22 = PASS/FAIL` |
| `diag-network` | 0.6 (1) | Matriz de conectividad saliente (Parte V.1.A.2) y TLS del registry con y sin `CA_CERTIFICATE` |
| `diag-registry-seed` | 0.6 (2) | Push con nombre plano y sufijo `-grupo16` |
| `diag-trivy-registry` | 0.6 (3) | Autenticación y TLS de Trivy contra `$CI_REGISTRY`; necesidad de `CA_CERTIFICATE`; descarga de las bases de datos desde ECR |
| `diag-environment-verify` | 0.6 (4) | Soporte de `action: verify` y qué variables llegan (solo `set`/`unset`, nunca el valor) |
| `diag-trivy-config` | 0.6 (5) | Alcance real de `trivy config` |
| `diag-staging-vm` | 0.6 (6) | Contexto del runner SSH, puertos libres entre 8416 y 8420, recursos y `docker login` desde la VM |

Interpretación de las pruebas TCP: `OPEN` significa alcanzable con servicio escuchando; `REFUSED`, alcanzable pero sin servicio; `FILTERED`, timeout (el firewall descarta el tráfico); `ERROR`, falla de DNS u otro error.

Validación local previa al push: yamllint sin errores, y la clasificación de las pruebas se probó en `alpine:3.24` con los cuatro casos. Se corrigió el paquete `openssh-keyscan`, que no existe en Alpine 3.24, por `openssh-client-default`.

**Condiciones para que `diag-aws-gate` reciba `EC2_TEST_IP`:**
- Si la variable es `Protected`, hay que proteger temporalmente la rama de diagnóstico.
- Su scope tiene que ser `*`, porque el job no declara ningún entorno.
- Alternativa: pasarla al lanzar el pipeline desde *Build → Pipelines → Run pipeline*.

### 4. Infraestructura temporal en AWS (borrar al terminar)

- Instancia EC2 de prueba, con su IP pública cargada en la variable de GitLab `EC2_TEST_IP`.
- Security Group de prueba con reglas de entrada TCP 22 y TCP 443 desde `0.0.0.0/0`, abiertas solo para el diagnóstico.
- Al obtener el resultado de `diag-aws-gate`: terminar la instancia, borrar el Security Group y borrar la variable `EC2_TEST_IP`.

### 5. Próximos pasos (en orden)

1. Leer las líneas `RESULT:` del pipeline de diagnóstico y registrarlas en `docs/ESPECIFICACION.md` (matriz V.1.A.2, `CA_CERTIFICATE`, `action: verify`, puerto libre).
2. Según `GATE PORT 22`, actualizar [`ADR-007`](../adr/ADR-007.md): `Aceptado` con SSH directo, o consultar a la cátedra si da `FAIL`.
3. Cargar `WEB_HTTPS_PORT` y completar los pendientes de la tarea 0.5.
4. Probar el login con los tokens de Docker Hub para cerrar la tarea 0.3.
5. Marcar las tareas 0.3, 0.5, 0.6 y 0.7 en `docs/PLAN.md` y la Fase 0 como `Completada`.
6. Hacer push de `docs/fase0-resoluciones` y abrir un MR hacia `develop`.

### 6. Pendientes menores (no bloquean)

- `docs/MEJORAS.md` está referenciado pero no existe; el contenido equivalente está en `doc_mejoras_opc.md`, en la raíz.
- La fecha de EOL de MariaDB 11.8 que figura ("2030") es dudosa: el LTS comunitario dura alrededor de 3 años. La URL citada no apunta a la política de soporte.
- Python 3.12 está en fase de solo parches de seguridad; no corresponde decir "soporte activo".
- Hay que confirmar en la Fase 1 que el `wget` de BusyBox en `nginx:1.30-alpine` soporte HTTPS y que NGINX pueda abrir el puerto 443 sin ser root.
- `env.example` contiene contraseñas de ejemplo (`apppass`, `root_password`); nunca deben reutilizarse en GitLab.

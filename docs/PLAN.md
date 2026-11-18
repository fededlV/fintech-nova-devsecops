# Plan Operativo de Trabajo (Camino Mínimo) — TP Parte 2 (Grupo 16 — FinTech Nova)

> [!IMPORTANT]
> **Fuente normativa:** [`docs/ESPECIFICACION.md`](ESPECIFICACION.md) (basada en `v2.3`).
> **Convención de responsables:**
> - **`[CC]`**: Claude Code (código, `.gitlab-ci.yml`, `Dockerfile`, scripts y documentación).
> - **`[YO]`**: Integrante del equipo (UI de GitLab, Docker Hub, consola de AWS Academy, consultas a docentes, capturas y demo).
> - **`[CC→YO]`**: Claude Code prepara el artefacto/script/job y un integrante lo ejecuta o valida en el entorno real (runners del laboratorio, Docker Hub o AWS).
>
> **Reglas de avance:**
> 1. Una tarea por vez, en una rama propia, con commits chicos.
> 2. Ninguna casilla se marca `[x]` sin haber cumplido y registrado su **criterio de cumplimiento verificable**.
> 3. No avanzar a la **Fase 4** hasta que la **Fase 3** esté en verde de punta a punta y la puerta de decisión de conectividad SSH (puerto 22) de la **Fase 0** esté resuelta.

---

## Ruta Incremental de Implementación

Para reducir el riesgo de depurar múltiples componentes a la vez, la construcción del pipeline (Fases 1 a 3) sigue esta secuencia incremental obligatoria:

1. **Etapa Incremental A — Corte vertical mínimo con 1 solo servicio en Staging:**
   - Una vez cerradas las verificaciones de la Fase 0 y el saneamiento de la Fase 1, configurar en `.gitlab-ci.yml` un circuito mínimo de punta a punta para **un único servicio** (`web`): `build-images` (1 servicio) → `scan-images` (1 servicio) → `deploy-staging` → `verify-staging` (contra `/` en `docker-alumnos01:$WEB_HTTPS_PORT`).
   - **Despliegue parcial:** Como solo existe la imagen de `web`, se usa `docker compose pull web` y `docker compose up -d --no-deps web`. Se prueba en `develop`, la rama de integración protegida (tarea 0.5), sin integrar cambios incompletos en `main`.
   - **Verificación de corte vertical:** Confirmar autenticación contra `$CI_REGISTRY`, esquema `$CI_REGISTRY/web-grupo16:$CI_COMMIT_SHORT_SHA`, funcionamiento de `CA_CERTIFICATE` si corresponde, despliegue en `ssh-docker-alumnos01` y respuesta HTTP `200` en `verify-staging`.
2. **Etapa Incremental B — Extensión a los 7 servicios en Staging:**
   - **Prerrequisito bloqueante (Tarea 2.4):** El pre-scan local del 2026-11-10 detectó que 5 de las 6 imágenes restantes (`api-tarjetas`, `api-clientes`, `api-pagos`, `api-facturas`, `db`) fallan el gate de `scan-images` con vulnerabilidades CRITICAL/HIGH con parche (solo `api-transacciones` pasa). Antes de ampliar la matriz en el pipeline, se ejecuta la **Tarea 2.4** para remediar cada imagen de forma individual (mediante actualización de dependencias/bases o excepciones justificadas en `.trivyignore.yaml`), asegurando que las 6 imágenes pasen el gate en local. **Completada el 2026-11-10:** las 6 imágenes pasan el gate sin excepciones.
   - **Extensión del pipeline (Tareas 2.2 y 3.2):** Con las 6 imágenes remediadas y el script `cleanup-old-images.sh` listo (Tarea 3.1), ampliar `build-images` y `scan-images` a la matriz completa de **7 servicios** (`web`, `db`, `api-clientes`, `api-pagos`, `api-facturas`, `api-transacciones`, `api-tarjetas`) y extender `verify-staging` a los **6 endpoints** (`/` y los 5 `/api/*` que consultan MariaDB).
3. **Etapa Incremental C — Incorporación de los controles estáticos uno por uno antes del build:**
   - Activar y validar cada gate estático de a uno por vez antes de pasar al siguiente. Cada uno se declara con `needs: []` y se agrega a los `needs:` de `build-images`:
     1. `lint-yaml` (`yamllint` + `scripts/validate-compose-policy.sh`)
     2. `lint-dockerfiles` (`hadolint` sobre los 7 `Dockerfile`)
     3. `lint-code` (linters de las 6 tecnologías del stack)
     4. `secret-detection` (Gitleaks con `GIT_DEPTH: 0`)
     5. `sast-semgrep` (Semgrep reporte JSON + gate `ERROR`)
     6. `sca-dependencies` (`trivy fs` reporte + gate)
     7. `iac-misconfig` (`trivy config` sobre los 7 `Dockerfile`)
4. **Etapa Incremental D — Promoción a Docker Hub (`fededlv`) y Producción en AWS EC2 (Fase 4):**
   - Con todo el circuito de Staging y los 7 gates estáticos en verde, habilitar `promote-images` (sin `:latest`), `scripts/actualizar-variables-sesion.sh`, `deploy-production`, `verify-production` y la prueba de rollback.

### Orden de ejecución de las tareas

La Ruta Incremental define el orden real de trabajo, aunque las tareas estén agrupadas por fase. Las tareas 2.2 y 3.2 avanzan juntas en las Etapas A y B, y se marcan `[x]` solo al cumplir su criterio completo. La Tarea 2.4 es prerrequisito bloqueante para ampliar la matriz en la Etapa B: debe completarse antes de extender `build-images`, `scan-images`, `deploy-staging` y `verify-staging` a los 7 servicios.

| Orden | Etapa | Tareas | Alcance |
|---|---:|---|---|
| 1 | Previa | Fase 0 y Fase 1 | Todas sus tareas |
| 2 | **A** | 2.1, 2.2, 3.2 | Solo `.trivyignore.yaml` de la tarea 2.1, más los jobs del circuito para `web` |
| 3 | **B** | 2.4, 3.1, 2.2, 3.2 | Prerrequisito: Tarea 2.4 (remediación de las imágenes que fallan el gate en local, un MR por servicio: `api-tarjetas` → `api-clientes` → `api-pagos` → `api-facturas` → `db`). Luego `cleanup-old-images.sh` (3.1) y extensión a los 7 servicios en `.gitlab-ci.yml`. Se cierran 2.2 y 3.2 |
| 4 | **C** | 2.1, 2.3 | Resto de las políticas y los 7 controles, de a uno por vez |
| 5 | **D** | 4.1 a 4.4 | Promoción y producción |
| 6 | Cierre | Fase 5 y Fase 6 | Todas sus tareas |

---

## Fase 0: Validaciones de Entorno, Relevamiento y Preparación Inicial

- [x] **Tarea 0.1 — Auditoría inicial de secretos en el historial completo de Git (`GIT_DEPTH=0`)**
  - **Responsable:** `[CC→YO]`
  - **Referencia:** `docs/ESPECIFICACION.md` → Parte IV.1 (fila 1)
  - **Criterio de cumplimiento verificable:** Ejecución local de Gitleaks sobre `git log --all` finalizada con `exit code 0` (0 leaks detectados en todo el historial de commits) o protocolo de rotación documentado en `SEGURIDAD.md` y `ERRORES.md`. *(Completado el 2026-11-07: `zricethezav/gitleaks:v8.30.1 git --log-opts="--all" --redact` → `no leaks found`, `exit code 0`; 41 commits con diff textual escaneados de 47 no-merge en todas las refs, los 6 restantes no tienen cambios de contenido. Los únicos archivos de entorno versionados son plantillas `env.example`, `envs/*.example`; el `.env` real nunca fue commiteado).*

- [x] **Tarea 0.2 — Relevamiento de tags actuales, registro de digests de la Parte 1 y publicación del tag inmutable `:parte1` en Docker Hub (`fededlV`)**
  - **Responsable:** `[YO]`
  - **Referencia:** `docs/ESPECIFICACION.md` → Parte V.2.A.1, Parte V.2.A.2, Preguntas abiertas §1.2
  - **Criterio de cumplimiento verificable:** Archivo [`docs/evidencia/parte1-digests.md`](evidencia/parte1-digests.md) versionado con los 7 `RepoDigests` (`sha256:...`) verificados y las 7 imágenes publicadas y accesibles como `docker.io/fededlv/<servicio>:parte1` antes de la primera corrida de `promote-images`. *(Completado el 2026-11-07)*.

- [x] **Tarea 0.3 — Creación de Personal Access Tokens (`DOCKERHUB_TOKEN_RW` y `DOCKERHUB_TOKEN_RO`) en la cuenta `fededlV` de Docker Hub**
  - **Responsable:** `[YO]`
  - **Referencia:** `docs/ESPECIFICACION.md` → Parte V.2.A.3, Parte V.3.A
  - **Criterio de cumplimiento verificable:** Ambos tokens creados en Docker Hub con vencimiento posterior al cierre de la materia y probados con `docker login --password-stdin`.
  - *(Completado el 2026-11-08: `docker login --password-stdin` probado con éxito con `DOCKERHUB_TOKEN_RW` y `DOCKERHUB_TOKEN_RO`; ambos tokens cargados en GitLab).*

- [x] **Tarea 0.4 — Relevamiento de versiones vigentes de runtimes con soporte en calendarios oficiales**
  - **Responsable:** `[CC→YO]`
  - **Referencia:** `docs/ESPECIFICACION.md` → Parte I.4, Parte V.1.A.1, Preguntas abiertas §1.1
  - **Criterio de cumplimiento verificable:** Tabla de la Sección I.4 de `docs/ESPECIFICACION.md` completada sin `[VERIFICAR]` pendientes para Node.js, NGINX, Go, Alpine Linux, .NET, Eclipse Temurin, Python y MariaDB, con fecha de fin de soporte posterior a la defensa del TP y URL oficial verificada. *(Completado el 2026-11-07)*.

- [x] **Tarea 0.5 — Configuración de ramas/tags protegidos, variables de CI/CD en GitLab UI y token de API para el script de sesión**
  - **Responsable:** `[YO]`
  - **Referencia:** `docs/ESPECIFICACION.md` → Parte V.2.A.4, Parte V.2.A.5, Parte V.3.A, Preguntas abiertas §2.5
  - **Criterio de cumplimiento verificable:** Ramas `main` y `develop` y tags `v*` marcados como `Protected` en GitLab (rama `develop` ya creada, activa y sincronizada); variables de la Tabla V.3.A cargadas en Settings → CI/CD → Variables (con `Protected`, `Masked` >= 8 chars y `Environment scope` verificados); token `GITLAB_API_TOKEN` generado fuera del repositorio.
  - *(Completado el 2026-11-08: `main`, `develop` y los tags `v*` protegidos; `DB_USER`, `DB_PASSWORD`, `MYSQL_ROOT_PASSWORD` y `WEB_HTTPS_PORT=8416` cargadas con scope `staging`; `DOCKERHUB_USER`, `DOCKERHUB_TOKEN_RW` y `DOCKERHUB_TOKEN_RO` cargadas; `GITLAB_API_TOKEN` guardado fuera del repositorio. Las variables con scope `production` (`EC2_IP`, `SSH_PRIVATE_KEY` y las de base de datos) se cargan en la Fase 4).* Detalle en [`docs/evidencia/fase0-bitacora.md`](evidencia/fase0-bitacora.md).

- [x] **Tarea 0.6 — Preparación y ejecución del pipeline de diagnóstico de Fase 0 (matriz de conectividad, push plano con `-grupo16`, `CA_CERTIFICATE`, `action: verify`, `trivy config` y VM `docker-alumnos01`)**
  - **Responsable:** `[CC→YO]`
  - **Referencia:** `docs/ESPECIFICACION.md` → Parte V.1.A.2 a V.1.A.8, Preguntas abiertas §1.3
  - **Base del pipeline:** se reemplaza el `.gitlab-ci.yml` v2.1 de la rama `test/fase0-diagnostico` por uno nuevo que toma la estructura de [`gitlab-ci-ejemplo.yml`](historico/gitlab-ci-ejemplo.yml) (runners, `ALUMNO`, login por stdin) y cumple las reglas de `CLAUDE.md`: guardas `CI_REGISTRY`/`ALUMNO`, nombre plano `$CI_REGISTRY/fase0-diag-$ALUMNO:$CI_COMMIT_SHORT_SHA`, sin `allow_failure`, sin `:latest`, herramientas fijadas según Preguntas abiertas §2.1 y `docker logout` en `after_script`.
  - **Criterio de cumplimiento verificable:** Pipeline de diagnóstico ejecutado en la rama `test/fase0-diagnostico` con resultados `RESULT:` registrados para: (1) las 16 filas de la matriz de conectividad saliente desde `runner-without-dind` (con nota de impacto y acción para cualquier destino con `FALLO`), (2) `docker push` exitoso de `$CI_REGISTRY/fase0-diag-grupo16:<tag>` sin `denied`/`unauthorized`, (3) necesidad o no de `CA_CERTIFICATE` en Docker y Trivy contra `$CI_REGISTRY`, (4) soporte de `environment: { action: verify }`, (5) alcance de `trivy config` y (6) puerto libre `WEB_HTTPS_PORT`, ruta de trabajo y recursos en `docker-alumnos01`.
  - *(Completado el 2026-11-07: pipeline verde en `test/fase0-diagnostico`, commit `a8247d4`. (1) Las 16 filas de la matriz son alcanzables; el registry del laboratorio solo valida TLS con `CA_CERTIFICATE` (certificado autofirmado). (2) Push de `fase0-diag-grupo16:a8247d45` OK. (3) `CA_CERTIFICATE` es obligatorio para Trivy y no para el daemon Docker. (4) `action: verify` soportado en GitLab `19.3.6`. (5) `trivy config` no analiza `docker-compose.yml`. (6) `WEB_HTTPS_PORT=8416` libre, runner como `deployer-dds`. Resultados en `docs/ESPECIFICACION.md` Parte V.1.A y en la bitácora).*
  - **Hallazgo:** el disco de `docker-alumnos01` estaba al 100% (72 MB libres). La cátedra respondió el 2026-11-08 que lo revisan y que se puede desplegar igual (*Preguntas abiertas* §1.5). Se vuelve a medir antes de la Etapa A.

- [x] **Tarea 0.7 — Evaluación de la puerta de decisión de conectividad SSH saliente (puerto 22) hacia AWS EC2**
  - **Responsable:** `[YO]`
  - **Referencia:** `docs/ESPECIFICACION.md` → Parte V.1.A.3, [`docs/adr/ADR-007.md`](adr/ADR-007.md)
  - **Criterio de cumplimiento verificable:** Prueba empírica hacia una instancia EC2 de prueba: si TCP `22` responde `OPEN`, queda confirmado el flujo SSH estándar y `ADR-007.md` se actualiza; si falla, se detiene el paso a Fase 4, se consulta a la cátedra y se actualiza `ADR-007.md` con la alternativa acordada.
  - *(Completado el 2026-11-07: `diag-aws-gate` → TCP `22` `OPEN`, handshake SSH OK, `GATE PORT 22 = PASS`. `ADR-007` pasa a `Aceptado` con SSH directo. IP de salida del laboratorio: `200.10.191.20`).*
  - Infraestructura de prueba eliminada el 2026-11-08 (EC2, Security Group y variable `EC2_TEST_IP`).

---

## Fase 1: Saneamiento del Repositorio, Contexto por Servicio y Hardening de Dockerfiles

- [x] **Tarea 1.1 — Medición local de referencia de trabajo sobre las 7 imágenes de la Parte 1**
  - **Responsable:** `[CC→YO]`
  - **Referencia:** `docs/ESPECIFICACION.md` → Parte I.2, Parte I.4
  - **Criterio de cumplimiento verificable:** Reportes locales iniciales de `trivy image`, `trivy fs` y `hadolint` generados como referencia de trabajo previo a modificar los `Dockerfile`.
  - *(Completado el 2026-11-09: `scripts/scan-baseline.sh` con Trivy `0.75.0` (DB del 2026-11-09) y Hadolint `v2.15.1` sobre las 7 imágenes `:parte1` fijadas por digest. Las 7 fallarían el gate de `scan-images`. `trivy config` detecta `DS-0002` en `web`, `api-facturas` y `api-transacciones`. `trivy fs` reprodujo el `429` de Maven Central (`E-03`), así que `api-facturas` se midió con `--offline-scan`. Se corrigió la Parte I.2: `nginx:alpine` no dispara `DL3007`. Resumen en [`docs/evidencia/fase1-linea-base/`](evidencia/fase1-linea-base/README.md)).*

- [x] **Tarea 1.2 — Limpieza de archivos residuales trackeados en Git y carpetas locales**
  - **Responsable:** `[CC]`
  - **Referencia:** `docs/ESPECIFICACION.md` → Parte I.2 (`api-transacciones`, `db`, `api-clientes`, `api-facturas`)
  - **Criterio de cumplimiento verificable:** `git ls-files` no lista `api-transacciones/geolocation.go.orig` ni `api-transacciones/geolocation.go.patch`, y no existe el directorio residual `db/db/init-scripts`.
  - *(Completado el 2026-11-09: `geolocation.go.orig` y `geolocation.go.patch` eliminados con `git rm`, tras comprobar con `patch -R --dry-run` que el parche ya estaba aplicado en `geolocation.go`. El directorio vacío `db/db/` (propiedad de `root`, creado por un bind mount de la Parte 1) se eliminó con `sudo rmdir`. `git ls-files` no lista ninguno de los dos archivos y `db/db` no existe).*

- [x] **Tarea 1.3 — Estandarización del contexto de build por servicio (`<servicio>/`) y `.dockerignore` en los 7 servicios**
  - **Responsable:** `[CC]`
  - **Referencia:** `docs/ESPECIFICACION.md` → Parte I.2, Parte I.3, [`docs/adr/ADR-004.md`](adr/ADR-004.md)
  - **Criterio de cumplimiento verificable:** Typo `node_moules/` corregido a `node_modules/` en `api-pagos/.dockerignore`, archivos `Dockerfile.dockerignore` eliminados, `build_and_push.sh` actualizado y comando `docker build -f <servicio>/Dockerfile <servicio>/` finaliza con `exit code 0` en los 7 servicios.
  - *(Completado el 2026-11-09: `COPY` ajustados al contexto propio en `web`, `db`, `api-facturas`, `api-transacciones` y `api-tarjetas`; typo corregido; `api-tarjetas/Dockerfile.dockerignore` y `db/Dockerfile.dockerignore` eliminados; `api-clientes/.dockerignore` excluye `Dockerfile` y `*.md`; `build_and_push.sh` y los README de `web`, `api-facturas` y `api-transacciones` usan `-f <servicio>/Dockerfile <servicio>/`. Los 7 `docker build` terminaron con `exit code 0` (contexto enviado al daemon entre 12 kB y 56 kB) y se revisó el contenido de cada imagen).*

- [x] **Tarea 1.4 — Actualización de runtimes en EOL (según tabla de Fase 0), usuarios `no-root` y `LABEL com.fintechnova.grupo=grupo16` en los 7 `Dockerfile`**
  - **Responsable:** `[CC]`
  - **Referencia:** `docs/ESPECIFICACION.md` → Parte I.2, Parte I.4, Parte V.1.B.5
  - **Criterio de cumplimiento verificable:** Los 7 `Dockerfile` utilizan exclusivamente las versiones verificadas en la tabla de Fase 0, contienen `LABEL com.fintechnova.grupo=grupo16` (verificable con `docker inspect --format '{{json .Config.Labels}}'`), los 7 contenedores ejecutan con usuario distinto de `root` (`id -u != 0`), `trivy config` no informa `DS-0002` en ningún `Dockerfile`, `web` responde por HTTPS sin privilegios, y `api-tarjetas/packages.lock.json` está versionado.
  - *(Completado el 2026-11-09: bases `node:24-alpine`, `nginx:1.30-alpine`, `golang:1.27-alpine` (`go 1.27` en `go.mod`), `alpine:3.24`, `eclipse-temurin:21-jre-alpine`, `python:3.12-slim`, `dotnet/sdk:10.0` y `aspnet:10.0` (`net10.0`); `mariadb:11.8.9-ubi9` sin cambios. Los 7 builds terminaron con `exit code 0` y las 7 imágenes tienen el label. `id -u`: `web` 101, `db` 999, `api-clientes` 1000, `api-pagos` 1000, `api-facturas` 100, `api-transacciones` 100, `api-tarjetas` 1654. `trivy config` solo informa `DS-0026` (LOW). `web` respondió `200` por HTTPS en el `443` con NGINX como uid 101. Las 7 imágenes arrancaron sin errores de permisos. `api-tarjetas/packages.lock.json` generado con el SDK 10 y restaurado con `--locked-mode`. Pendiente para la Tarea 1.6: `MySqlConnector 2.3.7` dispara `NU1902` (MODERATE), que rompe `dotnet build -warnaserror`).*

- [x] **Tarea 1.5 — Parametrización de `docker-compose.yml`, incorporación de `healthchecks` y verificación de endpoints contra `web/nginx/nginx.conf`**
  - **Responsable:** `[CC]`
  - **Referencia:** `docs/ESPECIFICACION.md` → Parte I.2, Parte II.1, Parte V.1.B.1 a V.1.B.4, Parte V.1.C
  - **Criterio de cumplimiento verificable:** `docker-compose.yml` usa `${REGISTRY_BASE:-docker.io/fededlv}/<servicio>${IMAGE_SUFFIX:-}:${IMAGE_TAG:?IMAGE_TAG no definido}` y `"${WEB_HTTPS_PORT:-443}:443"`, sin `container_name:` fijos, con red/volumen parametrizados y `healthcheck` en los 7 servicios; `docker compose ps` reporta los 7 contenedores en estado `healthy`; los 5 endpoints `/api/*` coinciden con los bloques `location` de `web/nginx/nginx.conf`.
  - *(Completado el 2026-11-09: imágenes con `${REGISTRY_BASE:-docker.io/fededlv}/<servicio>${IMAGE_SUFFIX:-}:${IMAGE_TAG:?IMAGE_TAG no definido}` (sin `IMAGE_TAG`, `docker compose config` falla), puerto `"${WEB_HTTPS_PORT:-443}:443"`, sin `container_name:`, red `${DOCKER_NETWORK:-grupo16-tp-network}`, volumen `${DB_VOLUME:-grupo16-db-data}` y `healthcheck` en los 7 servicios con los comandos de *Preguntas abiertas* §2.2. Las APIs esperan a `db` con `condition: service_healthy`. Con el stack levantado localmente (proyecto, red, volumen y puerto aislados), `docker compose ps` reportó los 7 servicios `healthy` y los 6 endpoints respondieron `200` por HTTPS. `api-facturas` usa `start_period: 120s` porque Spring Boot tarda ~95 s con `0.5` CPU. `deploy.sh` (Parte 1) queda sin modificar y ya no funciona sin `IMAGE_TAG`; no se usa en esta etapa).*

- [x] **Tarea 1.6 — Adecuación del código fuente para pasar los linters de las 6 tecnologías del stack**
  - **Responsable:** `[CC]`
  - **Referencia:** `docs/ESPECIFICACION.md` → Parte I.2 (`api-clientes`), Parte IV.1 (fila 7)
  - **Criterio de cumplimiento verificable:** Ejecución local con `exit code 0` de: `flake8` (`api-clientes`), `node --check`/ESLint (`api-pagos`), `npm run build`/ESLint (`web`), `mvn -B test-compile` (`api-facturas`), `gofmt -l .` sin salida y `go vet ./...` (`api-transacciones`), y `dotnet format --verify-no-changes` + `dotnet build -warnaserror` (`api-tarjetas`).
  - *(Completado el 2026-11-09, con las imágenes de runtime de *Preguntas abiertas* §2.3: `flake8 7.1.1` en `api-clientes` con exit 0, tras pasar `main.py` a 4 espacios, separar los `if x: x.close()` y cortar líneas largas; ESLint `10.14.0` con `@eslint/js 10.0.1` y `globals 17.14.0` como `devDependencies` fijas, `eslint.config.js` y script `lint` en `api-pagos` (5 archivos analizados, `node --check` OK) y `web` (3 archivos, `npm run build` OK); `mvn -B test-compile` con exit 0; `gofmt -l .` sin salida y `go vet ./...` con exit 0 sin cambios; `dotnet format --verify-no-changes` y `dotnet build -warnaserror` con exit 0, después de subir `MySqlConnector` de `2.3.7` a `2.6.2` para corregir `NU1902` (GHSA-473q-m89c-ghf8, corregido en `2.6.1`). Regresión: con el stack levantado localmente, los 7 servicios quedaron `healthy`, los 6 endpoints respondieron `200` y el ABM de clientes funcionó).*

---

## Fase 2: Pipeline de CI (Controles Estáticos, Build y Escaneo de Candidatos)

- [x] **Tarea 2.1 — Creación de archivos de políticas (`.yamllint.yml`, `.hadolint.yaml`, `.trivyignore.yaml`, `.gitleaksignore`) y `scripts/validate-compose-policy.sh`** *(Completada el 2026-11-12: commit `1104fd2`, merge `60b3771` (MR !39); con `pipelinecomponents/yamllint:0.35.0` y `hadolint/hadolint:v2.15.1`, `yamllint .gitlab-ci.yml docker-compose.yml`, `hadolint` sobre los 7 `Dockerfile` y `./scripts/validate-compose-policy.sh` terminaron en local con `exit code 0`; `scripts/tests/validate-compose-policy.test.sh` cubre 27 casos).*
  - **Responsable:** `[CC]`
  - **Referencia:** `docs/ESPECIFICACION.md` → Parte IV.1 (filas 1 a 7)
  - **Criterio de cumplimiento verificable:** `yamllint .gitlab-ci.yml docker-compose.yml`, `hadolint <servicio>/Dockerfile` (x7) y `./scripts/validate-compose-policy.sh` finalizan localmente con `exit code 0`.

- [x] **Tarea 2.2 — Implementación de `workflow: rules`, variables globales (`ALUMNO: grupo16`), `build-images` y `scan-images` en `.gitlab-ci.yml` (siguiendo la Ruta Incremental A → B)** *(Completada el 2026-11-11: commit `1034ef1`, merge `46c2543` (MR !29); `build-images` y `scan-images` (x7) en verde en `develop` (`8031485`, pipeline 16570) y en el MR !32 (pipeline 16568); login a Docker Hub en rama protegida verificado en `42efea2` (pipeline 16601); ver [`docs/evidencia/fase0-bitacora.md`](evidencia/fase0-bitacora.md) §16-19).*
  - **Responsable:** `[CC→YO]`
  - **Referencia:** `docs/ESPECIFICACION.md` → Parte II.1, Parte II.2, Parte III.2, Parte IV.1 (fila 4), Parte IV.2
  - **Dependencia previa:** La ampliación de la matriz a los 7 servicios en la Etapa B tiene como prerrequisito obligatorio haber completado la Tarea 2.4 (remediación de vulnerabilidades en las imágenes).
  - **Criterio de cumplimiento verificable:** Jobs `build-images` (x7) y `scan-images` (x7) en verde en GitLab LabSys (tanto en rama de MR sin variables protegidas como en rama protegida), imágenes candidatas `$CI_REGISTRY/<servicio>-grupo16:$CI_COMMIT_SHORT_SHA` publicadas en el registry del laboratorio, etiquetas locales eliminadas en `after_script` y artifacts `reports/trivy-image-<servicio>.json` y `.txt` descargables. Además: reejecutar `build-images` sobre un `$CI_COMMIT_SHORT_SHA` existente no cambia su digest, y el log de `scan-images` de `api-facturas` no muestra una segunda descarga de bases en el Paso B, usando `--image-src remote`.

- [x] **Tarea 2.3 — Incorporación incremental de los 7 controles estáticos antes de `build-images` en `.gitlab-ci.yml` (Ruta Incremental C)** *(Completada el 2026-11-13: un MR por gate a `develop` (!40, !41, !42, !43, !45, !47 y !48; último merge `c1ef7ed`); los 7 gates en verde en `develop` (pipeline 16705) con los 4 reports descargados; el control en rojo (Werkzeug `2.3.7`, pipeline 16709 del MR descartable `test/tarea-2.3-red-control`) dejó `sca-dependencies` en rojo y `build-images` en `skipped`; ver [`docs/evidencia/fase0-bitacora.md`](evidencia/fase0-bitacora.md) §26-28).*
  - **Responsable:** `[CC→YO]`
  - **Referencia:** `docs/ESPECIFICACION.md` → Parte III.2, Parte IV.1 (filas 1, 2, 3, 5, 6 y 7)
  - **Criterio de cumplimiento verificable:** Jobs `lint-yaml`, `lint-dockerfiles`, `lint-code`, `secret-detection`, `sast-semgrep`, `sca-dependencies` e `iac-misconfig` en verde en el pipeline de GitLab sin `allow_failure: true`, corriendo en paralelo entre sí, con `build-images` bloqueado por `needs:` hasta que los 7 terminen en verde (comprobado con un control en rojo que impide iniciar el build), y exportando los artifacts `reports/gitleaks.json`, `reports/semgrep-sast.json`, `reports/trivy-sca.json` y `reports/trivy-iac.json`. `sca-dependencies` lista `api-tarjetas/packages.lock.json` como objetivo, reporta las dependencias de `api-facturas` y termina sin errores `429` de Maven Central.

- [x] **Tarea 2.4 — Remediación de vulnerabilidades CRITICAL/HIGH con parche en las 6 imágenes de la Etapa B** *(Completada el 2026-11-10: las 6 imágenes informan `exit=0` en `scripts/prescan-gate.sh`, `.trivyignore.yaml` sigue sin excepciones y los 5 MR están mergeados en `develop`; ver [`docs/evidencia/etapa-b-prescan/README.md`](evidencia/etapa-b-prescan/README.md#cierre-de-la-tarea-24)).*
  - **Responsable:** `[CC→YO]`
  - **Referencia:** `docs/ESPECIFICACION.md` → Parte I.4 (`C-35`), Parte IV.1 (fila 4), Parte IV.2, Preguntas abiertas §2.6
  - **Contexto y evidencia:** Pre-scan local del 2026-11-10 sobre las 6 imágenes que faltan (`db`, `api-clientes`, `api-pagos`, `api-facturas`, `api-transacciones`, `api-tarjetas`), construidas con `docker build -f <svc>/Dockerfile <svc>/` y escaneadas con los mismos flags del gate de `scan-images`: Trivy `0.75.0`, `--severity CRITICAL,HIGH --ignore-unfixed --ignorefile .trivyignore.yaml --exit-code 1`. De las 6 imágenes, 5 fallan el gate y 1 pasa (`api-transacciones`). Evidencia versionada en [`docs/evidencia/etapa-b-prescan/README.md`](evidencia/etapa-b-prescan/README.md) (tabla de resultados y flags) y los reportes `gate-<servicio>.txt`; reproducible con `scripts/prescan-gate.sh`.
  - **Estrategia de remediación:**
    1. Arreglar de verdad: subir dependencias del proyecto o actualizar la versión de la imagen base dentro de la tabla de versiones de Fase 0 (`C-35`).
    2. `.trivyignore.yaml` solo para CVEs cuyo arreglo exige un cambio mayor incompatible o falsos positivos demostrados, siempre con `id`, `statement` (justificación técnica y controles compensatorios) y `expired_at` (vencimiento a corto plazo), según `docs/ESPECIFICACION.md` Parte IV.1 fila 4.
  - **Dependencia:** Esta tarea es prerrequisito bloqueante para ampliar la matriz en la Etapa B (Tareas 2.2 y 3.2).
  - **Subtareas (un MR a `develop` por servicio, en este orden):**
    - [x] **2.4.1 — `api-tarjetas`:** Remediación de 2 HIGH (paquetes del SO base, `apt`). Un MR a `develop`. *(Completada el 2026-11-10: `8814665`, mergeado en `develop` en `6d71c2e`; gate `exit=0`, ver [`docs/evidencia/etapa-b-prescan/README.md`](evidencia/etapa-b-prescan/README.md#remediaciones-tarea-24)).*
    - [x] **2.4.2 — `api-clientes`:** Remediación de 1 CRITICAL + 3 HIGH (PyMySQL `1.1.0` CVE-2024-36039, Werkzeug `2.3.7` CVE-2024-34069, `zlib1g` del SO base). Un MR a `develop`. *(Completada el 2026-11-10: `a48fd76`, mergeado en `develop` en `8ac7427`; gate `exit=0`, ver [`docs/evidencia/etapa-b-prescan/README.md`](evidencia/etapa-b-prescan/README.md#remediaciones-tarea-24)).*
    - [x] **2.4.3 — `api-pagos`:** Remediación de 7 HIGH (dependencias npm, entre ellas `body-parser 1.20.8`). Un MR a `develop`. *(Completada el 2026-11-10: `d03d630`, mergeado en `develop` en `9540e1d`; gate `exit=0`, ver [`docs/evidencia/etapa-b-prescan/README.md`](evidencia/etapa-b-prescan/README.md#remediaciones-tarea-24)).*
    - [x] **2.4.4 — `api-facturas`:** Remediación de 9 CRITICAL + 32 HIGH (Spring Boot desactualizado: `tomcat-embed-core 10.1.30` CVE-2025-24813, `spring-webmvc`, `jackson-core 2.17.2`). Un MR a `develop`. *(Completada el 2026-11-10: `1b65b2d`, mergeado en `develop` en `4fbea68`; gate `exit=0`, ver [`docs/evidencia/etapa-b-prescan/README.md`](evidencia/etapa-b-prescan/README.md#remediaciones-tarea-24)).*
    - [x] **2.4.5 — `db`:** Remediación de 2 CRITICAL + 69 HIGH (base `mariadb:11.8.9-ubi9`: paquetes UBI9 como `ca-certificates` y `curl-minimal`, y binarios Go con stdlib `1.24.6`). Un MR a `develop`. *(Completada el 2026-11-10: `b3fbb3f`, mergeado en `develop` en `2ff862b`; gate `exit=0`, ver [`docs/evidencia/etapa-b-prescan/README.md`](evidencia/etapa-b-prescan/README.md#remediaciones-tarea-24)).*
    - *(Nota sobre `api-transacciones`: el pre-scan confirmó que pasa el gate con 0 hallazgos; se verifica que mantenga exit code 0 tras las pruebas).*
  - **Criterio de cumplimiento verificable:** Para cada una de las 6 imágenes:
    1. `scripts/prescan-gate.sh <directorio_de_salida>` informa `GATE <servicio> exit=0` para la imagen del servicio (build con contexto propio y gate de `scan-images`: Trivy `0.75.0`, `--severity CRITICAL,HIGH --ignore-unfixed --ignorefile .trivyignore.yaml --exit-code 1`).
    2. Los linters y builds de la Sección 6 de `CLAUDE.md` siguen pasando con `exit code 0` sin regresiones.
    3. Cada excepción incorporada en `.trivyignore.yaml` tiene justificación técnica (`statement`) y vencimiento (`expired_at`).
    4. Cada uno de los 5 servicios remediados cuenta con su propio Merge Request individual mergeado a `develop`.

---

## Fase 3: Despliegue Continuo en Staging (`docker-alumnos01`)

- [x] **Tarea 3.1 — Creación del script `scripts/cleanup-old-images.sh` filtrado por `label=com.fintechnova.grupo=grupo16`** *(Completada el 2026-11-10: commit `50cdcff`, merge `24c6dc9` (MR !26) con pipeline en verde; `scripts/tests/cleanup-old-images.test.sh` valida en `docker:29.1.3-dind` aislado que se conservan las últimas `N` versiones con el label y no se tocan imágenes sin él; `shellcheck` v0.10.0 sin hallazgos).*
  - **Responsable:** `[CC]`
  - **Referencia:** `docs/ESPECIFICACION.md` → Parte V.1.B.5
  - **Criterio de cumplimiento verificable:** Script ejecutable (`chmod +x`) validado con `shellcheck` / prueba controlada que conserva las últimas `N` versiones (por defecto `3`) de las imágenes con `label=com.fintechnova.grupo=grupo16` sin tocar imágenes sin ese label.

- [x] **Tarea 3.2 — Implementación de `.deploy-template`, `deploy-staging` y `verify-staging` en `.gitlab-ci.yml`** *(Completada el 2026-11-11: commit `16b6161`, merge `6c4cdd8` (MR !30), y corrección `c69ffc0`, merge `8031485` (MR !32); en `main` (`7b8367d`, pipeline 16616) `deploy-staging` y `verify-staging` en verde con los 6 endpoints en `200` y el entorno `staging` activo; prueba de fallo forzado de `docker compose pull` en el MR !37 (pipeline 16619, job `107153`): el job no deja credenciales en `$DOCKER_CONFIG` ni modifica la configuración de Docker del usuario. Hallazgo: existe un `~/.docker/config.json` previo y ajeno al grupo en la cuenta compartida `deployer-dds`, a informar a la cátedra; ver [`docs/evidencia/fase0-bitacora.md`](evidencia/fase0-bitacora.md) §22-25).*
  - **Responsable:** `[CC→YO]`
  - **Referencia:** `docs/ESPECIFICACION.md` → Parte V.1.B, Parte V.1.C
  - **Dependencia previa:** La ampliación a los 6 endpoints en la Etapa B tiene como prerrequisito obligatorio haber completado la Tarea 2.4 y la Tarea 3.1.
  - **Criterio de cumplimiento verificable:** En un push a `main`, los jobs `deploy-staging` (en `ssh-docker-alumnos01`) y `verify-staging` finalizan en verde; los 6 endpoints (`/` y los 5 `/api/*`) responden HTTP `200` en `https://docker-alumnos01:$WEB_HTTPS_PORT` y el entorno `staging` figura activo en GitLab Environments. Ante un fallo forzado de `docker compose pull`, no queda ninguna credencial en `$DOCKER_CONFIG` ni en la configuración de Docker del usuario en la VM.

---

## Fase 4: Promoción a Docker Hub (`fededlV`) y Despliegue en Producción (AWS EC2)

> **Precondición obligatoria:** Fase 3 en verde, Tarea 0.2 (`:parte1` y digests) completada y Tarea 0.7 (puerta de decisión SSH al puerto 22) aprobada.

- [x] **Tarea 4.1 — Implementación del job `promote-images` (x7, sin `:latest`) hacia `docker.io/fededlv/<servicio>`** *(Completada el 2026-11-14: commit `732ec43`, en `main` con el merge `5f4493b` (MR !53, pipeline 16770); el pipeline 16777 del tag `v1.0.0` termina en verde, reutiliza las imágenes sin reconstruirlas y publica `:v1.0.0` con el mismo digest que `:5f4493b0` en los 7 servicios, sin `:latest` y con `:parte1` intacto; un tag sobre un commit sin imagen candidata (pipeline 16787) hace fallar los 7 `build-images`. Hallazgo: un tag `v*` puede promover un commit de un MR sin mergear, porque los pipelines de MR también construyen candidatas; ver [`docs/evidencia/fase0-bitacora.md`](evidencia/fase0-bitacora.md) §29-33).*
  - **Responsable:** `[CC→YO]`
  - **Referencia:** `docs/ESPECIFICACION.md` → Parte III.1, Parte V.2.A.2, Parte V.2.C (`promote-images`)
  - **Criterio de cumplimiento verificable:** Job `promote-images` (x7) en verde en `main` tras `verify-staging`; las 7 imágenes existen en Docker Hub como `docker.io/fededlv/<servicio>:$CI_COMMIT_SHORT_SHA` (y `:$CI_COMMIT_TAG` en tags `v*`), sin haberse publicado el tag `:latest` y conservándose intacto el tag `:parte1`. El digest de `:<sha>` es el mismo antes y después del pipeline de un tag `v*` sobre ese commit, y un tag sobre un commit sin imagen candidata hace fallar `build-images`.

- [x] **Tarea 4.2 — Creación y prueba del script `scripts/actualizar-variables-sesion.sh`** *(Completada el 2026-11-14: commit `2307c76`, mergeado en `develop` en `d15bb07` (MR !55); la ejecución real con la IP de la sesión `23.22.182.103` devuelve `HTTP 201 Created` para `EC2_IP` y `SSH_PRIVATE_KEY` (`variable_type=file`) con alcance `production` y verifica la IP releyendo `EC2_IP`; ver [`docs/evidencia/fase0-bitacora.md`](evidencia/fase0-bitacora.md) §34-35).*
  - **Responsable:** `[CC→YO]`
  - **Referencia:** `docs/ESPECIFICACION.md` → Parte V.2.B (paso 4), Parte V.3.A
  - **Criterio de cumplimiento verificable:** Ejecución de `./scripts/actualizar-variables-sesion.sh <NUEVA_EC2_IP> <RUTA_VOCKEY_PEM>` devuelve `HTTP 200 OK` (o `201 Created`) en la API de GitLab y actualiza `EC2_IP` y `SSH_PRIVATE_KEY` (`variable_type=file`) bajo `environment_scope=production`.

- [x] **Tarea 4.3 — Implementación y validación de `deploy-production` y `verify-production` (con prueba negativa del puerto 80)** *(Completada el 2026-11-14: commit `4ff377a`, mergeado en `develop` en `8e72f0d` (MR !57) y en `main` en `ea674f4` (MR !58); en el pipeline 16829 `deploy-production` (job 111070, accionado a mano) levanta los 7 servicios `healthy` con `docker.io/fededlv/<servicio>:ea674f40` y `verify-production` (job 111071) obtiene `200` en los 6 endpoints HTTPS y confirma el puerto 80 cerrado; el job 111072, relanzado con `CI_COMMIT_SHORT_SHA=deadbeef`, falla en `docker compose pull` y deja 0 credenciales en `/root/.docker/config.json` de la EC2; ver [`docs/evidencia/fase0-bitacora.md`](evidencia/fase0-bitacora.md) §36-38).*
  - **Responsable:** `[CC→YO]`
  - **Referencia:** `docs/ESPECIFICACION.md` → Parte V.2.B, Parte V.2.C
  - **Criterio de cumplimiento verificable:** Con una sesión activa de AWS Academy Sandbox, al accionar manualmente `deploy-production` en `main` (o automáticamente con un tag `v*`), `deploy-production` y `verify-production` finalizan en verde; los 6 endpoints HTTPS (`:443`) devuelven `200` en `reports/verify-production.log` y la prueba negativa al puerto `80` confirma que está cerrado. Ante un fallo forzado de `docker compose pull`, el job falla y no queda el token en `/root/.docker/config.json` de la EC2.

- [x] **Tarea 4.4 — Ejecución y captura de la prueba de Rollback desde GitLab Environments** *(Completada el 2026-11-16: en una nueva sesión del Sandbox (IP `54.198.162.112`), `deploy-production` despliega `5680fb14` (job 112705, pipeline 16838, `verify-production` 111307 en verde) y el Rollback desde Operate → Environments → `production` vuelve a desplegar `ea674f40` (job 112706, pipeline 16829) con los 7 servicios `healthy`; capturas en `capturas/parte2/`; ver [`docs/evidencia/fase0-bitacora.md`](evidencia/fase0-bitacora.md) §39-41).*
  - **Responsable:** `[YO]`
  - **Referencia:** `docs/ESPECIFICACION.md` → Parte V.2.D
  - **Criterio de cumplimiento verificable:** Desde Operate → Environments → `production`, el botón de Rollback re-despliega exitosamente el commit anterior en la EC2 activa, el job finaliza en verde y se guarda la captura de evidencia.

---

## Fase 5: Mediciones Oficiales, Evidencia Empírica y Documentación Entregable

- [x] **Tarea 5.1 — Medición oficial "Antes vs. Después" el mismo día con la misma versión y base de datos de Trivy** *(Completada el 2026-11-16: `scripts/scan-baseline.sh` con `IMAGES_ONLY=1` y `TRIVY_REUSE_DB=1`, Trivy `0.75.0`, DB del 2026-11-16 07:10 UTC para ambas versiones; `:parte1` contra `:5680fb14`. `CRITICAL` 28 → 0; `C+H` con parche 339 → 14, todas `krb5-libs` de `db` con excepción vigente. Tabla en `SEGURIDAD.md` §4.2 y [`docs/evidencia/fase5-antes-despues/`](evidencia/fase5-antes-despues/README.md)).*
  - **Responsable:** `[CC→YO]`
  - **Referencia:** `docs/ESPECIFICACION.md` → Parte V.2.A.2, Parte VI.1 (Pregunta 2)
  - **Criterio de cumplimiento verificable:** Escaneo ejecutado en la misma fecha con la misma versión de Trivy y DB comparando las 7 imágenes `docker.io/fededlv/<servicio>:parte1` (digests en `docs/evidencia/parte1-digests.md`) contra las 7 imágenes de la Parte 2; tabla comparativa con fecha y versión de DB completada en `SEGURIDAD.md` y marcadores `[COMPLETAR EN FASE 5]` de la Pregunta 2 reemplazados.

- [x] **Tarea 5.2 — Medición de duración del pipeline con DAG frente a corrida en serie** *(Completada el 2026-11-16: ramas de prueba `test/pipeline-dag` y `test/pipeline-serie` (esta con un `resource_group` compartido que corre los 27 jobs de `static`, `build` y `scan` de a uno). DAG: pipeline 16974, 575 s; serie: pipeline 16966, 2186 s; 74 % menos. Hallazgo: timeout de Trivy en `scan-images [api-facturas]`, corregido en el MR !64 (bitácora §42). Evidencia en [`docs/evidencia/fase5-dag-vs-serie/`](evidencia/fase5-dag-vs-serie/README.md)).*
  - **Responsable:** `[CC→YO]`
  - **Referencia:** `docs/ESPECIFICACION.md` → Parte III.2, Parte VI.1 (Pregunta 3)
  - **Criterio de cumplimiento verificable:** Tiempos reales medidos en GitLab comparando el pipeline DAG contra una corrida secuencial registrados en la documentación y marcador `[COMPLETAR EN FASE 5]` de la Pregunta 3 reemplazado.

- [x] **Tarea 5.3 — Prueba controlada de bloqueo ("Pipeline en Rojo")** *(Completada el 2026-11-16: rama `test/security-gate-block` (`7c974f3`) borra `USER nginx` de `web/Dockerfile`; el pipeline 16984 queda en rojo por `iac-misconfig` (`DS-0002`, `HIGH`) y `sast-semgrep` (`missing-user`), con los 14 jobs de `build-images` y `scan-images` en `skipped`. Captura en `capturas/parte2/pipeline-16984-security-gate-block.png`; detalle en `SEGURIDAD.md` §4.3 y bitácora §43).*
  - **Responsable:** `[CC→YO]`
  - **Referencia:** `docs/ESPECIFICACION.md` → Parte IV.1, Parte VI.2 (Bloque 2)
  - **Criterio de cumplimiento verificable:** Pipeline en una rama de prueba (`test/security-gate-block`) falla en rojo ante una violación intencional de política, bloqueando el despliegue, con captura de pantalla guardada en `capturas/`.

- [x] **Tarea 5.4 — Toma de capturas integrales de Producción en una misma sesión del Sandbox de AWS** *(Completada el 2026-11-16: una sola sesión del Sandbox, instancia `i-06122946b026b03ec` con IP `32.201.1.30`; pipeline 16993 de `main` (`8c87f4ce`) en verde con `deploy-production` 113502 y `verify-production` 113503. 28 capturas `capturas/parte2/5.4-*-32-201-1-30.png`: consola EC2, pipeline, artifacts, `build-images` en `$CI_REGISTRY`, Docker Hub y los 5 ABM por HTTPS. Detalle en bitácora §44).*
  - **Responsable:** `[YO]`
  - **Referencia:** `docs/ESPECIFICACION.md` → Parte V.2.B (paso 6)
  - **Criterio de cumplimiento verificable:** Capturas tomadas en una única sesión de 2 horas mostrando la misma IP pública: pipeline completo en verde, imágenes en `$CI_REGISTRY` y en Docker Hub (`fededlv`), artifacts descargables, consola de AWS EC2 y los 5 ABMs funcionando por HTTPS.

- [x] **Tarea 5.5 — Completar la documentación entregable (`SEGURIDAD.md`, `README.md`, `ERRORES.md`, `AWS_EC2.md` y ADRs)** *(Completada el 2026-11-17: MR !67 a `develop` (`3d086a0`) y MR !69 a `main` (merge `c134979`, pipeline del MR 17059 en verde). En el pipeline 17078 de `main` los 7 `scan-images` fallaron por falta de espacio en disco del runner compartido y pasaron al reintentarlos (jobs 115096 a 115102); el resto de los jobs automáticos está en verde y `deploy-production` queda manual, sin accionar. En `main`, `SEGURIDAD.md`, `README.md`, `ERRORES.md`, `AWS_EC2.md` y `docs/adr/ADR-001.md` a `ADR-007.md` no tienen marcadores `[COMPLETAR EN FASE 5]` ni `[VERIFICAR]`; ver bitácora §45).*
  - **Responsable:** `[CC]`
  - **Referencia:** `docs/ESPECIFICACION.md` → Parte I a VI, [`docs/adr/`](adr/)
  - **Criterio de cumplimiento verificable:** `SEGURIDAD.md` (raíz), `README.md`, `ERRORES.md`, `AWS_EC2.md` y `docs/adr/ADR-001.md` a `ADR-007.md` completos en la rama `main`, sin ningún marcador `[COMPLETAR EN FASE 5]` ni `[VERIFICAR]` pendiente.

---

## Fase 6: Preparación y Ensayo de la Sprint Demo (10 Minutos ante el CTO)

- [ ] **Tarea 6.1 — Creación del material visual de apoyo en el repositorio (`DEMO_CTO.md` / slides)**
  - **Responsable:** `[CC→YO]`
  - **Referencia:** `docs/ESPECIFICACION.md` → Parte VI.1, Parte VI.2
  - **Criterio de cumplimiento verificable:** Material de apoyo versionado en el repositorio estructurado en los 4 bloques de la Sección VI.2, con las métricas reales de la Fase 5 y sin comandos, flags ni teoría general.

- [ ] **Tarea 6.2 — Validación del Plan B en Staging y ensayo cronometrado con los 4 integrantes**
  - **Responsable:** `[YO]`
  - **Referencia:** `docs/ESPECIFICACION.md` → Parte VI.2 (Plan B)
  - **Criterio de cumplimiento verificable:** Al menos 2 ensayos cronometrados completados con los 4 integrantes registrando un tiempo total entre `8:00` y `8:45` minutos (estrictamente `< 10:00` minutos) y entorno de Staging + capturas verificados como Plan B.

---

## Estado de Avance

| Fase | Estado (`Pendiente` / `En curso` / `Completada`) | Última Tarea Cerrada | Pipeline / Commit de Evidencia | Responsable / Fecha | Observaciones |
|---|---|---|---|---|---|
| **Fase 0 — Validaciones y Relevamiento** | `Completada` | 0.3 y 0.5 (las 7 tareas cerradas) | `62aead6` / `a8247d4` / MR !8 | Equipo / 2026-11-08 | Puerta SSH aprobada (`ADR-007`). Riesgo abierto: disco de `docker-alumnos01`; la cátedra lo revisa, se vuelve a medir antes de la Etapa A. Ver [`docs/evidencia/fase0-bitacora.md`](evidencia/fase0-bitacora.md). |
| **Fase 1 — Saneamiento y Dockerfiles** | `Completada` | 1.6 (las 6 tareas cerradas) | `scripts/scan-baseline.sh` (local) | Equipo / 2026-11-09 | Línea base en [`docs/evidencia/fase1-linea-base/`](evidencia/fase1-linea-base/README.md). |
| **Fase 2 — Pipeline de CI (DAG + Gates)** | `Completada` | 2.3 (las 4 tareas cerradas) | `42efea2` (Etapa B) / `80d7d1a` (Etapa A) / [`docs/evidencia/etapa-b-prescan/`](evidencia/etapa-b-prescan/README.md) | Equipo / 2026-11-10 | Etapa A cerrada para `web`. **Bloqueo para Etapa B:** pre-scan local del gate de `scan-images` (Trivy `0.75.0`, `--severity CRITICAL,HIGH --ignore-unfixed --ignorefile .trivyignore.yaml --exit-code 1`, reproducible con `scripts/prescan-gate.sh`) falló en 5 de las 6 imágenes restantes (`api-tarjetas`, `api-clientes`, `api-pagos`, `api-facturas`, `db`; solo `api-transacciones` pasa). Se abre la Tarea 2.4 como prerrequisito bloqueante antes de ampliar la matriz en 2.2 y 3.2. **Bloqueo resuelto el 2026-11-10:** Tarea 2.4 completada (`2ff862b`), las 6 imágenes pasan el gate en local; sigue la Tarea 3.1. **Etapa B (2026-11-11):** `build-images` y `scan-images` (x7) en verde en `develop` (`8031485`, pipeline 16570) y en el MR !32 (pipeline 16568). Hallazgo: `DOCKERHUB_USER` y `DOCKERHUB_TOKEN_RO` tenían alcance `staging` y `build-images` usaba pull anónimo en la rama protegida; corregido a `*` y verificado en `42efea2` (pipeline 16601). **Tarea 2.2 cerrada.** Ver [`docs/evidencia/fase0-bitacora.md`](evidencia/fase0-bitacora.md) §16-20. **Etapa C (2026-11-13):** los 7 controles estáticos bloquean `build-images` por `needs:`; `develop` en verde en `c1ef7ed` (pipeline 16705) y control en rojo verificado (pipeline 16709). **Tarea 2.3 cerrada.** Ver §26-28. |
| **Fase 3 — CD en Staging (`docker-alumnos01`)** | `Completada` | 3.2 (las 2 tareas cerradas) | `7b8367d` (pipeline 16616) / MR !37 (pipeline 16619) | Equipo / 2026-11-11 | Etapa A: `deploy-staging` y `verify-staging` en verde para `web` (`/ -> 200`). La tarea 3.2 se cierra en la Etapa B (6 endpoints). Ver [`docs/evidencia/fase0-bitacora.md`](evidencia/fase0-bitacora.md) §13-15. **Etapa B (2026-11-11):** stack completo en verde en `main` con los 6 endpoints en `200`; la prueba de fallo forzado de `docker compose pull` confirma que el job no deja credenciales. Hallazgo abierto: `~/.docker/config.json` previo y ajeno al grupo en la cuenta compartida `deployer-dds`, a informar a la cátedra. Ver [`docs/evidencia/fase0-bitacora.md`](evidencia/fase0-bitacora.md) §22-25. |
| **Fase 4 — Promoción y CD en AWS EC2** | `Completada` | 4.4 (las 4 tareas cerradas) | `5f4493b` (pipeline 16770) / `v1.0.0` (pipeline 16777) / pipelines 16829 y 16838 | Equipo / 2026-11-16 | Precondiciones cumplidas (Fase 3 en verde y puerta SSH aprobada). `promote-images` publica `:<sha>` y `:v*` sin `:latest` (4.1); el script de sesión actualiza `EC2_IP` y `SSH_PRIVATE_KEY` (4.2); `deploy-production` y `verify-production` en verde con prueba negativa del `pull` (4.3); Rollback desde GitLab Environments en verde (4.4). Hallazgos para el informe: un tag `v*` puede promover un commit de un MR sin mergear (§33) y un despliegue fallido deja el `.env` de la EC2 con el tag nuevo (§38). Ver [`docs/evidencia/fase0-bitacora.md`](evidencia/fase0-bitacora.md) §29-41. |
| **Fase 5 — Mediciones y Documentación** | `Completada` | 5.5 (las 5 tareas cerradas) | `scripts/scan-baseline.sh` + `scripts/compare-scans.py` (local) / pipelines 16966, 16974, 16984, 16993 y 17078 | Equipo / 2026-11-16 | Medición Antes/Después en [`docs/evidencia/fase5-antes-despues/`](evidencia/fase5-antes-despues/README.md). DAG contra serie en [`docs/evidencia/fase5-dag-vs-serie/`](evidencia/fase5-dag-vs-serie/README.md). |
| **Fase 6 — Sprint Demo (10 min)** | `Pendiente` | — | — | — | — |

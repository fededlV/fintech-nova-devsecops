# Análisis Exhaustivo del Proyecto Actual y Especificación Técnica (v2.3) — TP Parte 2 (FinTech Nova)

> [!IMPORTANT]
> **Versión del Documento:** `v2.3` (Revisión arquitectónica integral y ajustes técnicos de implementación).
> **Cuenta de Docker Hub utilizada por el Grupo 16:** `fededlV` (cuenta personal de un integrante utilizada por el equipo en el contexto académico; normalizada en referencias de imágenes OCI/Docker como `fededlv`).
> **Convención de verificación empírica:** Todo dato sujeto a versión externa, configuración del laboratorio o permisos del entorno lleva la etiqueta **`[VERIFICAR]`** junto con el método exacto o fuente oficial para comprobarlo en la **Fase 0**.

---

## 0. Registro de Cambios `v1 → v2` (Trazabilidad de Correcciones)

| ID | Categoría | Cambio Aplicado en la Especificación v2 | Sección Destino |
|---|---|---|---|
| **`C-01`** | Arquitectura / Registries | Se elimina por completo el túnel inverso SSH (`ssh -R`), la edición de `/etc/hosts` y el uso de `insecure-registries`. Se adopta el modelo de **dos entornos y dos registries**: `$CI_REGISTRY` (`registry-alumnos.labsis.frc.utn.edu.ar:8443`) para imágenes candidatas y **Staging (`docker-alumnos01`)**, y **Docker Hub (`fededlv`)** con tokens separados (`DOCKERHUB_TOKEN_RW` y `DOCKERHUB_TOKEN_RO`) para imágenes promovidas a **Production (AWS EC2)**. | Parte II.1, II.3, VI.1, VI.2 |
| **`C-02`** | AWS Sandbox | Se corrige el modelo operativo del Sandbox de AWS Academy: **cada sesión de 2 horas destruye la instancia y requiere crear instancia, Security Group, IP pública, llave SSH y host key nuevas**. Se especifica el script `scripts/actualizar-variables-sesion.sh` vía API de GitLab, el manejo de host key (`ssh-keyscan` / `accept-new`) y la mejora opcional `provision-ec2`. | Parte VI.2 |
| **`C-03`** | Seguridad en Runners | Se elimina la dependencia de imágenes locales persistidas entre jobs sobre el daemon compartido (`runner-without-dind`). El build sube candidatos a `$CI_REGISTRY/<servicio>-$ALUMNO:$CI_COMMIT_SHORT_SHA` (`C-32`), limpia la imagen local (`docker rmi`) y el escaneo audita la imagen desde `$CI_REGISTRY`. Se documenta el riesgo del socket Docker compartido. | Parte II.2, IV.3 |
| **`C-04`** | Versionado / Release | Se fija como decisión arquitectónica **construir siempre los 7 servicios** por pipeline (sin `rules: changes` parciales) bajo el tag único `$CI_COMMIT_SHORT_SHA`, aplicando **release atómico** (`needs:` al job matricial completo antes de desplegar o promover). | Parte II.3 |
| **`C-05`** | Conectividad de Red | Se incorpora la **Fase 0 de Validaciones** con un job de diagnóstico para verificar la IP pública de salida del laboratorio, alcance SSH (22) y HTTPS (443) hacia AWS y límites de descarga (ampliado en `C-37`). | Parte VI.2, VII |
| **`C-06`** | Build Context | Se invierte la decisión de la v1: se adopta **contexto de build por servicio (`docker build -f <servicio>/Dockerfile <servicio>/`)** para que cada `<servicio>/.dockerignore` sea efectivo, reduciendo el tamaño del contexto y optimizando la caché. | Parte I.2, I.3 |
| **`C-07`** | Runtimes y EOL | Se auditan las versiones de runtime (`[VERIFICAR]`, ajustado en `C-35`): migración de los runtimes de Parte 1 (`node:20-alpine`, `golang:1.22`, `dotnet/sdk:8.0` / `aspnet:8.0`, `nginx:alpine` y `alpine`) hacia la **versión vigente con soporte, verificada en Fase 0** contra las fuentes oficiales, compilando Go con una versión soportada para eliminar los CVEs de la `stdlib` embebidos en el binario. | Parte I.4 |
| **`C-08`** | IaC Scanning | Se corrige el alcance de `trivy config` (cubre Dockerfiles, pero no `docker-compose.yml` `[VERIFICAR]`). Se complementa con **KICS** `[VERIFICAR]` y un **script de política propio (`scripts/validate-compose-policy.sh`)** que valida determinísticamente los requisitos del TP sobre `docker-compose.yml`. | Parte IV.2, IV.6 |
| **`C-09`** | SAST (Semgrep) | Se corrige el uso de `--error` en Semgrep: primero se genera el reporte JSON completo (`WARNING`/`INFO`/`ERROR`) y luego se ejecuta el gate filtrando estrictamente con `--severity ERROR --error` sobre imagen `semgrep/semgrep` con versión fijada `[VERIFICAR]`. | Parte IV.2, IV.3 |
| **`C-10`** | Política Trivy | Se elimina la contradicción entre `--ignore-unfixed` y `.trivyignore.yaml`: `--ignore-unfixed` gobierna las vulnerabilidades sin parche upstream (auditadas por sprint en `trivy-report` y contrastadas con CISA KEV), mientras que `.trivyignore.yaml` gobierna excepciones **con parche (`fixed`)** o reglas IaC postergadas con `expired_at`. Se documenta el caso de "pipeline rojo sin cambios de código". | Parte IV.2, IV.4 |
| **`C-11`** | Rate Limits | Se unifican `trivy-report` y `trivy-gate` en **un único job por servicio** (primero reporte con `--exit-code 0`, luego gate con `--exit-code 1 --skip-db-update`), reduciendo a la mitad las descargas de la DB de Trivy desde la IP compartida del laboratorio. Se suma login previo a Docker Hub y mirror ECR (`public.ecr.aws/aquasecurity/trivy-db`). | Parte IV.3 |
| **`C-12`** | Secretos en GitLab | Se incorporan las restricciones reales de GitLab: longitud mínima de 8 caracteres para variables `Masked` (`DB_USER`), `SSH_PRIVATE_KEY` como tipo `File` y `Protected`, variables con alcance por entorno (`staging` vs `production`), `docker login` enviando el token por `stdin` a través de SSH (nunca expandido remotamente sin existir), `docker logout` obligatorio post-pull y prohibición de `CI_DEBUG_TRACE` / `set -x`. | Parte VI.4 |
| **`C-13`** | Linting Políglota | Se completan los linters para las **6 tecnologías del stack + YAML**: `npm run build`/ESLint (`web`), ESLint/`node --check` (`api-pagos`), `flake8` (`api-clientes`), `mvn test-compile`/`verify` (`api-facturas`), `gofmt -l` + `go vet` (`api-transacciones`), `dotnet format --verify-no-changes` + `dotnet build -warnaserror` (`api-tarjetas`) y `yamllint`. | Parte IV.2, IV.7 |
| **`C-14`** | Higiene de Git | Se verifica con `git ls-files` la ausencia de `target/` y `node_modules/` en el índice de Git (solo existen en el disco local ignorados), se agenda la eliminación de `geolocation.go.orig`, `geolocation.go.patch` y `db/db/init-scripts`. | Parte I.2 |
| **`C-15`** | Gitleaks Historial | Se fija `GIT_DEPTH: 0` en el job de Gitleaks y se establece una corrida local previa sobre todo el historial de commits en la Fase 0. | Parte IV.2, VII |
| **`C-16`** | Deploy y Healthchecks | Se define la estrategia de AMI en EC2 (`Amazon Linux 2023` vs `Ubuntu 24.04 LTS` `[VERIFICAR]`), se agregan `healthchecks` en las **5 APIs** además de `db`, se corrige `apk add --no-cache ca-certificates` en Go, se documenta el trade-off de `apk/apt upgrade` vs pinning por digest y la mejora de usuarios de DB por servicio. | Parte I.2, VI.2 |
| **`C-17`** | Rollback y Concurrencia | Se implementa el mecanismo real de rollback mediante `environment:` (`staging` y `production`) y bloqueo de concurrencia con `resource_group:`. | Parte VI.1, VI.2 |
| **`C-18`** | Pipeline DAG | Se rediseña el pipeline como un **DAG (`needs: []`)** donde validaciones, linters y escaneos estáticos corren en paralelo con el `build`, bloqueando recién en el escaneo de imagen y la promoción. | Parte IV.1, VI.3 |
| **`C-19`** | GitLab CI Avanzado | Se incorporan `workflow: rules` (MR, `main`, tags `v*`), `.deploy-template` compartido, `interruptible: true`, `retry`, `timeout`, `cache` y preflight SSH con mensaje accionable. | Parte IV.1, VI.1, VI.2 |
| **`C-20`** | Live Check Robusto | Se especifica `curl` con `--retry 10 --retry-delay 6 --retry-all-errors` contra endpoints que consultan MariaDB, más **prueba negativa del puerto 80** en producción (`curl http://$EC2_IP` debe fallar). | Parte VI.1, VI.2 |
| **`C-21`** | Supply Chain | Se especifican labels OCI de trazabilidad y generación de SBOM CycloneDX como mejoras de alto valor (y firma `cosign` como mejora futura). | Parte IV.8 |
| **`C-22`** | ADRs | Se especifica la creación de `docs/adr/ADR-001` a `ADR-006` para documentar las decisiones arquitectónicas. | Parte V.3 |

### v2 → v2.1

| ID | Categoría | Cambio Aplicado en la Especificación v2.1 | Sección Destino |
|---|---|---|---|
| **`C-23`** | Docker Compose / Staging | Se elimina `docker-compose.staging.yml` porque en Docker Compose la lista `ports` de un override **se concatena** con la del base (publicaría `443` y `8416`, colisionando en `docker-alumnos01`). Se parametriza el puerto en el `docker-compose.yml` base como `"${WEB_HTTPS_PORT:-443}:443"`, se renombra `STAGING_HTTPS_PORT` a `WEB_HTTPS_PORT` en variables, jobs, environment URL y troubleshooting, y se ajusta `scripts/validate-compose-policy.sh` para aceptar esa forma parametrizada manteniendo prohibido el puerto `80`. | Parte IV.1, V.1, V.3, VII |
| **`C-24`** | Versionado / Compose | Se elimina el default `latest` de `IMAGE_TAG` reemplazando `${IMAGE_TAG:-latest}` por `${IMAGE_TAG:?IMAGE_TAG no definido}` en `docker-compose.yml`, de modo que Compose falle explícitamente si falta la variable en vez de desplegar `:latest` en silencio. | Parte IV.1, V.1, VII |
| **`C-25`** | Variables y Alcance por Entorno | Se especifica que `verify-staging` y `verify-production` declaren `environment: { name: staging, action: verify }` y `environment: { name: production, action: verify }` `[VERIFICAR soporte de action: verify en GitLab LabSys en Fase 0]` (o reciban `WEB_HTTPS_PORT`/`EC2_IP` por artifact `dotenv`) para recibir las variables con alcance por entorno. En `scripts/actualizar-variables-sesion.sh` se incluye `filter[environment_scope]=production` en el `PUT`, creación con `POST` si no existe, y `variable_type=file` para `SSH_PRIVATE_KEY`. | Parte V.1, V.2, V.3, VII |
| **`C-26`** | Pipelines de MR | Como `DOCKERHUB_TOKEN_RO` es `Protected` y no llega a pipelines de Merge Request desde ramas no protegidas, se hace condicional el `docker login` a Docker Hub en `build-images` (solo si la variable está definida; si no, pull anónimo con mensaje informativo). | Parte IV.2, V.3, VII |
| **`C-27`** | Trivy Auth y TLS | En `scan-images` se definen `TRIVY_USERNAME=$CI_REGISTRY_USER` y `TRIVY_PASSWORD=$CI_REGISTRY_PASSWORD` para autenticar a Trivy contra `$CI_REGISTRY`, y se agrega a la Fase 0 la prueba empírica de `trivy image` contra `$CI_REGISTRY` para verificar la aceptación del certificado TLS de `registry-alumnos.labsis.frc.utn.edu.ar:8443` (montando la CA de la facultad si corresponde). | Parte IV.2, VII |
| **`C-28`** | Labels e Higiene en VM | Como los labels en Compose aplican a contenedores y no a imágenes (y `docker image prune` sin `-a` solo borra *dangling* sin conservar las últimas `N`), se agrega `LABEL com.fintechnova.grupo=grupo16` en los 7 `Dockerfile` (junto con los labels OCI de `C-21`) y se reemplaza el `prune` por `scripts/cleanup-old-images.sh`, que filtra imágenes del grupo por label, las ordena por fecha y conserva las últimas `N` (ej. `N=3`). | Parte V.1, VII |
| **`C-29`** | Rigor en Resultados | Se reemplazan las afirmaciones de resultados aún no medidos en la Parte VI por marcadores `[COMPLETAR EN FASE 5]`, se explicita que los USD 2.250 de la Pregunta 4 son un supuesto hipotético de negocio, y se suma en la Fase 5 la tarea de medir la duración real del pipeline con DAG frente a una corrida en serie. | Parte VI.1, VI.2, VII |
| **`C-30`** | Medición Antes / Después | Dado que la base de vulnerabilidades de Trivy cambia a diario, se establece que el escaneo oficial "Antes" (imágenes de Parte 1 resguardadas en Docker Hub bajo `:parte1` y por digest en `docs/evidencia/parte1-digests.md`, `C-36`) y "Después" (imágenes de Parte 2) se ejecute **el mismo día, con la misma versión de Trivy y la misma base de datos** en la Fase 5, registrando fecha y versión de la base. La medición de la Fase 1 queda como referencia de trabajo. | Parte V.2, VII |
| **`C-31`** | Ajustes de Consistencia y Operación | (1) Se precisa que `fededlV` es la cuenta personal de un integrante usada por el grupo en el contexto académico y se documenta la dependencia de sus tokens en `ADR-002` y `SEGURIDAD.md`; (2) se marcan los 5 endpoints `/api/*` con `[VERIFICAR contra los location de web/nginx/nginx.conf]` sumándolo a la Fase 1; (3) en el Bloque 4 de la demo se muestra la última ejecución terminada y, como mucho, se relanza en vivo solo `verify-production`; (4) se unifica "5 lenguajes" a "6 tecnologías del stack"; y (5) se documenta que `deploy-production` (`when: manual`, `allow_failure: false`) deja los pipelines de `main` en estado esperado `blocked` hasta su ejecución manual. | Encabezado, Parte V.1, V.2, V.4, VI.1, VI.2, VII |

### v2.1 → v2.2

| ID | Categoría | Cambio Aplicado en la Especificación v2.2 | Sección Destino |
|---|---|---|---|
| **`C-32`** | Registry Externo y Esquema de Nombres | Registry externo de la cátedra (`registry-alumnos.labsis.frc.utn.edu.ar:8443`, con credenciales definidas manualmente a nivel grupo), eliminación de `$CI_REGISTRY_IMAGE` (inexistente por no usarse el Container Registry integrado de GitLab), validación temprana fail-fast (`: "${CI_REGISTRY:?CI_REGISTRY no definido}"`, `: "${ALUMNO:?ALUMNO no definido}"`) y adopción del esquema de nombres planos con sufijo obligatorio por grupo: `$CI_REGISTRY/<servicio>-$ALUMNO:<tag>` con `ALUMNO: grupo16`. | Parte II.1, II.2, III.1, III.2, IV.2, V.1, V.2, V.3, V.4, VII |
| **`C-33`** | Docker Compose / Nombres de Imagen | Parametrización del `docker-compose.yml` con `REGISTRY_BASE` e `IMAGE_SUFFIX` (`${REGISTRY_BASE:-docker.io/fededlv}/<servicio>${IMAGE_SUFFIX:-}:${IMAGE_TAG:?IMAGE_TAG no definido}`) para soportar los dos esquemas de nombres: laboratorio (`$CI_REGISTRY/<servicio>-grupo16:<tag>`) y Docker Hub (`docker.io/fededlv/<servicio>:<tag>`, sin sufijo). | Parte II.1, IV.1, V.1, V.2, V.3, V.4, VII |
| **`C-34`** | Fase 0 / Verificación de Push y TLS | Verificación empírica en Fase 0 del esquema de nombres planos mediante `docker push` de prueba (`$CI_REGISTRY/fase0-diag-grupo16:<tag>`, con criterio de corte y consulta a docentes si devuelve `denied`/`unauthorized`), e integración de la variable de grupo `CA_CERTIFICATE` para verificar el TLS del registry en los jobs de Docker y de Trivy. | Parte IV.2, V.1, V.3, V.4, VII |

### v2.2 → v2.3

| ID | Categoría | Cambio Aplicado en la Especificación v2.3 | Sección Destino |
|---|---|---|---|
| **`C-35`** | Runtimes y Ciclo de Vida | Se reemplazan los números concretos de versión objetivo de **Go, Alpine, Node, NGINX y .NET** por la fórmula **"versión vigente con soporte, verificada en Fase 0"** (`[VERIFICAR]` contra `go.dev/doc/devel/release`, `alpinelinux.org/releases`, `nodejs.org`, `nginx.org` y el ciclo de vida oficial de `.NET` de Microsoft). Se suma en Fase 0 la tarea de registrar en una tabla la versión elegida, fecha de fin de soporte y URL consultada (usada exclusivamente en Fase 1), bajo el criterio estricto de no elegir ninguna versión con fin de soporte anterior a la fecha prevista de la defensa del TP, manteniendo el objetivo de `C-07` de compilar Go con versión soportada para eliminar los CVEs de la `stdlib` en el binario. | Parte I.2, I.4, V.1, VII |
| **`C-36`** | Línea Base Parte 1 y Promoción sin `:latest` | Para preservar las imágenes de la Parte 1 en `docker.io/fededlv/<servicio>` antes de la primera promoción: (1) en Fase 0 un integrante releva los tags actuales en Docker Hub (`[VERIFICAR]`), registra los digests (`sha256:...`) en `docs/evidencia/parte1-digests.md` y las re-etiqueta con el tag inmutable `parte1` (`docker.io/fededlv/<servicio>:parte1`); (2) **`promote-images` deja de publicar `:latest`** y publica únicamente `:$CI_COMMIT_SHORT_SHA` (y `:$CI_COMMIT_TAG` en tags `v*`), dado que Compose exige `${IMAGE_TAG:?...}` explícito; y (3) la Fase 5 escanea `fededlv/<servicio>:parte1` (o sus digests) contra las imágenes de la Parte 2. | Parte III.1, III.2, V.2, VII |
| **`C-37`** | Matriz de Conectividad y Puerta SSH a AWS | Se incorpora al job de diagnóstico de la Fase 0 una **matriz completa de conectividad saliente** desde `runner-without-dind` (Docker Hub, `ghcr.io`, `public.ecr.aws`, `semgrep.dev`, Maven Central, NuGet, npm, PyPI, proxy de módulos de Go, repositorios OS de imágenes base, `$CI_REGISTRY`, `docker-alumnos01`, y puertos 22/443 hacia una EC2 de prueba) exigiendo documentar impacto y acción ante cualquier falla. Se convierte la prueba de salida SSH (puerto 22) hacia AWS en una **puerta de decisión explícita**: si falla, no se avanza a la Fase 4, se consulta a los docentes y se evalúan las alternativas `[VERIFICAR]` (AWS SSM por HTTPS, runner registrado en la EC2 o la vía que indique la cátedra), registrando la decisión en un nuevo ADR (`ADR-007`). | Parte V.1, V.2, V.4, VII |

---

## Parte I: Auditoría Profunda del Estado Actual del Proyecto (Base de Parte 1)

### 1. Radiografía General del Repositorio

- **Repositorio GitLab LabSys:** `https://labsys.frc.utn.edu.ar/gitlab/desarrollo-y-operaciones-devops/tps-2026/grupo-16/tp2026-grupo16.git`
- **Equipo (4 integrantes):** de la Vega (95680), Escobar (93052), López Mora (96274), Alfonso (96742).
  - *Implicancia en el stack:* Al ser un grupo de 4 integrantes, **no** corresponde desplegar `web2` (requerido únicamente para grupos de 5 integrantes). El sistema consta de **7 contenedores**: `web`, `db`, `api-clientes`, `api-pagos`, `api-facturas`, `api-transacciones` y `api-tarjetas`.

### 2. Auditoría Microservicio por Microservicio y Deuda Técnica Detectada

| Servicio | Estado Actual (Parte 1) | Hallazgos Críticos y Deuda Detectada | Acción Correctiva en Parte 2 |
|---|---|---|---|
| **`web`**<br>([`web/Dockerfile`](web/Dockerfile)) | Multistage `node:20-alpine` → `nginx:alpine`. TLS autofirmado en runtime ([`entrypoint.sh`](web/entrypoint.sh)). Proxy con DNS dinámico en [`nginx.conf`](web/nginx/nginx.conf). | 1. `node:20-alpine` alcanzó EOL en abril de 2026 (`C-07`).<br>2. `FROM nginx:alpine` no fija versión menor (Hadolint `DL3007`).<br>3. `COPY web/...` asume contexto de build en la raíz (`.` en lugar de `web/`), haciendo que Docker ignore [`web/.dockerignore`](web/.dockerignore) (`C-06`).<br>4. Link roto en [`web/SEGURIDAD.md`](web/SEGURIDAD.md) (`capturas/advertencia_tls.png`). | 1. Migrar build a la **versión vigente con soporte de Node, verificada en Fase 0** (`[VERIFICAR en nodejs.org]`, `C-35`) y runtime a la **versión vigente con soporte de la rama `stable` de NGINX sobre Alpine, verificada en Fase 0** (`[VERIFICAR en nginx.org y alpinelinux.org/releases]`, `C-35`).<br>2. Cambiar `COPY` a contexto propio `web/` (`C-06`).<br>3. Agregar `healthcheck` HTTP/HTTPS y corregir link en `web/SEGURIDAD.md`. |
| **`api-clientes`**<br>([`api-clientes/Dockerfile`](api-clientes/Dockerfile)) | Multistage `python:3.11-slim`, venv en `/opt/venv`, ejecuta como `USER appuser`. SQL parametrizado en [`main.py`](api-clientes/main.py). | 1. Ya usa contexto propio (`api-clientes/`), lo cual contradecía a los otros 5 servicios y al `README.md`.<br>2. [`main.py`](api-clientes/main.py) mezcla tabulaciones (`\t`) y sentencias en una sola línea (`if cursor: cursor.close()`), fallando en `flake8` (`W191`, `E701`).<br>3. En el disco local existen `api-clientes/venv/` y `__pycache__/` (ignorados por Git según `git status --ignored`, pero presentes localmente `C-14`). | 1. Mantener el contexto por servicio (`api-clientes/`) como estándar para todo el proyecto (`C-06`).<br>2. Formatear `main.py`, `app.py` y `db_config.py` bajo PEP8 (4 espacios) para pasar `flake8` sin errores (`C-13`).<br>3. Agregar `healthcheck` en compose usando `python -c "import urllib.request; urllib.request.urlopen('http://localhost:8080/')" ` (`C-16`). |
| **`api-pagos`**<br>([`api-pagos/Dockerfile`](api-pagos/Dockerfile)) | Single-stage `node:20-alpine`, `USER node`, pool MySQL y timeout de 5s hacia API externa en [`exchangeRate.js`](api-pagos/src/exchangeRate.js). | 1. **Bug en [`api-pagos/.dockerignore`](api-pagos/.dockerignore):** Línea 1 dice `node_moules/` (falta la `d`), por lo que no ignora `node_modules/` (`C-06`).<br>2. **Copy-paste erróneo en [`api-pagos/SEGURIDAD.md`](api-pagos/SEGURIDAD.md):** Menciona `api-clientes`, `appuser` y `Flask`.<br>3. `node:20-alpine` en EOL (`C-07`) y flag deprecado `npm ci --only=production`. | 1. Corregir `node_modules/` en [`api-pagos/.dockerignore`](api-pagos/.dockerignore) (que ahora sí tendrá efecto gracias al contexto por servicio `api-pagos/`).<br>2. Migrar a la **versión vigente con soporte de Node, verificada en Fase 0** (`[VERIFICAR en nodejs.org]`, `C-35`) y usar `npm ci --omit=dev`.<br>3. Corregir `api-pagos/SEGURIDAD.md` y agregar `healthcheck`. |
| **`api-facturas`**<br>([`api-facturas/Dockerfile`](api-facturas/Dockerfile)) | Multistage `maven:3.9-eclipse-temurin-21` → `eclipse-temurin:21-jre`. Heap limitado con `-Xmx256m`. | 1. **Ejecuta como `root`:** El `Dockerfile` no tiene instrucción `USER`, contradiciendo [`api-facturas/SEGURIDAD.md`](api-facturas/SEGURIDAD.md) y [`api-facturas/README.md`](api-facturas/README.md).<br>2. Usa contexto raíz (`COPY api-facturas/...`).<br>3. En disco local existe `api-facturas/target/` (no versionado en Git, verificado con `git ls-files`, `C-14`). | 1. Crear grupo/usuario del sistema (`appgroup`/`appuser`) y declarar `USER appuser`.<br>2. Ajustar `COPY` al contexto propio `api-facturas/` (`C-06`).<br>3. Evaluar variante `-alpine` de la imagen JRE LTS con soporte verificada en Fase 0 `[VERIFICAR]` para reducir CVEs de la capa OS y agregar `healthcheck` contra `http://localhost:8080/facturas`. |
| **`api-transacciones`**<br>([`api-transacciones/Dockerfile`](api-transacciones/Dockerfile)) | Multistage `golang:1.22` → `alpine`. Binario estático `CGO_ENABLED=0`. Resiliencia ante caída de `ipwho.is`. | 1. **Ejecuta como `root`:** No declara `USER`, contradiciendo [`api-transacciones/SEGURIDAD.md`](api-transacciones/SEGURIDAD.md).<br>2. Usa `FROM alpine` sin versión (`DL3006`).<br>3. `golang:1.22` está en EOL desde 2025: **Trivy detecta los CVEs de la stdlib de Go embebidos dentro del binario compilado** (`C-07`).<br>4. Archivos basura trackeados en Git: [`geolocation.go.orig`](api-transacciones/geolocation.go.orig) y [`geolocation.go.patch`](api-transacciones/geolocation.go.patch) (`C-14`). | 1. Migrar builder a la **versión vigente con soporte de Go, verificada en Fase 0** (`[VERIFICAR en go.dev/doc/devel/release]`) para eliminar los CVEs de la `stdlib` embebidos en el binario (`C-07`, `C-35`), y runtime a la **versión vigente con soporte de Alpine, verificada en Fase 0** (`[VERIFICAR en alpinelinux.org/releases]`, `C-35`).<br>2. Instalar certificados con `apk add --no-cache ca-certificates` (`C-16`), crear usuario sin privilegios y declarar `USER appuser`.<br>3. Ajustar contexto a `api-transacciones/` y eliminar `.orig` y `.patch` con `git rm`. |
| **`api-tarjetas`**<br>([`api-tarjetas/Dockerfile`](api-tarjetas/Dockerfile)) | Multistage `dotnet/sdk:8.0` → `dotnet/aspnet:8.0`. Ejecuta como `USER $APP_UID`. | 1. `.NET 8` alcanza fin de soporte en noviembre de 2026 (`C-07`).<br>2. Faltan `SEGURIDAD.md` y `ERRORES.md` propios; [`api-tarjetas/README.md`](api-tarjetas/README.md) aún dice *"no incluye Dockerfile"*.<br>3. Usa contexto raíz y duplica `.dockerignore` y `Dockerfile.dockerignore`. | 1. Migrar a la **versión vigente con soporte de .NET, verificada en Fase 0** (`[VERIFICAR en el ciclo de vida oficial de .NET de Microsoft]`, `C-35`, cumpliendo el criterio obligatorio de que su fin de soporte sea posterior a la fecha prevista de defensa del TP).<br>2. Pasar a contexto propio `api-tarjetas/`, eliminar `Dockerfile.dockerignore` redundante y crear su documentación. |
| **`db`**<br>([`db/Dockerfile`](db/Dockerfile)) | `mariadb:11.8.9-ubi9`, copia `init-scripts/`, limpia CRLF con `sed` y vuelve a `USER mysql`. | 1. Sin `healthcheck` en `docker-compose.yml`.<br>2. Carpeta vacía local `db/db/init-scripts` creada con `root` (`C-14`).<br>3. Un único usuario `DB_USER` tiene permisos sobre las 5 bases lógicas (`C-16`). | 1. Pasar a contexto propio `db/` y eliminar `db/Dockerfile.dockerignore`.<br>2. Agregar `healthcheck` en `docker-compose.yml` verificando disponibilidad de `healthcheck.sh` o `mariadb-admin ping` en la imagen UBI9 `[VERIFICAR]` (`C-16`).<br>3. Limpiar `db/db/`. |

### 3. Decisión sobre el Contexto de Build y `.dockerignore` (`C-06`)

En la Parte 1 existía una mezcla: `api-clientes` y `api-pagos` se construían pasando su subdirectorio como contexto (`docker build ... api-clientes/`), mientras que los otros 5 servicios usaban la raíz del repositorio (`docker build -f <servicio>/Dockerfile .`).

- **Problema de construir desde la raíz (`.`):** Cuando el contexto es `.`, el motor de Docker estándar lee únicamente el `.dockerignore` de la raíz e **ignora por completo `<servicio>/.dockerignore`**. Además, envía innecesariamente el resto del monorepo al daemon en cada build.
- **Decisión adoptada en v2 (`ADR-004`):** Estandarizar los **7 servicios para que construyan con contexto en su propio subdirectorio**:
  ```bash
  docker build -f <servicio>/Dockerfile <servicio>/
  ```
  Con esto:
  1. Cada `<servicio>/.dockerignore` se aplica de forma nativa y efectiva (haciendo que la corrección `node_moules/` → `node_modules/` en [`api-pagos/.dockerignore`](api-pagos/.dockerignore) funcione realmente).
  2. La caché de capas de Docker solo se invalida cuando cambian archivos dentro de `<servicio>/`.
  3. Se eliminan los archivos `Dockerfile.dockerignore` acoplados a BuildKit.

### 4. Auditoría de Versiones de Runtime y Ciclo de Vida (`C-07`, `C-35`)

Aplicando la estrategia **"Primero reducir, después aceptar"**, la mayor reducción de vulnerabilidades (`CRITICAL` y `HIGH`) se logra actualizando los runtimes que han entrado o están por entrar en End-of-Life (EOL).

> [!IMPORTANT]
> **Criterio Obligatorio de Selección de Runtimes (`C-35`):**
> 1. **Ningún número de versión objetivo se asume sin verificación previa:** En la **Fase 0** se relevan las fuentes oficiales de cada tecnología y se registra en una tabla la versión elegida, su fecha de fin de soporte y la URL consultada. La **Fase 1** utiliza exclusivamente los valores registrados en esa tabla.
> 2. **Regla de vigencia:** **No se elige ninguna versión cuyo fin de soporte (EOL) sea anterior a la fecha prevista de la defensa del TP.**

| Imagen Actual (Parte 1) | Servicio(s) | Estado y Fuente Oficial a Consultar `[VERIFICAR]` | Acción Planificada para Parte 2 (`C-07`, `C-35`) |
|---|---|---|---|
| `node:20-alpine` | `web` (build), `api-pagos` | **EOL desde abril de 2026** — `[VERIFICAR calendario de releases en nodejs.org]` | Migrar a la **versión vigente con soporte de Node, verificada en Fase 0** (`[VERIFICAR en nodejs.org — calendario de releases LTS activos y compatibilidad con Vite / Express]`, sobre base Alpine vigente). |
| `golang:1.22` | `api-transacciones` (build) | **EOL desde febrero de 2025** (Go soporta solo las dos últimas versiones mayores) — `[VERIFICAR en go.dev/doc/devel/release]` | Migrar a la **versión vigente con soporte de Go, verificada en Fase 0** (`[VERIFICAR en go.dev/doc/devel/release]`) y actualizar la directiva `go` en `go.mod`. **Crítico (`C-07`):** Trivy inspecciona los metadatos del binario compilado en Go y reporta todos los CVEs de la librería estándar (`stdlib`) del compilador usado, aunque la imagen final sea `alpine`. |
| `mcr.microsoft.com/dotnet/sdk:8.0` y `aspnet:8.0` | `api-tarjetas` | **Fin de soporte en noviembre de 2026** — `[VERIFICAR en el ciclo de vida oficial de .NET de Microsoft]` | Migrar a la **versión vigente con soporte de .NET, verificada en Fase 0** (`[VERIFICAR en el ciclo de vida oficial de .NET de Microsoft y compatibilidad con MySqlConnector]`, actualizando `sdk`, `aspnet` y `<TargetFramework>`), cumpliendo el criterio obligatorio de no elegir ninguna versión cuyo fin de soporte sea anterior a la fecha prevista de defensa del TP (`C-35`). |
| `nginx:alpine` (sin tag) | `web` (runtime) | Tag mutable sin versión fija — `[VERIFICAR rama stable en nginx.org]` | Fijar a la **versión vigente con soporte de la rama `stable` de NGINX sobre Alpine, verificada en Fase 0** (`[VERIFICAR en nginx.org (rama stable) y alpinelinux.org/releases]`). |
| `alpine` (sin tag) | `api-transacciones` (runtime) | Tag mutable sin versión fija — `[VERIFICAR ramas soportadas en alpinelinux.org/releases]` | Fijar a la **versión vigente con soporte de Alpine Linux, verificada en Fase 0** (`[VERIFICAR en alpinelinux.org/releases]`). |
| `eclipse-temurin:21-jre` | `api-facturas` | Java LTS — `[VERIFICAR vigencia de soporte en adoptium.net]` | Mantener versión LTS vigente con soporte verificada en Fase 0; evaluar variante `-alpine` `[VERIFICAR]` para disminuir CVEs de paquetes Debian/Ubuntu. |
| `python:3.11-slim` | `api-clientes` | Python — `[VERIFICAR vigencia de soporte en devguide.python.org/versions]` | Mantener o actualizar a la versión vigente con soporte verificada en Fase 0 si reduce CVEs de la imagen base Debian `[VERIFICAR]`. |
| `mariadb:11.8.9-ubi9` | `db` | MariaDB LTS — `[VERIFICAR vigencia de soporte en mariadb.org]` | Mantener versión LTS vigente con soporte verificada en Fase 0. |

> [!NOTE]
> **Trade-off sobre `apk upgrade` / `apt-get upgrade` en Dockerfiles (`C-16`):**
> Ejecutar `apk upgrade --no-cache` o `apt-get upgrade -y` dentro del `Dockerfile` permite aplicar parches de seguridad publicados después del último build de la imagen oficial, pero introduce dos contrapartidas: (1) pierde determinismo estricto entre builds realizados en fechas distintas y (2) Hadolint lo advierte con las reglas `DL3017` / `DL3005` `[VERIFICAR comportamiento con la versión fijada de Hadolint]`.
> En `SEGURIDAD.md` documentaremos este trade-off explicando que la práctica madura en la industria consiste en **fijar la imagen base por digest (`@sha256:...`) y reconstruir periódicamente con `docker build --pull`**.

---

## Parte II: Nueva Arquitectura de Entornos, Registries y Runners

### 1. Aclaración Oficial de la Cátedra y Diseño de Dos Entornos (`C-01`, `C-32`, `C-33`, `ADR-001`, `ADR-002`)

Con posterioridad a la publicación del enunciado original, la cátedra precisó que existen **dos modalidades válidas de despliegue** bajo el circuito obligatorio:
`Evento (push o tag) → Controles estáticos (SAST, linters, etc.) → Build → Deploy → Live check desde CI/CD (curl)`

1. **Opción Servidor del Laboratorio (`docker-alumnos01`):** Utiliza el **registry externo del laboratorio** (`$CI_REGISTRY` / `registry-alumnos.labsis.frc.utn.edu.ar:8443`), con credenciales definidas por la cátedra a nivel grupo (`CI_REGISTRY`, `CI_REGISTRY_USER`, `CI_REGISTRY_PASSWORD`, `CA_CERTIFICATE`), y el runner `ssh-docker-alumnos01`, que ya tienen conectividad preconfigurada dentro de la red del laboratorio (`C-32`).
2. **Opción AWS EC2 (Sandbox de AWS Academy):** Las imágenes se publican en **Docker Hub** y el pipeline despliega en la instancia EC2 mediante **SSH**.

#### Decisión Estratégica del Grupo 16: Integrar Ambos Entornos (Staging + Production)

En lugar de elegir solo uno, el equipo implementa un flujo de entrega continua de dos etapas donde **la misma imagen inmutable (mismo `$CI_COMMIT_SHORT_SHA`) se valida primero en el laboratorio (`staging`) y, únicamente si supera el live check automático, se promueve a Docker Hub (`fededlv`) para desplegarse en AWS EC2 (`production`)**:

| Dimensión | Entorno **Staging** (Pre-producción) | Entorno **Production** (Producción) |
|---|---|---|
| **Infraestructura destino** | VM compartida del laboratorio `docker-alumnos01` | Instancia EC2 en el Sandbox de AWS Academy (`us-east-1`) |
| **Container Registry** | **Registry externo del laboratorio (`$CI_REGISTRY`)** con credenciales definidas por la cátedra a nivel grupo — actúa como *Registry de Candidatos* | **Docker Hub (`docker.io/fededlv`)** — actúa como *Registry de Release* |
| **Esquema de nombres de imagen (`C-32`, `C-33`)** | `$CI_REGISTRY/<servicio>-$ALUMNO:<tag>` (con `ALUMNO: grupo16`, sufijo obligatorio en registry compartido) | `docker.io/fededlv/<servicio>:<tag>` (sin sufijo) |
| **Runner de despliegue** | `ssh-docker-alumnos01` (ejecuta directamente en la VM) | `runner-without-dind` (o el verificado en Fase 0), conectando por SSH a la EC2 |
| **Condición de disparo** | **Automático** en cada push a `main` y en tags `v*` | **Manual (`when: manual`)** en `main` (para no fallar cuando el sandbox de 2h está apagado); **automático** en tags `v*` |
| **Verificación (Live check)** | `curl` con reintentos contra el puerto de staging en `docker-alumnos01` | `curl` por HTTPS (`:443`) a la IP pública de la EC2 + **prueba negativa del puerto 80** |
| **Entorno y bloqueo GitLab** | `environment: staging` + `resource_group: staging` | `environment: production` + `resource_group: production` |

#### Política de Nombres de Imágenes y Parametrización (`C-32`, `C-33`)

El registry de la cátedra es externo al proyecto (no es el Container Registry integrado de GitLab) y es compartido por todos los grupos de la materia, por lo que utiliza nombres planos con sufijo obligatorio por grupo:

| Entorno | Registry | Formato | Variables en `.env` / Compose |
|---|---|---|---|
| **Staging / candidatas** | `$CI_REGISTRY` (laboratorio) | `$CI_REGISTRY/<servicio>-$ALUMNO:<tag>` con `ALUMNO: grupo16` | `REGISTRY_BASE=$CI_REGISTRY`<br>`IMAGE_SUFFIX=-grupo16` (`-$ALUMNO`) |
| **Production / release** | Docker Hub | `docker.io/fededlv/<servicio>:<tag>` (sin sufijo) | `REGISTRY_BASE=docker.io/fededlv`<br>`IMAGE_SUFFIX=` *(vacío)* |

Donde `<servicio>` toma los 7 valores del stack (`web`, `db`, `api-clientes`, `api-pagos`, `api-facturas`, `api-transacciones`, `api-tarjetas`), `<tag>` es `$CI_COMMIT_SHORT_SHA`, y en [`docker-compose.yml`](docker-compose.yml) cada servicio declara:
```yaml
${REGISTRY_BASE:-docker.io/fededlv}/<servicio>${IMAGE_SUFFIX:-}:${IMAGE_TAG:?IMAGE_TAG no definido}
```

> [!WARNING]
> **Encuadre Arquitectónico Honesto (Obligatorio en Documentación y Sprint Demo):**
> Contar con dos entornos (`staging` en el laboratorio y `production` en AWS) **NO constituye Alta Disponibilidad (HA) de la aplicación**. No existe balanceo de carga ni failover automático de DNS entre la UTN y AWS, las bases de datos son independientes y `docker-alumnos01` solo es accesible desde la red interna del laboratorio.
>
> **¿Qué valor real aporta entonces este diseño al negocio y al equipo?**
> Aporta **resiliencia en el proceso de entrega y aseguramiento de calidad**:
> 1. **Protección del presupuesto y tiempo del Sandbox:** Permite desarrollar, probar y depurar el pipeline de CI/CD las 24 horas en `staging` sin consumir sesiones de 2 horas de AWS Academy.
> 2. **Promoción de artefactos probados (*Build Once, Deploy Anywhere*):** Ninguna imagen llega a Docker Hub ni a producción sin haber levantado y respondido correctamente a consultas reales de base de datos en `staging`.
> 3. **Plan de Contingencia (Plan B) para la Sprint Demo:** Si el día de la presentación el Sandbox de AWS presenta una caída o problema de red externo, el equipo puede demostrar el flujo completo en vivo sobre `staging` respaldado por las capturas y evidencias de la sesión de `production`.

### 2. Análisis de Runners y Seguridad en un Daemon Compartido (`C-03`, `C-32`)

![Instance Runners disponibles en el proyecto](capturas/runners_instance.png)
![Group Runners de la cátedra DevOps](capturas/runners_group.png)

- **`runner-without-dind` (#22) y `devops-runner` (#12):** Ejecutan los jobs de validación, seguridad estática, build, escaneo de imágenes, promoción a Docker Hub y deploy por SSH a AWS EC2.
- **`ssh-docker-alumnos01` (#24):** Ejecuta exclusivamente el job `deploy-staging` dentro de la VM `docker-alumnos01`.

> [!CAUTION]
> **Riesgo del Entorno Compartido (`C-03`, `C-32`):**
> El runner `runner-without-dind` monta el socket `/var/run/docker.sock` del host físico del laboratorio, el cual es **compartido por todos los grupos de la cátedra**. Esto implica que cualquier contenedor o imagen local dejada en ese daemon es visible para otros jobs en el mismo host.
>
> **Reglas de diseño obligatorias que aplicamos para mitigar este riesgo:**
> 1. **Cero dependencia de imágenes locales entre jobs y validación fail-fast (`C-32`):** Todos los jobs que arman nombres de imagen (`build-images`, `scan-images`, `deploy-staging`, `promote-images`) ejecutan al inicio una validación temprana fail-fast (`: "${CI_REGISTRY:?CI_REGISTRY no definido}"` y `: "${ALUMNO:?ALUMNO no definido}"`) para cortar con un mensaje claro si alguna variable estuviera vacía. El job `build-images` construye la imagen etiquetándola con el sufijo de grupo (`$CI_REGISTRY/<servicio>-$ALUMNO:$CI_COMMIT_SHORT_SHA`, con `ALUMNO: grupo16`), la sube inmediatamente al registry externo del laboratorio y elimina la etiqueta local en su `after_script` (`docker rmi`).
> 2. **Escaneo y promoción desde el Registry:** Tanto `scan-images` como `promote-images` descargan la imagen por su ruta completa `$CI_REGISTRY/<servicio>-$ALUMNO:$CI_COMMIT_SHORT_SHA`, por lo que funcionan sin importar en qué runner caiga cada job y sin pisar imágenes de otros grupos en el registry compartido.
> 3. **Cero secretos en `--build-arg` ni en capas de imágenes:** Ningún secreto se pasa jamás durante el `docker build`.

### 3. Apartamiento Explícito respecto de la Guía de Referencia de la Cátedra

Tomamos la guía de la Clase 13 (`clase-13-analisis-de-codigo-y-seguridad-en-cicd/.gitlab-ci.yml`) para adoptar el esquema de nombres planos en el registry del laboratorio (`$CI_REGISTRY/<servicio>-$ALUMNO:$CI_COMMIT_SHORT_SHA` con `ALUMNO: grupo16`) y conocer los nombres de runners y convenciones de la VM del laboratorio, pero **nos apartamos explícitamente de sus simplificaciones pedagógicas** por motivos de seguridad e ingeniería:

| Práctica en la Guía de Clase 13 | Qué Implementa el Grupo 16 | Justificación Técnica y de Seguridad |
|---|---|---|
| `docker login -p "$CI_REGISTRY_PASSWORD"` | `echo "$PASS" \| docker login -u "$USER" --password-stdin` | Pasar la contraseña con `-p` la expone en texto plano en la tabla de procesos (`ps aux`) del host compartido y genera advertencias de inseguridad en Docker. |
| `aquasec/trivy:latest` (tags flotantes) | Versiones fijadas en todas las herramientas (`aquasec/trivy:<ver>`, `semgrep/semgrep:<ver>`, `hadolint/hadolint:<ver>`) `[VERIFICAR]` | Garantiza que el pipeline sea reproducible y no se rompa sorpresivamente por un cambio de interfaz en una versión mayor de la herramienta. |
| `allow_failure: true` en build y escaneos | **`allow_failure: false`** (por defecto) en todos los gates de calidad y seguridad | `allow_failure: true` deja el pipeline "verde con advertencias amarillas" aunque la herramienta falle o detecte vulnerabilidades críticas, anulando el propósito del control. |
| Escanear `:latest` después de publicar | Escanear la imagen candidata `:$CI_COMMIT_SHORT_SHA` **antes** de desplegar en staging y **antes** de promover a Docker Hub | Garantiza trazabilidad exacta entre el código auditado y el binario desplegado, e impide publicar en el registry de producción (`fededlv`) imágenes que no superaron el gate. |
| `CI_DEBUG_TRACE: "true"` (comentado) | **Estrictamente prohibido** (y sin `set -x` en bloques con credenciales) | `CI_DEBUG_TRACE` vuelca en el log público del job todas las variables de entorno, incluyendo tokens y claves privadas. |

### 4. Tag Único por Pipeline y Release Atómico (`C-04`, `ADR-005`)

- **Decisión:** Cada corrida del pipeline construye **siempre los 7 microservicios** etiquetados con el mismo `$CI_COMMIT_SHORT_SHA`. No se utiliza `rules: changes:` para construir solo servicios modificados.
- **Por qué:** Nuestro [`docker-compose.yml`](docker-compose.yml) parametriza todo el stack con una única variable `IMAGE_TAG=$CI_COMMIT_SHORT_SHA`. Si un commit modificara solo `api-pagos` y omitiéramos el build de los otros 6 servicios, no existirían imágenes con el tag del nuevo commit para `web`, `db`, etc., y el `docker compose pull` fallaría en el despliegue. Gracias a que usamos contexto por servicio (`C-06`) y caché de capas, reconstruir un servicio sin cambios toma pocos segundos y garantiza un **Release Atómico**: o las 7 imágenes del commit superan todos los controles y avanzan juntas, o no se promueve ninguna.

---

## Parte III: Diagramas de Arquitectura y del Pipeline v2 (`Sección 6.3`)

### 1. Diagrama de Arquitectura Multi-Entorno y Promoción de Artefactos

```mermaid
flowchart TB
    DEV["Equipo Grupo 16<br>(git push main / tag v*)"] --> GL["GitLab LabSys<br>(Repositorio + CI/CD)"]

    subgraph LAB ["Red Laboratorio UTN FRC (192.168.10.x)"]
        GL --> RUNNER_BUILD["Runner: runner-without-dind<br>(Lint, SAST, Build, Scan, Promote, Deploy Prod)"]
        RUNNER_BUILD -->|"1. Push $CI_REGISTRY/<svc>-$ALUMNO:<sha>"| REG_LAB[("Registry Externo del Laboratorio<br>registry-alumnos.labsis.frc.utn.edu.ar:8443")]
        RUNNER_BUILD -->|"2. Trivy Scan <svc>-$ALUMNO:<sha>"| REG_LAB

        RUNNER_STG["Runner: ssh-docker-alumnos01"] -->|"3. Pull <svc>-$ALUMNO:<sha>"| REG_LAB
        RUNNER_STG -->|"4. docker compose up"| VM_STG["Entorno STAGING<br>VM docker-alumnos01<br>Stack FinTech Nova (:puerto-grupo16)"]
        RUNNER_BUILD -->|"5. Live Check Staging (curl)"| VM_STG
    end

    subgraph CLOUD ["Internet / Nube Pública"]
        RUNNER_BUILD -->|"6. Promote :<sha> (y :<tag> en v*, sin :latest)<br>(solo si Staging OK, DOCKERHUB_TOKEN_RW)"| DH[("Docker Hub Release Registry<br>docker.io/fededlv/<svc>:<sha>")]
        
        subgraph AWS ["Entorno PRODUCTION — AWS Academy Sandbox (us-east-1)"]
            SG["Security Group tp-devops-https<br>443: 0.0.0.0/0 | 22: IP Lab | 80: CERRADO"]
            EC2["AWS EC2 (t3.medium)<br>Stack FinTech Nova (HTTPS :443)<br>web + 5 APIs + MariaDB"]
            SG --> EC2
        end

        RUNNER_BUILD ==>|"7. Deploy vía SSH + SCP .env"| EC2
        EC2 -.->|"8. Pull Release :<sha><br>(DOCKERHUB_TOKEN_RO)"| DH
        RUNNER_BUILD ==>|"9. Live Check HTTPS :443<br>+ Prueba Negativa :80"| SG
    end
```

### 2. Diagrama del Pipeline como DAG (`C-18`, `C-19`, `C-32`, `C-36`)

El pipeline utiliza un **Grafo Acíclico Dirigido (DAG)** mediante `needs:`. Los controles estáticos (linting, secretos, SAST, SCA, IaC) se ejecutan **en simultáneo con la compilación de las 7 imágenes (`build-images`)**, que es la tarea más pesada (Maven, .NET, Go, Node). Sin embargo, el escaneo de las imágenes construidas (`scan-images`) y cualquier despliegue quedan bloqueados hasta que **tanto el build como todos los controles estáticos** hayan finalizado en verde:

```mermaid
flowchart LR
    subgraph PARALLEL_START ["Ejecución Paralela Inicial (DAG: needs: [])"]
        direction TB
        subgraph STATIC_GATES ["Controles Estáticos y Calidad"]
            L_YAML["lint-yaml<br>(yamllint + compose policy)<br>🛑 Corta en error"]
            L_HADO["lint-dockerfiles<br>(Hadolint x7)<br>🛑 Corta en error/warning"]
            L_CODE["lint-code (x6)<br>(flake8, go vet, eslint,<br>mvn, dotnet format)<br>🛑 Corta en error"]
            S_LEAKS["secret-detection<br>(Gitleaks GIT_DEPTH=0)<br>🛑 Corta + Rotar"]
            S_SAST["sast-semgrep<br>(Semgrep ERROR)<br>🛑 Corta en ERROR<br>📄 Artifact JSON"]
            S_SCA["sca-dependencies<br>(trivy fs)<br>🛑 Corta CRIT/HIGH fixed<br>📄 Artifact JSON"]
            S_IAC["iac-misconfig<br>(trivy config Dockerfiles)<br>🛑 Corta CRIT/HIGH<br>📄 Artifact JSON"]
        end

        subgraph BUILD_STAGE ["Construcción de Candidatos"]
            BUILD["build-images (x7 matrix)<br>Contexto por servicio<br>Push a $CI_REGISTRY/<svc>-$ALUMNO:<sha>"]
        end
    end

    SCAN["scan-images (x7 matrix)<br>(Trivy Report + Gate unificados)<br>🛑 Corta CRIT/HIGH fixed<br>📄 Artifacts JSON/Table/SBOM"]

    STG_DEP["deploy-staging<br>(VM docker-alumnos01)<br>env: staging"]
    STG_VER["verify-staging<br>(curl HTTPS x6 endpoints)<br>🛑 Corta si != 200"]

    PROMOTE["promote-images (x7 matrix)<br>Copia $CI_REGISTRY/<svc>-$ALUMNO:<sha><br>a docker.io/fededlv/<svc>:<sha> (sin :latest)"]

    PROD_DEP["deploy-production<br>(AWS EC2 vía SSH)<br>env: production<br>🔘 Manual en main / Auto en tag v*"]
    PROD_VER["verify-production<br>(curl HTTPS :443 x6<br>+ fallo esperado en :80)"]

    STATIC_GATES --> SCAN
    BUILD --> SCAN
    SCAN -->|"needs: [todos los 7 scans]"| STG_DEP
    STG_DEP --> STG_VER
    STG_VER --> PROMOTE
    PROMOTE -->|"needs: [todas las 7 promociones]"| PROD_DEP
    PROD_DEP --> PROD_VER
```

---

## Parte IV: Especificación de Seguridad y Calidad en el Pipeline (`Sección 6.5`)

### 1. Matriz Completa de Políticas del Pipeline v2 (`C-08` a `C-15`, `C-33`)

Esta matriz utiliza las **escalas nativas reales** de cada herramienta sin contradicciones internas:

| Categoría | Herramienta y Versión `[VERIFICAR]` | Escala Nativa | Condición / Severidad | Acción del Pipeline | Justificación y Gobierno |
|---|---|---|---|---|---|
| **1. Detección de Secretos** | **Gitleaks**<br>(`zricethezav/gitleaks` con `GIT_DEPTH: 0`) | Binaria (Hallazgo de secreto) | Cualquier secreto detectado en el árbol actual o en el historial de commits | **BLOQUEA (`exit 1`) + Protocolo de Rotación** | Si una credencial entró a un commit, ya está en el historial de Git aunque se borre después: **se bloquea el pipeline y se revoca/rota inmediatamente la credencial**. Falsos positivos auditados se excluyen por fingerprint en `.gitleaksignore` con justificación en `SEGURIDAD.md` (`C-15`). |
| **2. Análisis Estático de Código (SAST)** | **Semgrep**<br>(`semgrep/semgrep` con `p/default`, `p/owasp-top-ten` y packs de lenguaje `[VERIFICAR]`) | `ERROR`<br>`WARNING`<br>`INFO` | **`ERROR`** | **BLOQUEA (`--severity ERROR --error`, `exit 1`)** | Vulnerabilidades de alta certeza en nuestro propio código fuente (SQLi, Command Injection, SSRF, Path Traversal). Impide avanzar al escaneo de imagen y deploy (`C-09`). |
| | | | **`WARNING` / `INFO`** | **INFORMA** (Artifact `reports/semgrep-sast.json`, `when: always`) | Se ejecuta un paso previo sin `--error` que exporta todos los hallazgos (`ERROR`, `WARNING`, `INFO`) para revisión del equipo sin frenar por advertencias heurísticas (`C-09`). |
| **3. Buenas Prácticas en Dockerfiles** | **Hadolint**<br>(`hadolint/hadolint`) | `error`<br>`warning`<br>`info`<br>`style` | **`error` y `warning`** (`--failure-threshold warning`) | **BLOQUEA (`exit 1`)** | Un Dockerfile mal escrito sintácticamente ya falla en `docker build`; Hadolint audita **malas prácticas de seguridad e ingeniería**. Reglas como `DL3002` (último `USER` es `root`) o `DL3006` (imagen sin tag) violan requisitos obligatorios del TP y cortan el pipeline. |
| | | | **`info` y `style`** (ej. `DL3008`, `DL3018`) | **INFORMA** | Configuradas en `.hadolint.yaml` bajo nivel informativo: exigir versiones exactas de cada sub-paquete `apk`/`apt` rompe la reproducibilidad cuando la distribución rota parches menores. |
| **4. Vulnerabilidades en Imágenes (Contenedores)** | **Trivy Image**<br>(`aquasec/trivy`) | `CRITICAL`<br>`HIGH`<br>`MEDIUM`<br>`LOW`<br>`UNKNOWN` | **`CRITICAL` y `HIGH` con parche (`fixed`)** no exceptuadas | **BLOQUEA (`--exit-code 1`)** | Si existe versión corregida upstream del paquete o librería, el pipeline falla y la imagen **no se despliega en Staging ni se promueve a Docker Hub**. |
| | | | **`CRITICAL` y `HIGH` con parche (`fixed`) exceptuadas en `.trivyignore.yaml`** | **ACEPTACIÓN TEMPORAL CON VENCIMIENTO (`expired_at`)** | Solo para CVEs con parche cuya aplicación requiera un cambio mayor incompatible o sea un falso positivo demostrado. Requiere `id`, `statement` y `expired_at`. **Al vencer la fecha, Trivy reactiva automáticamente el bloqueo (`C-10`)**. |
| | | | **`CRITICAL` y `HIGH` sin parche (`unfixed`)** | **NO BLOQUEA en el gate (`--ignore-unfixed`) + Auditoría en `trivy-report`** | En librerías base de espacio de usuario (`glibc`, `musl`, `openssl`, `libcrypto3`, `zlib`), Debian/Alpine pueden demorar el parche. No van en `.trivyignore.yaml` (porque `--ignore-unfixed` ya las filtra en el gate), sino que quedan en `reports/trivy-image-<svc>.json` (`when: always`), se auditan en cada sprint en `SEGURIDAD.md` bajo controles compensatorios verificables y se contrastan contra el catálogo **CISA KEV** (`C-10`). |
| | | | **`MEDIUM` y `LOW`** | **INFORMA** (Artifact JSON y tabla con `--exit-code 0`) | Quedan documentadas en los reportes descargables del pipeline para mejora continua. |
| **5. Análisis de Dependencias (SCA)** | **Trivy FS**<br>(`trivy fs`) | `CRITICAL`<br>`HIGH`<br>`MEDIUM`<br>`LOW` | **`CRITICAL` y `HIGH` con parche (`fixed`)** | **BLOQUEA (`--exit-code 1`)** | Audita `requirements.txt`, `package-lock.json`, `pom.xml`, `go.sum` y `ApiTarjetas.csproj` aplicando exactamente la misma política que `trivy image` (reporte completo + gate con `--ignore-unfixed` y `.trivyignore.yaml`). |
| **6. Infraestructura como Código (IaC)** | **Trivy Config** (Dockerfiles) + **Script de Política / KICS** (`docker-compose.yml`) (`C-08`, `C-23`, `C-24`, `C-33`) | `CRITICAL`<br>`HIGH`<br>`MEDIUM`<br>`LOW` | **`CRITICAL` y `HIGH`** / Violación de reglas del TP en Compose | **BLOQUEA (`exit 1`)** | `trivy config` audita los 7 `Dockerfile` contra políticas AVD/CIS. Para `docker-compose.yml` (que `trivy config` no soporta nativamente `[VERIFICAR]`), `scripts/validate-compose-policy.sh` (y opcionalmente KICS `[VERIFICAR]`) acepta el puerto parametrizado `"${WEB_HTTPS_PORT:-443}:443"` en `web`, exige el esquema de imagen `${REGISTRY_BASE:-docker.io/fededlv}/<servicio>${IMAGE_SUFFIX:-}:${IMAGE_TAG:?IMAGE_TAG no definido}` (`C-24`, `C-33`, sin default `:latest`), y bloquea si algún servicio aparte de `web` publica puertos, si aparece el puerto `80`, o si falta `restart: always`, `limits` o `healthcheck`. |
| **7. Linting de Lenguajes y YAML (`C-13`)** | Linters de los **6 stacks + `yamllint`** | Error / Advertencia | **Error de sintaxis, tipado, formato obligatorio o YAML inválido** | **BLOQUEA (`exit 1`)** | Garantiza calidad homogénea en Python (`flake8`), Node (`node --check`/ESLint), Vite (`npm run build`), Java (`mvn test-compile`), Go (`gofmt -l` + `go vet`), C# (`dotnet format --verify-no-changes` + `dotnet build -warnaserror`) y YAML (`yamllint`). |

### 2. Job Unificado de Escaneo de Imagen, Autenticación Trivy y Mitigación de `TOOMANYREQUESTS` (`C-11`, `C-26`, `C-27`, `C-32`, `C-34`)

Ejecutar 7 servicios × 2 jobs separados (`trivy-report` + `trivy-gate`) provocaría **14 descargas simultáneas de la base de datos de vulnerabilidades de Trivy** en cada corrida desde la misma IP pública de salida del laboratorio compartida con todos los demás grupos, causando fallos por límite de tasa (`TOOMANYREQUESTS`).

Para resolverlo sin perder la separación lógica entre reporte completo y gate estricto (y **sin usar jamás `allow_failure: true`**):

1. **Unificación en un único job `scan-images` por servicio (7 ejecuciones en vez de 14), validación fail-fast y autenticación/TLS contra `$CI_REGISTRY` (`C-11`, `C-27`, `C-32`, `C-34`):**
   - **Validación temprana fail-fast (`C-32`):** Al inicio del script, tanto `build-images` como `scan-images` y `promote-images` ejecutan `: "${CI_REGISTRY:?CI_REGISTRY no definido}"` y `: "${ALUMNO:?ALUMNO no definido}"` para que cualquier variable faltante corte el job inmediatamente con un mensaje claro en lugar de fallar con un error críptico de parsing de referencia Docker.
   - **Autenticación y TLS de Docker y Trivy contra `$CI_REGISTRY` (`C-27`, `C-34`):** Como `scan-images` descarga las imágenes candidatas `$CI_REGISTRY/${SERVICE}-${ALUMNO}:$CI_COMMIT_SHORT_SHA` desde el registry externo del laboratorio (`registry-alumnos.labsis.frc.utn.edu.ar:8443`), el job define `TRIVY_USERNAME: "$CI_REGISTRY_USER"` y `TRIVY_PASSWORD: "$CI_REGISTRY_PASSWORD"`. Además, a nivel grupo existe la variable `CA_CERTIFICATE` ("registry certificate") provista por la cátedra: en la **Fase 0** se verifica empíricamente **`[VERIFICAR en Fase 0]`** si es necesario montar o instalar `CA_CERTIFICATE` en los jobs de Docker (`build-images`, `promote-images`, `deploy-staging`) y en el contenedor de Trivy (`scan-images`, por ejemplo en `/etc/ssl/certs/ca-certificates.crt`) para confiar en el certificado TLS de `registry-alumnos.labsis.frc.utn.edu.ar:8443`, dejando documentado el resultado (`C-27`, `C-34`).
   - **Paso A (Reporte Completo):** Ejecuta Trivy sobre `$CI_REGISTRY/${SERVICE}-${ALUMNO}:$CI_COMMIT_SHORT_SHA` descargando la base desde el espejo oficial en AWS Public ECR (`--db-repository public.ecr.aws/aquasecurity/trivy-db` `[VERIFICAR]`) con `--exit-code 0`, generando `reports/trivy-${SERVICE}.json` y `reports/trivy-${SERVICE}.txt`.
   - **Paso B (Gate Estricto sin re-descargar la DB):** Ejecuta inmediatamente Trivy sobre `$CI_REGISTRY/${SERVICE}-${ALUMNO}:$CI_COMMIT_SHORT_SHA` con `--skip-db-update`, `--severity CRITICAL,HIGH`, `--ignore-unfixed`, `--ignorefile .trivyignore.yaml` y `--exit-code 1`.
   - **Paso C (Artifacts siempre disponibles):** El bloque `artifacts:` tiene `when: always`. Si el Paso B encuentra un CVE crítico con parche y corta el pipeline con `exit 1`, el reporte completo generado en el Paso A se sube igualmente a GitLab para que el equipo pueda descargarlo e inspeccionar el fallo.
2. **Autenticación previa condicional en Docker Hub antes del Build (`C-11`, `C-26`):**
   En `build-images`, el runner utiliza `DOCKERHUB_TOKEN_RO` antes de construir para que las descargas de imágenes base (`python`, `node`, `alpine`, etc.) usen el cupo autenticado `[VERIFICAR límites vigentes de Docker Hub]`. Como `DOCKERHUB_TOKEN_RO` está marcada como **`Protected`**, no llega a los pipelines de Merge Request desde ramas no protegidas (`C-26`); por lo tanto, el login a Docker Hub en `build-images` es **condicional**: solo se ejecuta si `[ -n "${DOCKERHUB_TOKEN_RO:-}" ]` y, en caso contrario, emite un mensaje informativo (`"INFO: Pipeline en rama no protegida; usando pull anónimo de imágenes base"`) y continúa sin fallar.

### 3. Escenario Operativo: "¿Qué pasa si el pipeline se pone en rojo sin cambios de código?" (`C-10`)

Es una situación real en equipos DevSecOps: un commit que ayer pasó en verde hoy falla en `scan-images` porque durante la noche se publicó un nuevo CVE `CRITICAL`/`HIGH` con parche en la base de Trivy para un paquete incluido en la imagen.
**Procedimiento de respuesta documentado en `SEGURIDAD.md`:**
1. Inspeccionar el artifact `reports/trivy-<servicio>.json` para identificar el paquete afectado y la versión que corrige el CVE (`FixedVersion`).
2. Re-ejecutar el build sin caché de la capa base (`docker build --pull`) o actualizar la versión de la dependencia/imagen base para incorporar el parche.
3. Solo si el parche publicado requiere una migración mayor incompatible en el corto plazo, registrar el CVE en `.trivyignore.yaml` con su justificación técnica (`statement`), controles compensatorios y una fecha de expiración (`expired_at`) cercana, dejando trazabilidad en el commit.

### 4. Controles Compensatorios Verificables en el Repositorio (`C-08`, Corrección 8)

Para las vulnerabilidades `unfixed` en librerías base de espacio de usuario (`glibc`, `musl`, `openssl`, `libcrypto3`, `zlib`), la reducción de explotabilidad descansa en **4 controles compensatorios verificables línea por línea en el repositorio** (excluyendo TLS de borde, ya que cifrar el canal HTTPS externo no impide que una petición HTTP legítima alcance una librería interna):

1. **Aislamiento de Red Interna (`docker-compose.yml` y `web/nginx/nginx.conf`):**
   - Solo `web` declara `ports:`. Las 5 APIs y `db` no exponen ningún puerto en la interfaz de red del host EC2 ni de `docker-alumnos01`; solo reciben tráfico HTTP reescrito por NGINX dentro de la red bridge interna.
2. **Ejecución sin Privilegios (`no-root`) en los 7 Contenedores:**
   - `api-clientes` (`USER appuser`), `api-pagos` (`USER node`), `api-facturas` (`USER appuser`), `api-transacciones` (`USER appuser`), `api-tarjetas` (`USER $APP_UID`), `db` (`USER mysql`) y workers de `web` (`nginx`).
3. **Límites Estrictos de CPU y Memoria (`deploy.resources.limits`):**
   - Definidos en [`docker-compose.yml`](docker-compose.yml) para los 7 contenedores (`cpus: 0.25–0.5`, `memory: 128m–512m`) más `-Xmx256m` en la JVM de `api-facturas`, conteniendo cualquier intento de agotamiento de recursos (DoS) dentro del cgroup del contenedor.
4. **Imágenes Runtime Mínimas sin Compiladores (Multistage):**
   - Ausencia de compiladores (`gcc`, `javac`, `go`, `dotnet sdk`), cabeceras de desarrollo y código fuente en las imágenes finales.

---

## Parte V: Configuración Paso a Paso de Cada Entorno y Gestión de Variables (`Sección 6`)

### 1. Entorno Staging — VM del Laboratorio `docker-alumnos01` (`Sección 6.1`)

#### A. Relevamiento Previo en la Fase 0 (Validaciones en el Laboratorio, `C-23`, `C-27`, `C-34`, `C-35`, `C-37`)
Antes de activar el despliegue automático en la VM compartida `docker-alumnos01` o escribir versiones cerradas en los `Dockerfile`, la **Fase 0** verificará empíricamente y registrará:
1. **Tabla de Relevamiento de Versiones de Runtime con Soporte Vigente (`C-07`, `C-35`):**
   - **Criterio obligatorio (`C-35`):** Ningún `Dockerfile` de la Fase 1 fijará números de versión cerrados de antemano. En la Fase 0 se consultan los calendarios oficiales de soporte y se completa la siguiente tabla eligiendo para cada runtime una **"versión vigente con soporte, verificada en Fase 0"** `[VERIFICAR]` cuya fecha de fin de soporte (*End of Life* / *End of Support*) sea **posterior a la fecha prevista de defensa del TP** (no se elige ninguna versión cuyo fin de soporte sea anterior a la defensa). La **Fase 1** utilizará **únicamente** los valores registrados en esta tabla:

   | Runtime / Imagen Base | Servicio(s) Impactados | Fuente Oficial a Consultar en Fase 0 | Versión Elegida (`[VERIFICAR en Fase 0]`) | Fecha de Fin de Soporte (`[VERIFICAR >= fecha defensa TP]`) | URL Oficial Consultada |
   |---|---|---|---|---|---|
   | **Node.js** | `web` (builder), `api-pagos` | Calendario oficial de releases de Node.js | `24.22.2 LTS “Krypton” → node:24-alpine` | `2028-04-30` | `https://nodejs.org/en/about/previous-releases` |
   | **NGINX** | `web` (runtime) | Rama `stable` oficial de NGINX | `1.30.6 (stable) → nginx:1.30-alpine` | `No publicada. La rama stable se reemplaza aprox. una vez por año (estimado ~abril 2027)` | `https://nginx.org/en/download.html` |
   | **Go (`golang`)** | `api-transacciones` (builder — objetivo `C-07`: eliminar CVEs de la `stdlib` embebidos en el binario compilado) | Política oficial de releases de Go | `1.27.3 → golang:1.27-alpine; go 1.27 en go.mod` | `Hasta que salga Go 1.29 (estimado ~agosto 2027)` | `https://go.dev/doc/devel/release` |
   | **Alpine Linux** | `api-transacciones` (runtime) e imágenes `-alpine` (`web`, `api-pagos`, `api-facturas`) | Calendario oficial de releases de Alpine Linux | `3.24.4 → alpine:3.24` | `2028-06-01` | `https://alpinelinux.org/releases/` |
   | **.NET** | `api-tarjetas` (builder SDK y runtime ASP.NET) | Ciclo de vida oficial de Microsoft para `.NET` | `10.0.14 LTS → mcr.microsoft.com/dotnet/sdk:10.0 / aspnet:10.0; <TargetFramework>net10.0</TargetFramework>` | `2028-11-14` | `https://dotnet.microsoft.com/en-us/platform/support/policy/dotnet-core` |

2. **Matriz Completa de Conectividad Saliente desde `runner-without-dind` `[VERIFICAR]` (`C-05`, `C-37`):**
   - El job de diagnóstico de la Fase 0 ejecutará pruebas de alcance hacia **todos** los destinos que el pipeline documentado necesita y completará la siguiente matriz con el resultado empírico (`OK` o `FALLO`). **Criterio de cierre obligatorio (`C-37`):** para cada destino que falle en la matriz, el criterio de cierre de la Fase 0 exige registrar una nota con su **impacto** y la **acción a tomar** (alternativa técnica verificable o consulta a la cátedra), sin inventar soluciones:

   | Destino / Endpoint | Protocolo / Puerto | Etapa / Job del Pipeline que lo Necesita | Propósito en el Pipeline | Resultado en Fase 0 (`[VERIFICAR: OK / FALLO]`) | Nota de Impacto y Acción si Falla (`C-37`) |
   |---|---|---|---|---|---|
   | **Docker Hub** (`registry-1.docker.io`, `auth.docker.io`) | HTTPS (`443`) | `build-images`, `promote-images`, `lint-code`, `secret-detection`, `sast-semgrep` | Descarga de imágenes base/herramientas y push de imágenes promovidas a `docker.io/fededlv/<servicio>` | `[VERIFICAR]` | Si falla: bloquea descarga de imágenes base y promoción a Docker Hub; registrar impacto y consultar a la cátedra. |
   | **GitHub Container Registry** (`ghcr.io`) | HTTPS (`443`) | `lint-dockerfiles`, `sca-dependencies`, `iac-misconfig`, `scan-images` | Descarga de imágenes de herramientas (`hadolint`, `aquasec/trivy`) o fallback de DB | `[VERIFICAR]` | Si falla: evaluar imagen espejo en Docker Hub o consultar a la cátedra; documentar impacto. |
   | **AWS Public ECR** (`public.ecr.aws`) | HTTPS (`443`) | `sca-dependencies`, `scan-images` | Descarga de la base de vulnerabilidades de Trivy (`public.ecr.aws/aquasecurity/trivy-db`, `C-11`) | `[VERIFICAR]` | Si falla: evaluar repositorio alternativo de Trivy DB (`ghcr.io`) o consulta a la cátedra; documentar impacto. |
   | **Reglas de Semgrep** (`semgrep.dev`) | HTTPS (`443`) | `sast-semgrep` | Descarga de rulesets oficiales (`p/default`, `p/owasp-top-ten`, etc.) | `[VERIFICAR]` | Si falla: evaluar reglas embebidas en la imagen o en el repositorio y consultar a la cátedra; documentar impacto. |
   | **Maven Central** (`repo.maven.apache.org`) | HTTPS (`443`) | `lint-code`, `build-images` (`api-facturas`) | Descarga de dependencias Maven de Java / Spring Boot | `[VERIFICAR]` | Si falla: bloquea compilación de `api-facturas`; registrar impacto y consultar a la cátedra. |
   | **NuGet** (`api.nuget.org`) | HTTPS (`443`) | `lint-code`, `build-images` (`api-tarjetas`) | Restauración de paquetes NuGet de .NET | `[VERIFICAR]` | Si falla: bloquea compilación de `api-tarjetas`; registrar impacto y consultar a la cátedra. |
   | **npm Registry** (`registry.npmjs.org`) | HTTPS (`443`) | `lint-code`, `build-images` (`web`, `api-pagos`) | Descarga de paquetes npm de Node.js y React/Vite | `[VERIFICAR]` | Si falla: bloquea build de `web` y `api-pagos`; registrar impacto y consultar a la cátedra. |
   | **PyPI** (`pypi.org`, `files.pythonhosted.org`) | HTTPS (`443`) | `lint-code`, `build-images` (`api-clientes`) | Instalación de paquetes Python (`pip install` / `flake8`) | `[VERIFICAR]` | Si falla: bloquea `api-clientes` y `flake8`; registrar impacto y consultar a la cátedra. |
   | **Go Module Proxy** (`proxy.golang.org`, `sum.golang.org`) | HTTPS (`443`) | `lint-code`, `build-images` (`api-transacciones`) | Descarga y verificación de módulos Go (`go mod download`) | `[VERIFICAR]` | Si falla: bloquea compilación de `api-transacciones`; registrar impacto y consultar a la cátedra. |
   | **Repositorios OS Alpine / Debian** (`dl-cdn.alpinelinux.org`, `deb.debian.org`) | HTTPS/HTTP (`443`/`80`) | `build-images` (`api-transacciones`, `api-clientes`) | Instalación de `ca-certificates` (`apk add`) y parches de seguridad en imágenes | `[VERIFICAR]` | Si falla: bloquea instalación de paquetes OS en `build-images`; registrar impacto y consultar a la cátedra. |
   | **Registry del Laboratorio** (`$CI_REGISTRY`: `registry-alumnos.labsis.frc.utn.edu.ar:8443`) | HTTPS (`8443`) | `build-images`, `scan-images`, `deploy-staging`, `promote-images` | Push/pull de imágenes candidatas `$CI_REGISTRY/<servicio>-$ALUMNO:<tag>` | `[VERIFICAR]` | Si falla (o da error TLS / `denied`): verificar `CA_CERTIFICATE` y consultar a los docentes (`C-34`). |
   | **VM de Staging** (`docker-alumnos01`) | HTTPS (`$WEB_HTTPS_PORT`) / SSH | `deploy-staging`, `verify-staging` | Despliegue en la VM compartida y live check de los 6 endpoints en Staging | `[VERIFICAR]` | Si falla desde `runner-without-dind`: ejecutar `verify-staging` en `ssh-docker-alumnos01` contra `localhost:$WEB_HTTPS_PORT`. |
   | **Instancia EC2 de Prueba en AWS (HTTPS)** | TCP `443` | `verify-production` | Verificación en vivo (`curl -k`) de los 6 endpoints publicados en producción | `[VERIFICAR]` | Si falla: registrar impacto sobre `verify-production` y consultar a la cátedra. |
   | **Instancia EC2 de Prueba en AWS (SSH)** | TCP `22` | `deploy-production` | Despliegue por SSH/SCP hacia la instancia EC2 del Sandbox de AWS Academy | `[VERIFICAR]` | **Puerta de decisión obligatoria (`C-37`):** ver punto 3 abajo. |

3. **Puerta de Decisión Explícita para SSH Saliente (Puerto 22) hacia AWS (`C-05`, `C-37`):**
   - La prueba de conectividad al puerto `22` saliente desde `runner-without-dind` hacia la EC2 de prueba en AWS opera como una **puerta de decisión formal**:
     - **Si el puerto 22 saliente funciona (`OK`):** se continúa con el diseño actual de `deploy-production` vía SSH directo desde el runner del laboratorio.
     - **Si el puerto 22 saliente falla (bloqueado por firewall universitario):** **NO se avanza a la Fase 4**. Se detiene esa vía, se consulta a la cátedra y se documentan como **alternativas a evaluar** (todas marcadas **`[VERIFICAR]`**, sin elegir ninguna de antemano):
       - **(a) AWS Systems Manager (SSM Session Manager / Run Command) por HTTPS (`443`):** `[VERIFICAR]` sujeto a que los permisos IAM del rol `LabRole` del Sandbox de AWS Academy permitan invocar SSM y a cómo pasar las credenciales temporales de sesión.
       - **(b) Runner propio registrado dentro de la instancia EC2:** `[VERIFICAR]` sujeto a que la instancia EC2 en AWS pueda alcanzar por red al servidor GitLab del LabSys (`gitlab.labsis.frc.utn.edu.ar` o URL equivalente de la cátedra) y al procedimiento de registro en cada sesión de 2 horas.
       - **(c) La vía que indique expresamente la cátedra.**
     - En caso de activarse esta puerta por bloqueo del puerto 22, la decisión final acordada con la cátedra se registrará en un nuevo ADR (**`ADR-007`**).
4. **Puerto disponible para el Grupo 16 en `docker-alumnos01` `[VERIFICAR]`:** Al ser una única VM compartida por todos los grupos de la materia, el puerto `443` del host puede estar ocupado. Se verificará con `ss -tulpn` (o consulta a la cátedra) y se asignará un puerto exclusivo para el Grupo 16 en la variable con alcance `staging` **`WEB_HTTPS_PORT`** (por ejemplo `WEB_HTTPS_PORT=8416`, por Grupo 16) `[VERIFICAR]` (`C-23`).
5. **Contexto de ejecución del runner:** Confirmar con `whoami`, `hostname`, `pwd` y `docker compose version` que el runner `ssh-docker-alumnos01` ejecuta comandos directamente dentro de `docker-alumnos01` y tiene permisos sobre `/home/<usuario>/devops/$CI_PROJECT_NAME` `[VERIFICAR ruta exacta habilitada]`.
6. **Recursos disponibles en la VM:** Ejecutar `free -m` y `df -h` para verificar memoria y espacio en disco en la VM compartida.
7. **Prueba empírica de `docker push` con nombre plano y sufijo por grupo `[VERIFICAR]` (`C-34`):** Validar `: "${CI_REGISTRY:?CI_REGISTRY no definido}"` y `: "${ALUMNO:?ALUMNO no definido}"`, autenticar en `$CI_REGISTRY` y ejecutar `docker push` de una imagen mínima (por ejemplo `alpine` retagueada como `$CI_REGISTRY/fase0-diag-grupo16:<tag>`) para confirmar empíricamente que el registry externo acepta nombres planos y que el sufijo `-grupo16` no colisiona. **Si falla con `denied` o `unauthorized`, el criterio de cierre exige detenerse y consultar a los docentes antes de seguir.**
8. **Confirmación de `CA_CERTIFICATE` para TLS en Docker y Trivy `[VERIFICAR]` (`C-27`, `C-34`):** Confirmar si hay que montar o instalar la variable de grupo `CA_CERTIFICATE` ("registry certificate") en los jobs de Docker y de Trivy para confiar en el TLS de `registry-alumnos.labsis.frc.utn.edu.ar:8443`, e incluir en el **criterio de cierre de la Fase 0** el registro del esquema de nombres confirmado, la tabla de runtimes (`C-35`) y la matriz de conectividad (`C-37`).

#### B. Aislamiento Estricto en la VM Compartida (`C-23`, `C-24`, `C-28`, `C-33`)
Para convivir en `docker-alumnos01` sin colisionar jamás con contenedores, redes, volúmenes ni puertos de otros grupos:
1. **Proyecto de Compose con namespace propio:** Todos los comandos se ejecutan con `COMPOSE_PROJECT_NAME=grupo16-staging`.
2. **Prohibición de `container_name` fijos:** En [`docker-compose.yml`](docker-compose.yml) no se define `container_name:` en ningún servicio, permitiendo que Docker Compose prefije automáticamente cada contenedor como `grupo16-staging-<servicio>-1`.
3. **Red y Volumen con nombre parametrizado:** En [`docker-compose.yml`](docker-compose.yml), la red `tp-network` y el volumen `db-data` utilizan `name: ${DOCKER_NETWORK:-grupo16-tp-network}` y `name: ${DB_VOLUME:-grupo16-db-data}`. En staging se conserva el volumen entre deploys para validar persistencia (con opción de recrearlo si se modifican los `init-scripts`).
4. **Puerto de `web`, `REGISTRY_BASE`, `IMAGE_SUFFIX` e `IMAGE_TAG` parametrizados directamente en `docker-compose.yml` (sin archivo override, `C-23`, `C-24`, `C-33`):**
   En Docker Compose, la lista `ports:` de un archivo override **se concatena** con la del archivo base en lugar de reemplazarla (si el base tuviera `443:443` y un override tuviera `8416:443`, staging publicaría ambos puertos y chocaría con el `443` de otros grupos en `docker-alumnos01`). Por ello **se elimina `docker-compose.staging.yml`** y se parametriza directamente el [`docker-compose.yml`](docker-compose.yml) único:
   - Puerto de `web`: `"${WEB_HTTPS_PORT:-443}:443"` (en producción toma `443` por defecto; en staging el `.env` generado define `WEB_HTTPS_PORT` con el puerto asignado en la Fase 0).
   - Referencia de imagen parametrizada para soportar ambos esquemas de nombres y sin default `:latest` (`C-24`, `C-33`):
     ```yaml
     ${REGISTRY_BASE:-docker.io/fededlv}/<servicio>${IMAGE_SUFFIX:-}:${IMAGE_TAG:?IMAGE_TAG no definido}
     ```
     En **Staging** (`REGISTRY_BASE=$CI_REGISTRY`, `IMAGE_SUFFIX=-grupo16`), resuelve al nombre plano con sufijo de grupo en el registry externo del laboratorio (`$CI_REGISTRY/<servicio>-grupo16:<tag>`). En **Producción** (`REGISTRY_BASE=docker.io/fededlv`, `IMAGE_SUFFIX=` vacío), resuelve al nombre sin sufijo en Docker Hub (`docker.io/fededlv/<servicio>:<tag>`). Se mantiene `${IMAGE_TAG:?IMAGE_TAG no definido}` (`C-24`) para que Compose falle explícitamente si falta la variable en vez de desplegar `:latest` en silencio.
5. **Labels en las Imágenes (`LABEL com.fintechnova.grupo=grupo16`) y Script de Limpieza (`scripts/cleanup-old-images.sh`, `C-28`):**
   Los labels declarados en `docker-compose.yml` se aplican únicamente a **contenedores**, no a **imágenes**, y `docker image prune` sin `-a` solo borra imágenes *dangling* sin poder conservar las últimas `N` versiones. Por lo tanto:
   - Se declara `LABEL com.fintechnova.grupo=grupo16` directamente en los **7 `Dockerfile`** (y/o mediante `docker build --label` en `build-images`, junto con los labels OCI de `C-21`).
   - La limpieza post-deploy ejecuta `scripts/cleanup-old-images.sh`, que lista exclusivamente las imágenes del grupo filtrando por `--filter "label=com.fintechnova.grupo=grupo16"`, las ordena por fecha de creación por servicio y elimina todas excepto las últimas `N` versiones (configurable, por defecto `N=3`), sin tocar jamás imágenes de otros equipos.

#### C. Job `deploy-staging` y `verify-staging` (`C-23`, `C-25`, `C-28`, `C-31`, `C-32`, `C-33`, `C-34`)
- **`deploy-staging`:**
  - **Dónde corre:** Runner `ssh-docker-alumnos01`.
  - **Configuración GitLab:** `environment: { name: staging, url: https://docker-alumnos01:$WEB_HTTPS_PORT }`, `resource_group: staging`.
  - **Reglas de disparo:** Automático en commits a `main` y en tags `v*`; nunca en Merge Requests.
  - **Pasos de ejecución:**
    1. Ejecutar validación temprana fail-fast (`: "${CI_REGISTRY:?CI_REGISTRY no definido}"`, `: "${ALUMNO:?ALUMNO no definido}"`, `: "${CI_COMMIT_SHORT_SHA:?CI_COMMIT_SHORT_SHA no definido}"`, `C-32`), crear el directorio de trabajo `/home/<user>/devops/tp2026-grupo16` y copiar `docker-compose.yml` y `scripts/cleanup-old-images.sh`.
    2. Generar `.env` (`REGISTRY_BASE=$CI_REGISTRY`, `IMAGE_SUFFIX=-$ALUMNO` —que resuelve a `-grupo16`—, `IMAGE_TAG=$CI_COMMIT_SHORT_SHA`, `WEB_HTTPS_PORT=$WEB_HTTPS_PORT`, `COMPOSE_PROJECT_NAME=grupo16-staging`, `DOCKER_NETWORK=grupo16-tp-network`, `DB_VOLUME=grupo16-db-data`, `C-32`, `C-33`) y `envs/*.env` usando las variables de alcance `staging`, aplicando `chmod 600`.
    3. Configurar `CA_CERTIFICATE` si se determinó necesario en la Fase 0 (`C-34`) y autenticar contra el registry externo del laboratorio: `echo "$CI_REGISTRY_PASSWORD" | docker login "$CI_REGISTRY" -u "$CI_REGISTRY_USER" --password-stdin`.
    4. Ejecutar `docker compose pull` y `docker compose up -d --remove-orphans`.
    5. Ejecutar `docker logout "$CI_REGISTRY"` inmediatamente (`C-12`).
    6. Ejecutar `./scripts/cleanup-old-images.sh 3` para conservar las últimas 3 versiones de cada imagen del grupo filtrando por `label=com.fintechnova.grupo=grupo16` (`C-28`).
    7. En `after_script`: borrar archivos temporales del workspace del runner.
- **`verify-staging`:**
  - **Quién lo ejecuta y alcance de entorno (`C-25`):** Job dependiente (`needs: [deploy-staging]`). Como `WEB_HTTPS_PORT` tiene alcance `staging`, solo llega a jobs que declaran ese entorno: se configura con `environment: { name: staging, action: verify }` **`[VERIFICAR soporte de action: verify en la versión de GitLab del LabSys en Fase 0]`** (o, como alternativa si la versión de GitLab no soporta `action: verify`, `deploy-staging` exporta `WEB_HTTPS_PORT` en un artifact `dotenv` consumido por `verify-staging`).
  - **Qué verifica (`C-20`, `C-31`):** Ejecuta `curl -k --fail --silent --show-error --retry 10 --retry-delay 6 --retry-all-errors` contra `/` y contra los 5 endpoints que consultan MariaDB (`/api/clientes`, `/api/pagos`, `/api/facturas`, `/api/transacciones`, `/api/tarjetas` **`[VERIFICAR contra los location de web/nginx/nginx.conf en Fase 1]`**).
  - **Efecto de bloqueo:** Si cualquiera de los 6 endpoints no devuelve HTTP `200`, `verify-staging` falla y **bloquea la ejecución de `promote-images`** (la imagen defectuosa nunca llega a Docker Hub ni a AWS).

#### D. Troubleshooting Específico de Staging (`C-32`, `C-33`)
| Síntoma en `deploy-staging` / `verify-staging` / `build-images` | Causa Probable | Acción de Resolución |
|---|---|---|
| `error parsing reference: "/..." is not a valid repository/tag` | Una variable que integra el nombre de la imagen (`CI_REGISTRY`, `REGISTRY_BASE` o `ALUMNO`) llegó vacía al armar la referencia (por ejemplo, al intentar usar una variable predefinida de registry integrado inexistente). | Asegurar que `ALUMNO: grupo16` esté definida en `variables:` global de `.gitlab-ci.yml`, verificar que `CI_REGISTRY` llegue desde el grupo de GitLab, configurar `REGISTRY_BASE=$CI_REGISTRY` e `IMAGE_SUFFIX=-$ALUMNO` en el `.env` de staging e incluir las validaciones fail-fast `: "${CI_REGISTRY:?CI_REGISTRY no definido}"` y `: "${ALUMNO:?ALUMNO no definido}"` al inicio del job (`C-32`, `C-33`). |
| `Bind for 0.0.0.0:8416 failed: port is already allocated` | Otro grupo o proceso ocupó ese puerto en `docker-alumnos01`. | Actualizar la variable `WEB_HTTPS_PORT` (alcance `staging`) en GitLab UI a un puerto libre verificado con `ss -tulpn` y re-ejecutar el job. |
| `manifest unknown` al hacer `docker compose pull` | Falló el push previo en `build-images` o hay discrepancia en el nombre armado con `REGISTRY_BASE`, el `<servicio>`, `IMAGE_SUFFIX` e `IMAGE_TAG`. | Verificar que `REGISTRY_BASE` (`$CI_REGISTRY`), `IMAGE_SUFFIX` (`-grupo16`) e `IMAGE_TAG` (`$CI_COMMIT_SHORT_SHA`) en el `.env` de staging coincidan exactamente con `$CI_REGISTRY/<servicio>-$ALUMNO:$CI_COMMIT_SHORT_SHA` publicado por `build-images` en el mismo commit (`C-32`, `C-33`). |
| `no space left on device` en `docker-alumnos01` | Disco lleno en la VM compartida por acumulación de capas de todos los grupos. | Ejecutar limpieza filtrada de contenedores/imágenes detenidos o dar aviso a la cátedra para mantenimiento de la VM. |
| `Access denied for user` en las APIs al consultar MariaDB | El volumen `grupo16-db-data` ya existía con una contraseña anterior distinta a la variable actual. | Si se rotó `DB_PASSWORD` en staging, ejecutar por única vez `docker compose down -v` para re-ejecutar `init-scripts/` con la nueva credencial. |

---

### 2. Entorno Production — AWS EC2 en el Sandbox de AWS Academy (`Sección 6.2`)

#### A. Preparación Única y Preservación de la Línea Base "Antes" (Se realiza en Fase 0 y Fase 4, `C-01`, `C-30`, `C-31`, `C-36`)
1. **Cuenta y Repositorios en Docker Hub (`C-01`, `C-31`):**
   - Utilizar la cuenta **`fededlV`** (namespace de imágenes: `docker.io/fededlv`), que corresponde a la **cuenta personal de un integrante del equipo** utilizada para alojar las imágenes de release del grupo en este contexto académico. Se registra explícitamente en `ADR-002` y `SEGURIDAD.md` que los tokens del pipeline (`DOCKERHUB_TOKEN_RW` y `DOCKERHUB_TOKEN_RO`) dependen de esa cuenta personal como decisión consciente para el trabajo práctico (`C-31`).
   - El plan gratuito de Docker Hub permite **1 solo repositorio privado** `[VERIFICAR límites vigentes del plan Personal de Docker Hub]`. Dado que desplegamos **7 imágenes** (`fededlv/web`, `fededlv/db`, `fededlv/api-clientes`, `fededlv/api-pagos`, `fededlv/api-facturas`, `fededlv/api-transacciones`, `fededlv/api-tarjetas`), los repositorios serán **públicos**.
   - **Registro como Riesgo Aceptado en `SEGURIDAD.md`:** Al ser repositorios públicos en Docker Hub, cualquier tercero puede descargar las imágenes y ver los binarios compilados o los scripts SQL de estructura inicial. Esto es seguro y aceptable porque: (a) no existen secretos, `.env` ni claves privadas dentro de ninguna capa de las imágenes (validado con Gitleaks e inspección de `docker history`), (b) el certificado TLS se genera en memoria en runtime al iniciar `web`, y (c) para subir imágenes se requiere `DOCKERHUB_TOKEN_RW`.
2. **Preservación de las Imágenes de la Parte 1 en Docker Hub y Política de Tags en `promote-images` (`C-30`, `C-36`):**
   - **Tarea obligatoria de la Fase 0 antes de la primera ejecución de `promote-images` (con responsable asignado a un integrante del equipo):**
     1. **Relevar qué tags existen hoy** en los 7 repositorios de `docker.io/fededlv/<servicio>` (`[VERIFICAR]` en Docker Hub; no asumir cuáles son).
     2. **Registrar el digest inmutable (`sha256:...`)** de cada una de las 7 imágenes de la Parte 1 en un archivo versionado del repositorio: **`docs/evidencia/parte1-digests.md`**.
     3. **Re-etiquetar y publicar esas 7 imágenes con el tag inmutable `parte1`** (`docker.io/fededlv/<servicio>:parte1`), de modo que la medición oficial de la **Fase 5** escanee `fededlv/<servicio>:parte1` (o los digests registrados en `docs/evidencia/parte1-digests.md`) contra las imágenes de la Parte 2 el mismo día y con la misma base de vulnerabilidades de Trivy.
   - **Eliminación de `:latest` en `promote-images` (`C-36`):** El job `promote-images` **no publica el tag `:latest`**. Publica únicamente `docker.io/fededlv/<servicio>:$CI_COMMIT_SHORT_SHA` y, cuando el pipeline corre por un tag protegido `v*`, también `docker.io/fededlv/<servicio>:$CI_COMMIT_TAG`. **Justificación:** [`docker-compose.yml`](docker-compose.yml) exige un tag explícito (`${IMAGE_TAG:?IMAGE_TAG no definido}`, `C-24`), por lo que `:latest` no aporta ningún valor operativo, es un tag mutable y su publicación en `main` sobrescribiría la imagen previa en Docker Hub.
3. **Creación de Personal Access Tokens (PAT) en Docker Hub (`fededlV`):**
   - En Docker Hub → **Account Settings → Personal access tokens → Generate new token** (con fecha de expiración posterior al cierre de la materia, ej. `2026-12-31`):
     - **`DOCKERHUB_TOKEN_RW`:** Permisos **Read & Write** (usado exclusivamente por el job `promote-images` en GitLab para publicar releases aprobados).
     - **`DOCKERHUB_TOKEN_RO`:** Permisos **Read-only** (usado en `build-images` para evitar rate-limits y en la instancia EC2 durante `deploy-production` para hacer `docker compose pull` con mínimo privilegio).
4. **Protección de Ramas y Tags en GitLab LabSys (`C-12`):**
   - En **Settings → Repository → Protected branches**: confirmar que `main` está protegida.
   - En **Settings → Repository → Protected tags**: agregar el comodín `v*` como protegido (solo Maintainers pueden crear tags de release).
5. **Creación del Project Access Token para el Script de Sesión (`C-02`):**
   - En **Settings → Access tokens → Add new token**: crear `aws-session-updater` con rol `Maintainer` y scope `api` `[VERIFICAR si el GitLab del LabSys habilita Project Access Tokens para alumnos; si está deshabilitado a nivel proyecto, generar un Personal Access Token en el perfil del integrante con scope api]`. Guardar el token localmente en una variable de entorno fuera del repositorio.

#### B. Runbook Operativo de Sesión en AWS Academy Sandbox (`C-02` — Duración objetivo: < 8 minutos)
Dado que el Sandbox de AWS Academy **destruye la instancia y rota todas las credenciales en cada sesión de 2 horas**, cada vez que el equipo inicia una sesión para desplegar en producción o realizar la Sprint Demo ejecuta este runbook exacto:

| Paso | Qué se hace | Dónde / Quién lo ejecuta | Cómo se verifica |
|---|---|---|---|
| **1. Iniciar Sandbox y descargar llave** | Iniciar el laboratorio en AWS Academy, esperar el indicador en verde, anotar la hora de expiración (2h) y descargar la nueva llave privada `vockey.pem` (`labsuser.pem`). | Consola de AWS Academy (Integrante) | El archivo `.pem` se descargó localmente. |
| **2. Crear el Security Group `tp-devops-https`** | Crear el SG en la VPC por defecto con 2 reglas de entrada:<br>• **TCP 443 (HTTPS):** Origen `0.0.0.0/0`.<br>• **TCP 22 (SSH):** Origen `<IP_SALIDA_LAB>/32` obtenida en Fase 0 (o `0.0.0.0/0` documentado como riesgo aceptado si el lab rota su IP de salida, `C-05`).<br>• **Puerto 80:** **Sin regla (CERRADO).** | Consola AWS EC2 → Security Groups o AWS CLI (Integrante) | En la pestaña *Inbound rules* solo figuran los puertos `443` y `22`. |
| **3. Lanzar la instancia EC2** | Lanzar instancia `tp-devops-2026-ec2`:<br>• **AMI:** Amazon Linux 2023 (o Ubuntu 24.04 LTS según definición en `C-16`).<br>• **Tipo:** `t3.medium` (2 vCPU, 4 GB RAM) `[VERIFICAR tipos habilitados en el sandbox]`.<br>• **Key pair:** `vockey`.<br>• **Security Group:** `tp-devops-https`. | Consola AWS EC2 → Launch instance (Integrante) | Estado de la instancia `Running` y `2/2 checks passed`; copiar la nueva **Public IPv4 address**. |
| **4. Actualizar variables de sesión en GitLab (`C-25`)** | Ejecutar desde la terminal local el script versionado:<br>`./scripts/actualizar-variables-sesion.sh <NUEVA_EC2_IP> <RUTA_VOCKEY_PEM>`<br>que invoca la API REST de GitLab sobre `/api/v4/projects/:id/variables/:key`: incluye `filter[environment_scope]=production` en cada `PUT`, si la variable aún no existe (`HTTP 404`) la crea automáticamente con `POST`, y envía `SSH_PRIVATE_KEY` con `variable_type=file`. | Terminal local del integrante (`scripts/actualizar-variables-sesion.sh`) | El script imprime `HTTP 200 OK` (o `201 Created`) para ambas variables con alcance `production` y verifica que `EC2_IP` coincida con la IP pasada. |
| **5. Disparar el despliegue a Producción** | En el último pipeline de `main` (que estará en estado esperado `blocked` tras completar `promote-images`, `C-31`), hacer clic en el botón **Play (▶)** del job manual `deploy-production` (o pushear un tag `git tag v1.0.0 && git push origin v1.0.0` para disparo automático). | GitLab UI → Build → Pipelines (Integrante) | `deploy-production` y `verify-production` finalizan en verde. |
| **6. Capturar evidencia y actualizar `AWS_EC2.md`** | Tomar en esa misma sesión las capturas del pipeline en verde, de la consola EC2 y del navegador accediendo a `https://<EC2_IP>`, y actualizar los metadatos de sesión en [`AWS_EC2.md`](AWS_EC2.md). | Navegador + Repositorio (Integrante) | Todas las capturas muestran la misma IP pública y fecha de sesión. |

> [!NOTE]
> **Automatización Avanzada Opcional (`provision-ec2`, `C-02`):**
> Como mejora adicional (si los permisos IAM del rol `LabRole` en el Sandbox de AWS Academy permiten `ec2:RunInstances`, `ec2:CreateSecurityGroup` y `ec2:ImportKeyPair` `[VERIFICAR en Fase 0]`), se puede incluir un job manual previo `provision-ec2` que reciba las credenciales temporales del sandbox (`AWS_ACCESS_KEY_ID`, `AWS_SECRET_ACCESS_KEY`, `AWS_SESSION_TOKEN`), cree el SG y la instancia desde el propio pipeline con AWS CLI y exporte `EC2_IP` mediante un artifact `dotenv`. Si el sandbox restringe esas llamadas por políticas IAM o de sesión, quedará documentado como mejora evaluada con la evidencia del bloqueo IAM.

#### C. Detalle Técnico del Job `deploy-production` y `verify-production` (`C-12`, `C-16`, `C-19`, `C-20`, `C-25`, `C-31`, `C-33`, `C-37`)
*(Suponiendo que la puerta de decisión de conectividad SSH al puerto 22 en la Fase 0 resulte `OK`; si fallara, no se avanza a la Fase 4 sin antes resolver la vía con la cátedra y documentarla en `ADR-007`, `C-37`).*
- **`deploy-production`:**
  - **Configuración GitLab:** Extiende `.deploy-template`; `environment: { name: production, url: https://$EC2_IP }`; `resource_group: production`.
  - **Reglas de disparo y estado `blocked` esperado (`C-31`):** `when: manual` en `main` con `allow_failure: false`; automático en tags protegidos `v*`; requiere `needs: [promote-images]`. Dado que un job manual con `allow_failure: false` detiene el avance de los jobs aguas abajo (`verify-production`), **los pipelines de la rama `main` quedan en estado `blocked` (bloqueado / esperando acción manual) una vez superada la promoción desde Staging hasta que alguien ejecute el deploy a producción; ese estado es el comportamiento esperado y correcto, no un error**.
  - **Secuencia paso a paso:**
    1. **Fail-Fast de Variables:** Verifica que `EC2_IP`, `SSH_PRIVATE_KEY`, `DOCKERHUB_USER`, `DOCKERHUB_TOKEN_RO`, `MYSQL_ROOT_PASSWORD`, `DB_USER`, `DB_PASSWORD` y `CI_COMMIT_SHORT_SHA` estén definidas.
    2. **Preparación de SSH y Host Key (`C-02`):** Crea `~/.ssh/id_ec2.pem` desde la variable tipo `File` (`tr -d '\r' < "$SSH_PRIVATE_KEY" > ~/.ssh/id_ec2.pem && chmod 600 ~/.ssh/id_ec2.pem`). Como la EC2 es nueva en cada sesión de 2 horas, su host key cambia siempre: el job ejecuta `ssh-keyscan -H -T 10 "$EC2_IP" >> ~/.ssh/known_hosts` (modelo *Trust On First Use* acotado al inicio del job, evitando desactivar la validación en las conexiones posteriores de ese mismo job; documentado como riesgo aceptado del sandbox en `SEGURIDAD.md` y `ADR-006`).
    3. **Preflight de Conectividad SSH (`C-19`):** Ejecuta `ssh -i ~/.ssh/id_ec2.pem -o ConnectTimeout=10 ec2-user@"$EC2_IP" "echo SSH_OK"`. Si da timeout, aborta inmediatamente con un mensaje claro:
       `"ERROR: No se pudo conectar por SSH a $EC2_IP:22. Verificá que la sesión del Sandbox de AWS esté activa, que el Security Group permita el puerto 22 y que hayas ejecutado ./scripts/actualizar-variables-sesion.sh"`.
    4. **Provisionamiento Idempotente de la EC2 (`C-16`):**
       En **Amazon Linux 2023** (AMI utilizada por el grupo en la Parte 1 y documentada en [`AWS_EC2.md`](AWS_EC2.md)), el paquete `docker` se instala desde los repositorios oficiales con `sudo dnf install -y docker`, mientras que el plugin `docker-compose` v2 se instala descargando el binario oficial de la arquitectura (`uname -m`) en `/usr/local/lib/docker/cli-plugins/docker-compose` con verificación de ejecución (`docker compose version`) `[VERIFICAR si se mantiene AL2023 o se prefiere Ubuntu 24.04 LTS donde apt instala docker.io y docker-compose-v2 directamente]`.
    5. **Generación y envío de `.env` y `docker-compose.yml` (`C-33`):**
       Genera `.env` con `REGISTRY_BASE=docker.io/fededlv`, `IMAGE_SUFFIX=` (vacío, sin sufijo en producción) e `IMAGE_TAG=$CI_COMMIT_SHORT_SHA` (`WEB_HTTPS_PORT` toma por defecto `443` en `docker-compose.yml`), más los 6 archivos `envs/*.env` con las credenciales del alcance `production`. Los transfiere por `scp` a `~/tp-grupo16/` y aplica `chmod 600 ~/tp-grupo16/.env ~/tp-grupo16/envs/*.env`.
    6. **Login a Docker Hub por `stdin`, Pull, Up y Logout (`C-12`):**
       La variable `$DOCKERHUB_TOKEN_RO` vive en el runner, no en la EC2; por lo tanto, se inyecta por `stdin` a través del canal SSH y se cierra la sesión del registry apenas termina el `pull`:
       ```bash
       echo "$DOCKERHUB_TOKEN_RO" | ssh -i ~/.ssh/id_ec2.pem ec2-user@"$EC2_IP" \
         "sudo docker login -u '$DOCKERHUB_USER' --password-stdin"
       ssh -i ~/.ssh/id_ec2.pem ec2-user@"$EC2_IP" \
         "cd ~/tp-grupo16 && sudo docker compose pull && sudo docker compose up -d --remove-orphans && sudo docker logout"
       ```
    7. **Limpieza garantizada (`after_script`):** Elimina `~/.ssh/id_ec2.pem`, `~/.ssh/known_hosts`, `.env` y `envs/` del workspace del runner.
- **`verify-production` (`C-20`, `C-25`, `C-31`):**
  - **0. Alcance de variables por entorno (`C-25`):** Como `EC2_IP` tiene alcance `production`, solo llega a jobs que declaran ese entorno: se configura con `environment: { name: production, action: verify }` **`[VERIFICAR soporte de action: verify en la versión de GitLab del LabSys en Fase 0]`** (o, como alternativa si la versión de GitLab no soporta `action: verify`, `deploy-production` exporta `EC2_IP` en un artifact `dotenv` consumido por `verify-production`).
  - **1. Verificación positiva por HTTPS (`:443`) con reintentos:**
    Consulta con `curl -k --fail --silent --show-error --retry 10 --retry-delay 6 --retry-all-errors` la portada `https://$EC2_IP/` y los 5 endpoints que leen de las tablas de MariaDB (`/api/clientes`, `/api/pagos`, `/api/facturas`, `/api/transacciones`, `/api/tarjetas` **`[VERIFICAR contra los location de web/nginx/nginx.conf en Fase 1]`**), guardando las respuestas en un artifact `reports/verify-production.log`.
  - **2. Prueba negativa obligatoria del Puerto 80:**
    Ejecuta `if curl --connect-timeout 5 --max-time 8 -sI "http://$EC2_IP:80/"; then exit 1; else echo "OK: Puerto 80 cerrado correctamente"; fi`. Si el puerto 80 respondiera, el pipeline falla.

#### D. Procedimiento de Rollback Real desde GitLab Environments (`C-17`)
Gracias a que declaramos `environment: production` (y `staging`) y a que las imágenes en `docker.io/fededlv/<servicio>:$CI_COMMIT_SHORT_SHA` son inmutables y permanecen publicadas en Docker Hub:
1. En GitLab LabSys, ir a **Operate → Environments → production**.
2. Se visualizará el historial cronológico de todos los despliegues realizados, cada uno asociado a su commit (`SHA`).
3. En la fila del despliegue anterior al que se desea volver, hacer clic en el botón **Rollback environment (🔄 Re-deploy to environment)**.
4. GitLab relanza el job `deploy-production` de ese commit histórico: el job usa **su propio `$CI_COMMIT_SHORT_SHA`** (por lo que descarga de Docker Hub la versión anterior exacta de las 7 imágenes), pero lee el valor **actual** de las variables de CI/CD de proyecto (`EC2_IP` y `SSH_PRIVATE_KEY` de la sesión vigente).
5. En menos de 1 minuto el stack vuelve a la versión estable previa y dispara su verificación.

#### E. Troubleshooting Específico de Producción (AWS Sandbox)
| Síntoma en Producción | Causa Probable | Acción de Resolución |
|---|---|---|
| Fallo en el preflight SSH (`Connection timed out` al puerto 22) | La sesión de 2h del Sandbox expiró, `EC2_IP` quedó con la IP de la sesión anterior o el SG bloquea la IP del runner. | Verificar que la instancia esté `Running`, correr `./scripts/actualizar-variables-sesion.sh` y confirmar la regla del puerto 22 en el Security Group. |
| `Load key "...": invalid format` o `Permissions 0644 are too open` | La variable `SSH_PRIVATE_KEY` se cargó con saltos de línea Windows (`CRLF`) o incompleta. | El script limpia `\r` con `tr -d '\r'` y aplica `chmod 600`; verificar que el archivo `.pem` incluya las líneas `BEGIN` y `END`. |
| `toomanyrequests: You have reached your pull rate limit` | Límite de descargas anónimas de Docker Hub excedido. | Confirmar que el paso `docker login` con `DOCKERHUB_TOKEN_RO` se haya ejecutado antes del `docker compose pull`. |
| Un contenedor se reinicia con `Exit Code 137` (`OOMKilled`) | El servicio superó su límite de RAM en `docker-compose.yml` (ej. `api-facturas` o `api-tarjetas`). | Revisar `docker stats` y `docker inspect <contenedor>`; verificar que `api-facturas` mantenga `-Xmx256m` dentro de sus `512m` asignados. |

---

### 3. Tabla Maestra de Variables de GitLab CI/CD v2.3 (`Sección 6.4`, `C-12`, `C-23`, `C-25`, `C-26`, `C-32`, `C-33`, `C-34`)

> [!IMPORTANT]
> **Reglas de GitLab para Variables (`C-12`, `C-25`, `C-26`):**
> - **Longitud mínima para `Masked`:** GitLab exige al menos **8 caracteres** sin espacios ni saltos de línea `[VERIFICAR reglas exactas de la versión de GitLab del LabSys]`. Por eso, el usuario de base de datos se define con 8+ caracteres (ej. `fintech_app` en lugar de `appuser` que tenía 7) o se deja sin `Masked` por ser un identificador y no una contraseña.
> - **Claves privadas multilínea:** No pueden marcarse como `Masked` en GitLab; por eso `SSH_PRIVATE_KEY` se configura como tipo **`File`** y **`Protected`**.
> - **Alcance por Entorno (*Environment Scope*):** Las variables con alcance `staging` o `production` (`WEB_HTTPS_PORT`, `EC2_IP`) solo llegan a los jobs que declaran ese entorno (`C-25`). Por ello `verify-staging` y `verify-production` declaran `environment: { name: <env>, action: verify }` `[VERIFICAR soporte en Fase 0]` (o reciben el valor por artifact `dotenv`). `[VERIFICAR en Fase 0 si el tier de GitLab LabSys habilita Environment Scope; si es GitLab CE Free sin scope por entorno, se usan prefijos explícitos STAGING_DB_PASSWORD y PROD_DB_PASSWORD mapeados en cada job]`.
> - **Variables protegidas en pipelines de Merge Request (`C-26`):** Las variables marcadas como `Protected` (`DOCKERHUB_TOKEN_RO`) no se exponen en pipelines de MR originados desde ramas no protegidas; `build-images` comprueba si la variable está definida antes de ejecutar `docker login` y, si está vacía, continúa con pull anónimo informándolo en el log.

#### A. Variables Definidas en la UI del Proyecto (GitLab Settings → CI/CD → Variables)

| Clave (Key) | Tipo | Protegida (`Protected`) | Enmascarada (`Masked`) | Alcance (`Environment scope`) | Quién la usa (Jobs) | Cuándo se actualiza |
|---|---|:---:|:---:|---|---|---|
| `DOCKERHUB_USER` | Variable | Sí | No | `*` (Todos) | `build-images` (condicional), `promote-images`, `deploy-production` | **Una sola vez** (valor: `fededlv`). |
| `DOCKERHUB_TOKEN_RW` | Variable | **Sí** | **Sí** | `*` | Solo `promote-images` | **Una sola vez** (PAT de Docker Hub con permisos Read & Write). |
| `DOCKERHUB_TOKEN_RO` | Variable | **Sí** | **Sí** | `*` | `build-images` (login condicional si está definida; pull anónimo en MR, `C-26`), `deploy-production` (pull en EC2) | **Una sola vez** (PAT de Docker Hub con permisos Read-Only). |
| `WEB_HTTPS_PORT` | Variable | Sí | No | `staging` | `deploy-staging`, `verify-staging` (con `environment: { name: staging, action: verify }` o `dotenv`, `C-25`) | **Una sola vez** tras verificar el puerto libre en `docker-alumnos01` (ej. `8416`, `C-23`; en producción toma el default `443` del compose). |
| `EC2_IP` | Variable | **Sí** | No | `production` | `deploy-production`, `verify-production` (con `environment: { name: production, action: verify }` o `dotenv`, `C-25`) | **En cada sesión de 2 horas de AWS** (vía `scripts/actualizar-variables-sesion.sh` con `filter[environment_scope]=production` y fallback a `POST`, `C-25`). |
| `SSH_PRIVATE_KEY` | **File** | **Sí** | No *(multilínea)* | `production` | `deploy-production` | **En cada sesión de 2 horas de AWS** (vía `scripts/actualizar-variables-sesion.sh` con `filter[environment_scope]=production`, fallback a `POST` y `variable_type=file`, `C-25`). |
| `MYSQL_ROOT_PASSWORD` | Variable | **Sí** | **Sí** (>= 8 chars) | `staging` *(valor A)*<br>`production` *(valor B)* | `deploy-staging`, `deploy-production` | **Una sola vez** (valores independientes por entorno; rotar si hay incidente). |
| `DB_USER` | Variable | Sí | Sí *(si >= 8 chars, ej. `fintech_app`)* | `staging` *(valor A)*<br>`production` *(valor B)* | `deploy-staging`, `deploy-production` | **Una sola vez**. |
| `DB_PASSWORD` | Variable | **Sí** | **Sí** (>= 8 chars) | `staging` *(valor A)*<br>`production` *(valor B)* | `deploy-staging`, `deploy-production` | **Una sola vez** (valores independientes por entorno; rotar si hay incidente). |

#### B. Variables Propias Definidas en `.gitlab-ci.yml` y en el `.env` Generado (No en la UI, `C-32`, `C-33`)

| Variable | Dónde se define | Valor en Staging / Candidatas | Valor en Production / Release | Propósito |
|---|---|---|---|---|
| `ALUMNO` | `variables:` global en `.gitlab-ci.yml` | `grupo16` | `grupo16` *(no se usa en el nombre de imagen de Docker Hub)* | Identificador obligatorio de grupo en el registry compartido del laboratorio (`$CI_REGISTRY/<servicio>-$ALUMNO:<tag>`, `C-32`). |
| `REGISTRY_BASE` | `.env` generado por el job de deploy (y default en `docker-compose.yml`) | `$CI_REGISTRY` (`registry-alumnos.labsis.frc.utn.edu.ar:8443`) | `docker.io/fededlv` | Prefijo del registry en `${REGISTRY_BASE:-docker.io/fededlv}/<servicio>${IMAGE_SUFFIX:-}:${IMAGE_TAG:?IMAGE_TAG no definido}` (`C-33`). |
| `IMAGE_SUFFIX` | `.env` generado por el job de deploy (y default en `docker-compose.yml`) | `-grupo16` (`-$ALUMNO`) | *(vacío)* | Sufijo del nombre de imagen: `-grupo16` en el laboratorio y vacío en Docker Hub (`C-33`). |

*(Nota sobre las variables del Registry del Laboratorio — `C-32`, `C-34`: El registry de la cátedra es externo y el proyecto no tiene habilitado el Container Registry integrado de GitLab. Por ello, **`CI_REGISTRY` (`registry-alumnos.labsis.frc.utn.edu.ar:8443`), `CI_REGISTRY_USER`, `CI_REGISTRY_PASSWORD` y `CA_CERTIFICATE`** ("registry certificate"), junto con `DOCKER_DRIVER`, `DOCKER_TLS_CERTDIR`, `SERVER_USR` y `SERVER_INSTANCE`, **ya vienen definidas manualmente por la cátedra a nivel grupo** ("Desarrollo y Operaciones DevOps"): no se crean a nivel proyecto ni las inyecta automáticamente GitLab. Asimismo, la variable predefinida de ruta de imagen por proyecto de GitLab documentada en `C-32` y `ADR-002` **no existe en este entorno** y no debe definirse ni habilitarse).*

---

### 4. Architecture Decision Records (`docs/adr/`, `C-22`, `C-31`, `C-32`, `C-33`, `C-34`, `C-36`, `C-37`)

Como práctica de arquitectura de software profesional, se crearán en `docs/adr/` los siguientes registros breves de decisión (Contexto, Decisión, Alternativas Consideradas, Consecuencias):
- **`ADR-001`:** Uso de dos entornos (`staging` en `docker-alumnos01` y `production` en AWS EC2) y encuadre honesto frente a Alta Disponibilidad.
- **`ADR-002`:** Arquitectura de dos registries, cuenta académica de release (`fededlV`, `C-31`), preservación de línea base (`:parte1` y digests, sin `:latest` en `promote-images`, `C-36`) y esquema de nombres de imágenes (`C-32`, `C-33`, `C-34`):
  - **Contexto:** Además de reemplazar el túnel inverso SSH por dos registries (`$CI_REGISTRY` en el laboratorio para candidatos/staging y Docker Hub `fededlV` para releases en producción, registrando que `fededlV` es la cuenta personal de un integrante de la cual dependen los tokens del pipeline en el contexto académico, `C-01`, `C-31`), durante la Fase 0 real el pipeline falló con `error parsing reference: "/fase0-diag:43298768" is not a valid repository/tag` porque `$CI_REGISTRY_IMAGE` llegó vacía. El registry de la cátedra (`registry-alumnos.labsis.frc.utn.edu.ar:8443`) es externo (con `CI_REGISTRY`, `CI_REGISTRY_USER`, `CI_REGISTRY_PASSWORD` y `CA_CERTIFICATE` definidas manualmente a nivel grupo), no el Container Registry integrado de GitLab, por lo que `CI_REGISTRY_IMAGE` no existe. Asimismo, publicar `:latest` en `promote-images` arriesgaba pisar las imágenes de la Parte 1 en Docker Hub antes de la medición comparativa de la Fase 5 (`C-36`).
  - **Decisión:** Adoptar el esquema de nombres planos con sufijo por grupo en el laboratorio (`$CI_REGISTRY/<servicio>-$ALUMNO:<tag>` con `ALUMNO: grupo16`) y nombres sin sufijo en Docker Hub (`docker.io/fededlv/<servicio>:<tag>`), parametrizando `docker-compose.yml` con `${REGISTRY_BASE:-docker.io/fededlv}/<servicio>${IMAGE_SUFFIX:-}:${IMAGE_TAG:?IMAGE_TAG no definido}` e incluyendo validaciones fail-fast (`: "${CI_REGISTRY:?CI_REGISTRY no definido}"`, `: "${ALUMNO:?ALUMNO no definido}"`). Preservar en Fase 0 las imágenes de la Parte 1 registrando sus digests en `docs/evidencia/parte1-digests.md` y re-etiquetándolas como `docker.io/fededlv/<servicio>:parte1`, y eliminar la publicación de `:latest` en `promote-images` (publicando solo `:$CI_COMMIT_SHORT_SHA` y, en tags `v*`, `:$CI_COMMIT_TAG`, `C-36`).
  - **Alternativas consideradas:** Solicitar habilitar el Container Registry integrado de GitLab o definir manualmente `CI_REGISTRY_IMAGE`; descartadas porque el TP utiliza por diseño el registry externo compartido del laboratorio provisto por la cátedra, cuyo `.gitlab-ci.yml` de ejemplo emplea nombres planos `$CI_REGISTRY/<servicio>-$ALUMNO:<tag>`.
  - **Consecuencias:** Por tratarse de un registry externo compartido por todos los TPs sin namespace de proyecto, el sufijo `-grupo16` (`-$ALUMNO`) es obligatorio en todas las imágenes candidatas para no pisar imágenes de otros grupos (verificándose empíricamente con un `docker push` en la Fase 0 junto con el uso de `CA_CERTIFICATE`, `C-34`), mientras que en Docker Hub las imágenes promovidas mantienen nombres limpios e inmutables sin sufijo ni `:latest` bajo `docker.io/fededlv/<servicio>:$CI_COMMIT_SHORT_SHA` y la línea base queda resguardada bajo `:parte1`.
- **`ADR-003`:** Política de seguridad escalonada (separación lógica reporte/gate en un solo job, `--ignore-unfixed` vs `.trivyignore.yaml` con vencimiento).
- **`ADR-004`:** Adopción de contexto de build por servicio (`<servicio>/`) frente a contexto en la raíz del monorepo.
- **`ADR-005`:** Versionado con tag único (`$CI_COMMIT_SHORT_SHA`) para los 7 microservicios y estrategia de release atómico (sin `:latest`, `C-24`, `C-36`).
- **`ADR-006`:** Estrategia de verificación de Host Key SSH (`ssh-keyscan` TOFU por job) y automatización de variables en el entorno efímero de AWS Academy Sandbox.
- **`ADR-007` (Condicional a la puerta de decisión de Fase 0, `C-37`):** En caso de que la prueba de conectividad saliente al puerto `22` desde `runner-without-dind` hacia AWS falle en la Fase 0, documentará el bloqueo detectado, la consulta a la cátedra, las alternativas evaluadas (`[VERIFICAR]`: (a) AWS Systems Manager SSM por HTTPS sujeto a permisos de `LabRole`, (b) runner registrado en la propia EC2 sujeto a conectividad hacia el GitLab del LabSys, o (c) la vía indicada por la cátedra) y la decisión final adoptada antes de iniciar la Fase 4.

---

## Parte VI: Negocio, Riesgos y Estrategia para la Sprint Demo (`Sección 5`)

### 1. Respuestas Ejecutivas a las 4 Preguntas de "Para pensar / responder" (Enfoque CTO)

#### Pregunta 1: *¿Qué ventajas concretas obtiene FinTech Nova al pasar de un `deploy.sh` ejecutado a mano a un pipeline de GitLab? Respondan como si se lo explicaran al CTO.*
- **Eliminación del factor "máquina del desarrollador" y reducción del riesgo operativo:** Con `deploy.sh`, publicar una versión dependía de que un integrante construyera 7 imágenes manualmente en su computadora, tuviera los archivos `.env` locales actualizados y corriera un script sin validaciones previas. Si cometía un error o subía código vulnerable, impactaba directo en producción.
- **Controles de seguridad obligatorios antes de llegar al cliente (*Shift-Left*):** Hoy ningún cambio llega a producción sin pasar automáticamente por detección de secretos, análisis estático de código en las 6 tecnologías del stack, auditoría de configuración, escaneo de vulnerabilidades en las imágenes y una prueba real en un entorno de pre-producción (`staging`).
- **Trazabilidad total y capacidad de vuelta atrás (Rollback) en menos de 1 minuto:** Cada despliegue queda vinculado a un identificador único de versión (`SHA` del commit) en el panel de entornos de GitLab. Si un cambio presenta un problema de negocio en producción, cualquier miembro autorizado revierte a la versión anterior probada con un clic, sin depender de quién esté conectado ni de reconstruir nada.

#### Pregunta 2: *Si el escaneo de imágenes encuentra una vulnerabilidad crítica en una imagen base oficial que todavía no tiene parche, ¿qué decisión toman y por qué?*
- **Paso 1 — Primero reducir la superficie antes de aceptar el riesgo:** Antes de asumir que no hay solución, evaluamos cambiar la imagen base por una variante minimalista (como Alpine o imágenes solo-runtime sin herramientas de compilación) y actualizar los entornos de ejecución en EOL a versiones vigentes con soporte verificadas en la Fase 0 (`C-35`). **`[COMPLETAR EN FASE 5 con los resultados reales de la tabla comparativa Antes/Después medida el mismo día con la misma versión y base de datos de Trivy escaneando fededlv/<servicio>:parte1 contra las imágenes de la Parte 2]`** (`C-29`, `C-30`, `C-36`).
- **Paso 2 — Si el CVE persiste sin parche oficial (`unfixed`) en una librería base (por ejemplo `glibc`, `openssl` o `zlib`), no frenamos el negocio pero tampoco lo ignoramos a ciegas:**
  Bloquear el pipeline cuando el fabricante del sistema operativo aún no publicó el arreglo paralizaría todas las entregas de producto (incluso parches urgentes de nuestro propio código) sin que el equipo tenga un parche para aplicar.
- **Paso 3 — Mitigación con controles compensatorios verificables y seguimiento activo:**
  Permitimos el avance verificando que ese componente está protegido por múltiples capas en nuestra arquitectura: las APIs y la base de datos no tienen ningún puerto abierto a Internet (solo hablan dentro de la red privada interna), corren con usuarios sin privilegios (`no-root`), tienen límites estrictos de memoria y CPU para contener cualquier fallo, y el hallazgo queda registrado en el reporte de auditoría de cada sprint hasta que el proveedor publique el parche.

#### Pregunta 3: *¿Qué parte del pipeline les ahorra más tiempo gracias a la ejecución en paralelo?*
- **La combinación del grafo paralelo inicial (DAG) y la construcción/escaneo matricial de los 7 servicios:**
  1. En lugar de esperar a que terminen los 7 controles estáticos (linters, detección de secretos, SAST, dependencias e infraestructura) para recién empezar a compilar las imágenes, el pipeline lanza los controles estáticos **al mismo tiempo** que la compilación de las 7 imágenes.
  2. A su vez, la construcción (`build-images`), el escaneo con Trivy (`scan-images`) y la promoción a Docker Hub (`promote-images`) de los 7 microservicios (Java, .NET, Go, Python, Node, Web y MariaDB) corren en paralelo. Pasar de construir y escanear 7 servicios en serie a hacerlo en paralelo reduce el tiempo de espera del equipo **`[COMPLETAR EN FASE 5 con la duración real medida del pipeline con DAG frente a una corrida en serie]`**, acelerando el tiempo de respuesta ante incidentes (`C-29`).

#### Pregunta 4: *Si la aplicación estuviera caída una hora, ¿qué impacto tendría para el negocio? ¿Qué parte de su solución reduce ese riesgo y qué les faltaría para reducirlo más?*
- **Impacto de negocio de 1 hora de caída en FinTech Nova (Supuesto hipotético de negocio, `C-29`):**
  En una fintech que procesa pagos, transferencias, emisión de facturas y operaciones con tarjetas:
  - *Impacto financiero directo (modelo hipotético):* Como **supuesto hipotético de negocio** (no un dato medido) para ilustrar órdenes de magnitud ante el directorio: asumiendo un volumen conservador de 3.000 operaciones por hora con un ticket promedio de USD 50 (USD 150.000 procesados/hora) y una comisión neta del 1,5%, una hora de caída representaría **USD 2.250 de pérdida directa estimada en comisiones**, sin contar recargos por incumplimiento de SLA frente a comercios.
  - *Impacto reputacional y regulatorio:* En servicios financieros, que un cliente no pueda pagar o ver su tarjeta genera abandono inmediato hacia la competencia y posibles requerimientos de auditoría regulatoria.
- **Qué parte de nuestra solución actual reduce este riesgo:**
  1. **Prevención antes del despliegue:** El entorno de **Staging** y los **Live Checks automáticos** en el pipeline impiden que una versión rota reemplace a la versión en producción.
  2. **Recuperación automática de procesos y aislamiento de recursos:** Todos los contenedores tienen `restart: always`, `healthchecks` activos y límites de memoria/CPU (`deploy.resources.limits`), evitando que un pico de consumo en el servicio de Facturas agote la memoria del servidor y deje fuera de servicio al módulo de Pagos.
  3. **Tolerancia a fallos de proveedores externos (*Graceful Degradation*):** Si el proveedor externo de cotización de divisas o el de geolocalización de IP se cae o tarda más de 5 segundos, Pagos y Transacciones registran la operación igualmente sin interrumpir la venta.
  4. **Rollback rápido:** Si un despliegue degrada el servicio, volvemos a la imagen anterior desde GitLab en menos de 1 minuto.
- **Diagnóstico honesto — Qué nos falta para una arquitectura de Alta Disponibilidad real:**
  1. **Eliminar el Punto Único de Falla (SPOF) del servidor y de la base de datos:** Hoy los 7 contenedores corren en **una única instancia EC2** y comparten **un único contenedor de MariaDB**. Si esa máquina virtual sufre un fallo físico en AWS, toda la aplicación cae. Para mitigarlo necesitamos al menos 2 instancias EC2 en distintas Zonas de Disponibilidad detrás de un Application Load Balancer (ALB) y migrar la base de datos a **Amazon RDS Multi-AZ**.
  2. **Backups automatizados y persistencia fuera del entorno efímero:** Hoy los datos viven en un volumen local de la EC2 (sin backups automáticos a S3) y, por las reglas del Sandbox académico, se destruyen cada 2 horas. En producción real son indispensables snapshots automáticos y pruebas periódicas de restauración (RPO/RTO).
  3. **Despliegue sin corte (*Blue/Green* o *Rolling Update*):** Hoy `docker compose up -d` recrea los contenedores en el mismo host generando unos segundos de reconexión.

---

### 2. Estructura y Guion de la Sprint Demo (Máximo 10 Minutos — 4 Integrantes)

> [!IMPORTANT]
> **Reglas de oro de la exposición:**
> - **Duración objetivo:** **8 minutos 30 segundos** (dejando 1m 30s de margen de seguridad antes del límite estricto de 10 minutos).
> - **Cero teoría, cero flags de comandos, cero versiones de paquetes, cero jerga informal.** Hablamos al CTO de *FinTech Nova*.

| Bloque y Orador | Tiempo | Contenido Clave a Presentar (Foco en Valor e Impacto) | Material en Pantalla |
|---|---:|---|---|
| **1. Valor de Negocio, Evolución desde Parte 1 y Arquitectura de Entrega**<br>*(Integrante 1)* | `0:00 – 2:10`<br>(2m 10s) | • Qué logramos en este sprint: pasamos de un despliegue manual desde la máquina de un desarrollador a un circuito automatizado que valida, asegura, prueba en un entorno previo de Staging y promueve la misma imagen verificada a Producción en AWS.<br>• Qué deudas de la Parte 1 saldamos: todos los servicios corren ahora sin privilegios de administrador, sumamos controles de salud en todos los módulos y eliminamos el manejo manual de archivos de credenciales. | Diagrama de Arquitectura y Promoción (Staging → Production) en `README.md`. |
| **2. Seguridad Integrada en el Pipeline y Reducción de Riesgos**<br>*(Integrante 2)* | `2:10 – 4:25`<br>(2m 15s) | • Presentar en una frase cada control: detección de secretos en el historial, análisis de código fuente en las 6 tecnologías del stack, auditoría de configuración y escaneo de vulnerabilidades en las imágenes antes de publicarlas.<br>• **Dato concreto del equipo:** mostrar la tabla comparativa *Antes vs. Después* **`[COMPLETAR EN FASE 5]`** obtenida al actualizar los entornos de ejecución vencidos y cómo gestionamos las vulnerabilidades sin parche mediante excepciones con fecha de vencimiento y aislamiento de red.<br>• Mostrar la evidencia de cómo el pipeline bloqueó en rojo un intento de subir una configuración insegura. | Vista del Pipeline DAG en GitLab + Tabla Antes/Después y captura del bloqueo en rojo en `SEGURIDAD.md`. |
| **3. Disponibilidad, Costo de Caída y Un Único Error Interesante**<br>*(Integrante 3)* | `4:25 – 6:35`<br>(2m 10s) | • Impacto de 1 hora de caída en FinTech Nova (bajo el supuesto hipotético de negocio de pérdida por transacciones no procesadas y reputación), cómo lo mitigamos hoy (aislamiento de memoria por servicio, degradación elegante ante caída de servicios externos de cotización/geolocalización, chequeos de salud y rollback en 1 clic) y qué nos falta para alta disponibilidad real (base de datos administrada Multi-AZ y múltiples servidores).<br>• **El único error interesante del sprint:** contar en 45 segundos el problema real más valioso **`[COMPLETAR EN FASE 5]`** y su impacto. | Panel de Environments en GitLab (botón de Rollback) + Aplicación funcionando en vivo por HTTPS. |
| **4. Demostración del Circuito y Cierre Ejecutivo (`C-31`)**<br>*(Integrante 4)* | `6:35 – 8:30`<br>(1m 55s) | • Como un pipeline completo no entra en 2 minutos, mostrar **la última ejecución completa ya terminada** (junto con los reportes de auditoría descargables) y, como mucho, **relanzar en vivo únicamente el job `verify-production`** verificando automáticamente los 6 módulos en producción y confirmando que el puerto inseguro 80 está cerrado.<br>• Cierre de 20 segundos resumiendo el estado listo para escalar. | Pipeline completo finalizado + relanzamiento en vivo de `verify-production` en verde + Artifacts descargables en GitLab. |

#### Plan B de Contingencia para el Día de la Demo
Si el día de la presentación el Sandbox de AWS Academy tuviera una caída de plataforma o de red externa:
1. No se improvisa ni se pierde tiempo intentando levantar AWS en vivo.
2. Se muestra el **entorno de Staging (`docker-alumnos01`) funcionando en vivo** dentro de la red del laboratorio, junto con la **última ejecución exitosa completa del pipeline en GitLab** y las **capturas de pantalla tomadas en una misma sesión de AWS** ya embebidas en el [`README.md`](README.md) y [`AWS_EC2.md`](AWS_EC2.md).

---

## Parte VII: Orden de Fases Propuesto (`Sección 7`, v2.3)

> **Regla de oro de ejecución:** No avanzar al despliegue en AWS hasta tener el circuito completo (validación, seguridad, build, escaneo, deploy y live check) funcionando de punta a punta en **Staging (`docker-alumnos01`)**, ni avanzar a la Fase 4 si la puerta de decisión de conectividad SSH (puerto 22) en la Fase 0 falla (`C-37`).

| Fase | Contenido Principal | Entorno |
|---|---|---|
| **Fase 0 — Validaciones y Relevamiento** | Job de diagnóstico en GitLab: **matriz completa de conectividad saliente desde `runner-without-dind` (`C-37`)** hacia Docker Hub, `ghcr.io`, `public.ecr.aws` (Trivy DB), Semgrep (`semgrep.dev`), Maven Central, NuGet, npm, PyPI, Go module proxy, repositorios OS Alpine/Debian, `$CI_REGISTRY`, `docker-alumnos01` y puertos `22`/`443` hacia una EC2 de prueba (con nota de impacto y acción en el criterio de cierre para cualquier destino que falle); **puerta de decisión explícita para SSH al puerto 22 hacia AWS (`C-37`: si funciona sigue el diseño actual; si falla, no avanzar a Fase 4, consultar a la cátedra y evaluar `[VERIFICAR]` SSM por HTTPS, runner en EC2 o vía indicada por docentes en `ADR-007`)**; **tabla de relevamiento de versiones vigentes de runtimes (`Go`, `Alpine`, `Node`, `NGINX`, `.NET`) contra fuentes oficiales con fin de soporte posterior a la defensa del TP (`C-35`)**; **preservación de la línea base de la Parte 1 antes de la primera ejecución de `promote-images` con responsable asignado (`[VERIFICAR]` tags actuales en `docker.io/fededlv/<servicio>`, registrar digests `sha256:...` en `docs/evidencia/parte1-digests.md` y re-etiquetar como `docker.io/fededlv/<servicio>:parte1`, `C-36`)**; **`[VERIFICAR]` prueba empírica de `docker push` (`$CI_REGISTRY/fase0-diag-grupo16:<tag>`) y confirmación de `CA_CERTIFICATE` en Docker y Trivy (`C-27`, `C-34`)**; puerto libre (`WEB_HTTPS_PORT`, `C-23`), Environment Scope y `environment: { action: verify }` (`C-25`); tokens (`RW` y `RO`) en `fededlV` (`C-31`) y Gitleaks con `GIT_DEPTH=0`. | Laboratorio + 1 sesión corta de AWS + Local |
| **Fase 1 — Saneamiento del Código y Dockerfiles** | **Medición inicial de referencia de trabajo:** medir localmente los CVEs de las 7 imágenes de la Parte 1 como guía de trabajo (las imágenes en Docker Hub ya quedaron resguardadas en Fase 0 bajo `:parte1` y `docs/evidencia/parte1-digests.md` para el escaneo oficial del mismo día en la Fase 5, `C-30`, `C-36`). Aplicar `C-06` (contexto de build por servicio `<servicio>/`), `C-07` y `C-35` (**actualización de runtimes usando exclusivamente las versiones vigentes con soporte registradas en la tabla de la Fase 0**, incluyendo compilar Go con versión con soporte para eliminar CVEs de la `stdlib` embebidos en el binario), `C-13` (corrección de código para linters de las 6 tecnologías del stack), `C-14` (limpieza de `.orig`/`.patch` y carpetas residuales), `C-16` (usuarios `no-root` en `api-facturas` y `api-transacciones`, `healthchecks` en `db` y en las 5 APIs), `C-23`, `C-24` y `C-33` (`"${WEB_HTTPS_PORT:-443}:443"` y `${REGISTRY_BASE:-docker.io/fededlv}/<servicio>${IMAGE_SUFFIX:-}:${IMAGE_TAG:?IMAGE_TAG no definido}` en `docker-compose.yml`), `C-28` (`LABEL com.fintechnova.grupo=grupo16` en los 7 Dockerfiles) y `C-31` (verificar los 5 endpoints `/api/*` contra los `location` de `web/nginx/nginx.conf`). | Local |
| **Fase 2 — Pipeline de CI (Calidad, Seguridad y Candidatos)** | Implementar en `.gitlab-ci.yml` el DAG inicial (`C-18`, `C-19`) con `ALUMNO: grupo16` en `variables:` global (`C-32`): linters de las 6 tecnologías del stack + YAML, `scripts/validate-compose-policy.sh` aceptando `"${WEB_HTTPS_PORT:-443}:443"` y `${REGISTRY_BASE:-docker.io/fededlv}/<servicio>${IMAGE_SUFFIX:-}:${IMAGE_TAG:?IMAGE_TAG no definido}` y prohibiendo el puerto 80 (`C-08`, `C-23`, `C-24`, `C-33`), Gitleaks (`GIT_DEPTH: 0`), Semgrep (`ERROR` gate + JSON report), `trivy fs` (SCA), `trivy config` (Dockerfiles), `build-images` con validación fail-fast (`CI_REGISTRY`, `ALUMNO`) y login condicional a Docker Hub para soportar MR sin variables protegidas (`C-26`) publicando candidatos en `$CI_REGISTRY/<servicio>-$ALUMNO:$CI_COMMIT_SHORT_SHA` (`C-32`), y job unificado `scan-images` con fail-fast (`CI_REGISTRY`, `ALUMNO`), `TRIVY_USERNAME`/`TRIVY_PASSWORD` y `CA_CERTIFICATE` si corresponde (`C-27`, `C-34`), reporte + gate con `--skip-db-update` y `.trivyignore.yaml` (`C-10`, `C-11`). | Runners del laboratorio + `$CI_REGISTRY` |
| **Fase 3 — Entorno Staging (CD en Laboratorio)** | Implementar la Sección V.1 completa: `deploy-staging` en `ssh-docker-alumnos01` con fail-fast (`CI_REGISTRY`, `ALUMNO`) parametrizando `REGISTRY_BASE=$CI_REGISTRY`, `IMAGE_SUFFIX=-$ALUMNO` (`-grupo16`), `IMAGE_TAG=$CI_COMMIT_SHORT_SHA` y `WEB_HTTPS_PORT` en `.env` (sin `docker-compose.staging.yml`, `C-23`, `C-32`, `C-33`), aislamiento por proyecto/red, limpieza con `scripts/cleanup-old-images.sh` filtrando imágenes por `label=com.fintechnova.grupo=grupo16` y conservando las últimas `N=3` (`C-28`), y `verify-staging` declarando `environment: { name: staging, action: verify }` (o `dotenv`, `C-25`) con reintentos contra los 6 endpoints. | VM `docker-alumnos01` |
| **Fase 4 — Promoción a Docker Hub y Producción en AWS** | *(Sujeto a que la puerta de decisión de conectividad SSH en Fase 0 sea `OK` o se haya acordado la vía en `ADR-007`, `C-37`).* Implementar la Sección V.2 completa: job `promote-images` con fail-fast (`CI_REGISTRY`, `ALUMNO`) copiando `$CI_REGISTRY/<servicio>-$ALUMNO:$CI_COMMIT_SHORT_SHA` hacia `docker.io/fededlv/<servicio>:$CI_COMMIT_SHORT_SHA` sin sufijo (y `:$CI_COMMIT_TAG` en tags `v*`, **sin publicar `:latest`**, `C-32`, `C-36`), script `scripts/actualizar-variables-sesion.sh` con `filter[environment_scope]=production`, fallback a `POST` y `variable_type=file` (`C-25`), `deploy-production` (manual en `main` dejando el pipeline en estado esperado `blocked` hasta su disparo, `C-31`; automático en tags `v*`; generando `.env` con `REGISTRY_BASE=docker.io/fededlv`, `IMAGE_SUFFIX=` vacío e `IMAGE_TAG=$CI_COMMIT_SHORT_SHA`, `C-33`; con preflight SSH, `ssh-keyscan`, login por `stdin` y `docker logout`), `verify-production` con `environment: { name: production, action: verify }` (o `dotenv`, `C-25`, HTTPS + prueba negativa puerto 80) y prueba de Rollback desde GitLab Environments (`C-17`). | Docker Hub (`fededlv`) + AWS Sandbox |
| **Fase 5 — Evidencia Empírica y Documentación** | **Medición Antes/Después el mismo día (`C-30`, `C-36`):** escanear `docker.io/fededlv/<servicio>:parte1` (o los digests registrados en `docs/evidencia/parte1-digests.md`) contra las 7 imágenes de la Parte 2 en la misma fecha, con la misma versión de Trivy y la misma base de vulnerabilidades (registrando fecha y versión de DB). **Medir duración real del pipeline con DAG frente a una corrida en serie** y completar todos los marcadores `[COMPLETAR EN FASE 5]` (`C-29`). Prueba controlada en rama dedicada demostrando que los gates bloquean en rojo, capturas completas en una misma sesión de AWS, redacción de `SEGURIDAD.md` raíz y por servicio, actualización de `README.md`, `ERRORES.md`, `AWS_EC2.md` y creación de `docs/adr/ADR-001..006` (más `ADR-007` si se activó la puerta de decisión de SSH en Fase 0, `C-37`). | Todos |
| **Fase 6 — Preparación de la Sprint Demo** | Armado del material visual de apoyo en el repositorio, ensayo cronometrado de los 4 bloques (< 8m 30s, mostrando en el Bloque 4 el pipeline terminado y relanzando en vivo como máximo `verify-production`, `C-31`) y validación del Plan B. | Repositorio |

**Mejoras opcionales (en orden de prioridad, si queda margen de tiempo tras completar la Fase 5):**
1. Labels OCI y generación de SBOM CycloneDX por imagen (`C-21`).
2. Usuarios de base de datos individuales por microservicio en `00-databases.sh` (`C-16`).
3. Job manual `provision-ec2` con AWS CLI si el rol IAM del sandbox lo permite (`C-02`).
4. Cruce automático contra el catálogo CISA KEV para vulnerabilidades `unfixed` (`C-10`).

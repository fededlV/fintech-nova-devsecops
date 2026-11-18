# Especificación Técnica del Camino Mínimo — TP Parte 2 (FinTech Nova — Grupo 16)

> [!IMPORTANT]
> **Base documental:** Contenido normativo de `ANALISIS_Y_ESPECIFICACION_PARTE2.md` y `PLAN_IMPLEMENTACION_PARTE2.md` (`v2.3`), acotado al **camino mínimo obligatorio** del Trabajo Práctico.
> **Cuenta de Docker Hub utilizada por el Grupo 16:** `fededlV` (cuenta personal de un integrante utilizada por el equipo en el contexto académico; normalizada en referencias OCI/Docker como `fededlv`).
> **Convenciones:**
> - Todo dato sujeto a versión externa, configuración del laboratorio o permisos del entorno lleva la etiqueta **`[VERIFICAR]`** junto con el método o fuente oficial para comprobarlo en la **Fase 0**.
> - Todo resultado empírico pendiente de medición lleva el marcador **`[COMPLETAR EN FASE 5]`**.
> - Los ítems opcionales fuera del camino mínimo se referencian en `docs/MEJORAS.md`.

---

## Parte I: Auditoría del Estado Base y Saneamiento de Servicios

### 1. Radiografía General del Repositorio

- **Repositorio GitLab LabSys:** `https://labsys.frc.utn.edu.ar/gitlab/desarrollo-y-operaciones-devops/tps-2026/grupo-16/tp2026-grupo16.git`
- **Equipo (4 integrantes):** de la Vega (95680), Escobar (93052), López Mora (96274), Alfonso (96742).
- **Implicancia en el stack:** Al ser un grupo de 4 integrantes, **no** corresponde desplegar `web2` (requerido únicamente para grupos de 5 integrantes). El sistema consta de **7 contenedores**: `web`, `db`, `api-clientes`, `api-pagos`, `api-facturas`, `api-transacciones` y `api-tarjetas`.

### 2. Auditoría Microservicio por Microservicio y Deuda Técnica Detectada

| Servicio | Estado Actual (Parte 1) | Hallazgos Críticos y Deuda Detectada | Acción Correctiva en el Camino Mínimo (Parte 2) |
|---|---|---|---|
| **`web`**<br>([`web/Dockerfile`](../web/Dockerfile)) | Multistage `node:20-alpine` → `nginx:alpine`. TLS autofirmado en runtime ([`entrypoint.sh`](../web/entrypoint.sh)). Proxy con DNS dinámico en [`nginx.conf`](../web/nginx/nginx.conf). | 1. `node:20-alpine` alcanzó EOL en abril de 2026.<br>2. `FROM nginx:alpine` no fija versión menor (viola `C-35`; Hadolint 2.15.1 no lo marca porque `DL3007` solo aplica a `:latest`, verificado el 2026-11-09 en la Tarea 1.1).<br>3. `COPY web/...` asume contexto de build en la raíz (`.` en lugar de `web/`), haciendo que Docker ignore [`web/.dockerignore`](../web/.dockerignore).<br>4. Link roto en [`web/SEGURIDAD.md`](../web/SEGURIDAD.md) (`capturas/advertencia_tls.png`).<br>5. **Ejecuta como `root`:** el `Dockerfile` no declara `USER`, y `trivy config` informa `DS-0002 (HIGH)`, que bloquea el gate `iac-misconfig` (`E-01` en `ERRORES.md`). | 1. Migrar build a la **versión vigente con soporte de Node, verificada en Fase 0** (`[VERIFICAR en nodejs.org]`) y runtime a la **versión vigente con soporte de la rama `stable` de NGINX sobre Alpine, verificada en Fase 0** (`[VERIFICAR en nginx.org y alpinelinux.org/releases]`).<br>2. Cambiar `COPY` a contexto propio `web/` e incluir `LABEL com.fintechnova.grupo=grupo16`.<br>3. Agregar `healthcheck` HTTP/HTTPS y corregir link en `web/SEGURIDAD.md`.<br>4. Declarar un `USER` no-root y ajustar [`entrypoint.sh`](../web/entrypoint.sh) y las rutas de escritura de NGINX (certificado, PID y temporales). **Verificado el 2026-11-09 (Tarea 1.4):** NGINX corre como `nginx` (uid `101`) y abre el `443` sin privilegios, porque Docker (desde la versión 20.10) fija `net.ipv4.ip_unprivileged_port_start=0` en el namespace de red de cada contenedor. Requiere Docker >= 20.10 en `docker-alumnos01` y en la EC2, y no funciona con `network_mode: host` (que la política de Compose ya prohíbe). |
| **`api-clientes`**<br>([`api-clientes/Dockerfile`](../api-clientes/Dockerfile)) | Multistage `python:3.11-slim`, venv en `/opt/venv`, ejecuta como `USER appuser`. SQL parametrizado en [`main.py`](../api-clientes/main.py). | 1. Ya usa contexto propio (`api-clientes/`), lo cual contradecía a los otros 5 servicios y al `README.md`.<br>2. [`main.py`](../api-clientes/main.py) mezcla tabulaciones (`\t`) y sentencias en una sola línea (`if cursor: cursor.close()`), fallando en `flake8` (`W191`, `E701`).<br>3. En el disco local existen `api-clientes/venv/` y `__pycache__/` (ignorados por Git según `git status --ignored`, pero presentes localmente). | 1. Mantener el contexto por servicio (`api-clientes/`) como estándar para todo el proyecto, migrar a `python:3.12-slim` (más ligera, sin CVEs de `wheel`/`jaraco` y soporte hasta 2028) e incluir `LABEL com.fintechnova.grupo=grupo16`.<br>2. Formatear `main.py`, `app.py` y `db_config.py` bajo PEP8 (4 espacios) para pasar `flake8` sin errores.<br>3. Agregar `healthcheck` en compose usando `python -c "import urllib.request; urllib.request.urlopen('http://localhost:8080/')"`. |
| **`api-pagos`**<br>([`api-pagos/Dockerfile`](../api-pagos/Dockerfile)) | Single-stage `node:20-alpine`, `USER node`, pool MySQL y timeout de 5s hacia API externa en [`exchangeRate.js`](../api-pagos/src/exchangeRate.js). | 1. **Bug en [`api-pagos/.dockerignore`](../api-pagos/.dockerignore):** Línea 1 dice `node_moules/` (falta la `d`), por lo que no ignora `node_modules/`.<br>2. **Copy-paste erróneo en [`api-pagos/SEGURIDAD.md`](../api-pagos/SEGURIDAD.md):** Menciona `api-clientes`, `appuser` y `Flask`.<br>3. `node:20-alpine` en EOL y flag deprecado `npm ci --only=production`. | 1. Corregir `node_modules/` en [`api-pagos/.dockerignore`](../api-pagos/.dockerignore) (efectivo gracias al contexto por servicio `api-pagos/`).<br>2. Migrar a la **versión vigente con soporte de Node, verificada en Fase 0** (`[VERIFICAR en nodejs.org]`), usar `npm ci --omit=dev` e incluir `LABEL com.fintechnova.grupo=grupo16`.<br>3. Corregir `api-pagos/SEGURIDAD.md` y agregar `healthcheck`. |
| **`api-facturas`**<br>([`api-facturas/Dockerfile`](../api-facturas/Dockerfile)) | Multistage `maven:3.9-eclipse-temurin-21` → `eclipse-temurin:21-jre`. Heap limitado con `-Xmx256m`. | 1. **Ejecuta como `root`:** El `Dockerfile` no tiene instrucción `USER`, contradiciendo [`api-facturas/SEGURIDAD.md`](../api-facturas/SEGURIDAD.md) y [`api-facturas/README.md`](../api-facturas/README.md).<br>2. Usa contexto raíz (`COPY api-facturas/...`).<br>3. En disco local existe `api-facturas/target/` (no versionado en Git, verificado con `git ls-files`). | 1. Crear grupo/usuario del sistema (`appgroup`/`appuser`), declarar `USER appuser` e incluir `LABEL com.fintechnova.grupo=grupo16`.<br>2. Ajustar `COPY` al contexto propio `api-facturas/`.<br>3. Migrar a variante `eclipse-temurin:21-jre-alpine` para reducir el tamaño de imagen de 327MB a ~160MB y minimizar CVEs del SO base, y agregar `healthcheck` contra `http://localhost:8080/facturas` vía `wget`. |
| **`api-transacciones`**<br>([`api-transacciones/Dockerfile`](../api-transacciones/Dockerfile)) | Multistage `golang:1.22` → `alpine`. Binario estático `CGO_ENABLED=0`. Resiliencia ante caída de `ipwho.is`. | 1. **Ejecuta como `root`:** No declara `USER`, contradiciendo [`api-transacciones/SEGURIDAD.md`](../api-transacciones/SEGURIDAD.md).<br>2. Usa `FROM alpine` sin versión (`DL3006`).<br>3. `golang:1.22` está en EOL desde 2025: **Trivy detecta los CVEs de la `stdlib` de Go embebidos dentro del binario compilado**.<br>4. Archivos basura trackeados en Git: [`geolocation.go.orig`](../api-transacciones/geolocation.go.orig) y [`geolocation.go.patch`](../api-transacciones/geolocation.go.patch). | 1. Migrar builder a la **versión vigente con soporte de Go, verificada en Fase 0** (`[VERIFICAR en go.dev/doc/devel/release]`) para eliminar los CVEs de la `stdlib` embebidos en el binario, y runtime a la **versión vigente con soporte de Alpine, verificada en Fase 0** (`[VERIFICAR en alpinelinux.org/releases]`).<br>2. Instalar certificados con `apk add --no-cache ca-certificates`, crear usuario sin privilegios (`addgroup -S appgroup && adduser -S appuser -G appgroup`), declarar `USER appuser` e incluir `LABEL com.fintechnova.grupo=grupo16`.<br>3. Ajustar contexto a `api-transacciones/`, agregar `healthcheck` y eliminar `.orig` y `.patch` con `git rm`. |
| **`api-tarjetas`**<br>([`api-tarjetas/Dockerfile`](../api-tarjetas/Dockerfile)) | Multistage `dotnet/sdk:8.0` → `dotnet/aspnet:8.0`. Ejecuta como `USER $APP_UID`. | 1. `.NET 8` alcanza fin de soporte en noviembre de 2026.<br>2. Faltan `SEGURIDAD.md` y `ERRORES.md` propios; [`api-tarjetas/README.md`](../api-tarjetas/README.md) aún dice *"no incluye Dockerfile"*.<br>3. Usa contexto raíz y duplica `.dockerignore` y `Dockerfile.dockerignore`. | 1. Migrar a la **versión vigente con soporte de .NET, verificada en Fase 0** (`[VERIFICAR en el ciclo de vida oficial de .NET de Microsoft]`, cuyo fin de soporte sea posterior a la fecha prevista de defensa del TP) e incluir `LABEL com.fintechnova.grupo=grupo16`.<br>2. Pasar a contexto propio `api-tarjetas/`, eliminar `Dockerfile.dockerignore` redundante, agregar `healthcheck` y crear su documentación.<br>3. Activar `<RestorePackagesWithLockFile>true</RestorePackagesWithLockFile>` en `ApiTarjetas.csproj` y versionar `packages.lock.json`, generado después de migrar el `TargetFramework` (`E-02`). |
| **`db`**<br>([`db/Dockerfile`](../db/Dockerfile)) | `mariadb:11.8.9-ubi9`, copia `init-scripts/`, limpia CRLF con `sed` y vuelve a `USER mysql`. | 1. Sin `healthcheck` en `docker-compose.yml`.<br>2. Carpeta vacía local `db/db/init-scripts` creada con `root`.<br>3. Un único usuario `DB_USER` tiene permisos sobre las 5 bases lógicas (usuarios individuales por servicio: *Fuera del camino mínimo: ver `docs/MEJORAS.md`*). | 1. Pasar a contexto propio `db/`, incluir `LABEL com.fintechnova.grupo=grupo16` y eliminar `db/Dockerfile.dockerignore`.<br>2. Agregar `healthcheck` en `docker-compose.yml` verificando disponibilidad de `healthcheck.sh` o `mariadb-admin ping` en la imagen UBI9 `[VERIFICAR]`.<br>3. Limpiar `db/db/`. |

### 3. Decisión sobre el Contexto de Build y `.dockerignore`

En la Parte 1 existía una mezcla: `api-clientes` y `api-pagos` se construían pasando su subdirectorio como contexto (`docker build ... api-clientes/`), mientras que los otros 5 servicios usaban la raíz del repositorio (`docker build -f <servicio>/Dockerfile .`).

- **Problema de construir desde la raíz (`.`):** Cuando el contexto es `.`, el motor de Docker estándar lee únicamente el `.dockerignore` de la raíz e **ignora por completo `<servicio>/.dockerignore`**. Además, envía innecesariamente el resto del monorepo al daemon en cada build.
- **Decisión adoptada (`ADR-004`):** Estandarizar los **7 servicios para que construyan con contexto en su propio subdirectorio**:
  ```bash
  docker build -f <servicio>/Dockerfile <servicio>/
  ```
  Con esto:
  1. Cada `<servicio>/.dockerignore` se aplica de forma nativa y efectiva (haciendo que la corrección `node_moules/` → `node_modules/` en [`api-pagos/.dockerignore`](../api-pagos/.dockerignore) funcione realmente).
  2. La caché de capas de Docker solo se invalida cuando cambian archivos dentro de `<servicio>/`.
  3. Se eliminan los archivos `Dockerfile.dockerignore` acoplados a BuildKit.

### 4. Auditoría de Versiones de Runtime y Ciclo de Vida

Aplicando la estrategia **"Primero reducir, después aceptar"**, la reducción principal de vulnerabilidades (`CRITICAL` y `HIGH`) se logra actualizando los runtimes que han entrado o están por entrar en End-of-Life (EOL).

> [!IMPORTANT]
> **Criterio Obligatorio de Selección de Runtimes:**
> 1. **Ningún número de versión objetivo se asume sin verificación previa:** En la **Fase 0** se relevan las fuentes oficiales de cada tecnología y se completa la tabla de relevamiento con la versión elegida, su fecha de fin de soporte y la URL consultada. La **Fase 1** utiliza exclusivamente los valores confirmados en esta tabla.
> 2. **Regla de vigencia:** **No se elige ninguna versión cuyo fin de soporte (EOL) sea anterior a la fecha prevista de la defensa del TP.**

| Imagen Actual (Parte 1) | Servicio(s) | Estado y Fuente Oficial Consultada | Versión Confirmada en Fase 0 | Fecha de Fin de Soporte (>= 20/11/2026) | Acción Planificada para Parte 2 |
|---|---|---|---|---|---|
| `node:20-alpine` | `web` (build), `api-pagos` | **EOL desde abril de 2026** — [Node.js Releases](https://nodejs.org/en/about/previous-releases) | `node:24-alpine` (Node 24 LTS “Krypton” `24.21.0` / Alpine 3.24) | `2028-04-30` | Migrar a `node:24-alpine` con soporte activo hasta 2028; usar `npm ci --omit=dev`. |
| `golang:1.22` | `api-transacciones` (build) | **EOL desde febrero de 2025** — [Go Release History](https://go.dev/doc/devel/release) | `golang:1.27-alpine` (`go version 1.27.3`; `go 1.27` en `go.mod`) | Hasta release Go 1.29 (~agosto 2027) | Migrar builder a `golang:1.27-alpine` para eliminar CVEs de la `stdlib` embebidos en el binario compilado (`C-07`). |
| `mcr.microsoft.com/dotnet/sdk:8.0` y `aspnet:8.0` | `api-tarjetas` | **Fin de soporte en noviembre de 2026** (10/11/2026) — [.NET Support Policy](https://dotnet.microsoft.com/en-us/platform/support/policy/dotnet-core) | `mcr.microsoft.com/dotnet/sdk:10.0` y `aspnet:10.0` (`<TargetFramework>net10.0</TargetFramework>`) | `2028-11-14` | Migrar a .NET 10 LTS ya que .NET 8 alcanza fin de soporte antes/durante la defensa del TP (20/11/2026). Versionar `packages.lock.json`. |
| `nginx:alpine` (sin tag) | `web` (runtime) | Tag mutable sin versión fija — [NGINX Download](https://nginx.org/en/download.html) | `nginx:1.30-alpine` (`nginx/1.30.6` rama stable) | ~abril 2027 (reemplazo anual de rama stable) | Fijar a `nginx:1.30-alpine`. Configurar usuario no-root y ajustar rutas de escritura. |
| `alpine` (sin tag) | `api-transacciones` (runtime) e imágenes `-alpine` | Tag mutable sin versión fija — [Alpine Releases](https://alpinelinux.org/releases/) | `alpine:3.24` (`3.24.4`) | `2028-06-01` | Fijar a `alpine:3.24`. Instalar `ca-certificates` y crear usuario no-root `appuser`. |
| `eclipse-temurin:21-jre` | `api-facturas` | Java LTS vigente — [Adoptium Support](https://adoptium.net/support/) | `eclipse-temurin:21-jre-alpine` (OpenJDK 21 LTS) | Al menos Septiembre/Diciembre 2029 | Migrar a la variante `-alpine` para reducir el tamaño a ~160MB y minimizar CVEs del SO base; declarar `USER appuser`. |
| `python:3.11-slim` | `api-clientes` | Python vigente — [Python Developer Guide](https://devguide.python.org/versions/) | `python:3.12-slim` (Python 3.12, 119MB) | Octubre 2028 (soporte activo) | Migrar a `python:3.12-slim` eliminando CVEs de dependencias heredadas (`jaraco.context`/`wheel`), reduciendo peso y extendiendo soporte hasta 2028. |
| `mariadb:11.8.9-ubi9` | `db` | MariaDB LTS vigente — [MariaDB Maintenance Policy](https://mariadb.org/) | `mariadb:11.8.9-ubi9` | 2030 (soporte 5 años LTS) | Mantener `mariadb:11.8.9-ubi9`; agregar `healthcheck` en `docker-compose.yml`. |

> [!NOTE]
> **Trade-off sobre `apk upgrade` / `apt-get upgrade` en Dockerfiles:**
> Ejecutar `apk upgrade --no-cache` o `apt-get upgrade -y` dentro del `Dockerfile` permite aplicar parches de seguridad publicados después del último build de la imagen oficial, pero introduce dos contrapartidas: (1) pierde determinismo estricto entre builds realizados en fechas distintas y (2) Hadolint lo advertía con las reglas `DL3017` / `DL3005`. **Verificado el 2026-11-12:** `hadolint/hadolint:v2.15.1-alpine` ya no reporta esas reglas.
> En `SEGURIDAD.md` se documentará este trade-off explicando que la práctica madura en la industria consiste en **fijar la imagen base por digest (`@sha256:...`) y reconstruir periódicamente con `docker build --pull`**.
>
> **Decisión del 2026-11-12:** la etapa final de los 7 `Dockerfile` actualiza **todos** los paquetes del SO (`apk upgrade --no-cache`, `apt-get upgrade -y` o `microdnf -y upgrade --disablerepo=mariadb`), no una lista fija. En `db` el repositorio de MariaDB queda excluido para que el motor siga en la versión del tag base fijado (`C-35`) y solo cambie con un commit que actualice ese tag. Motivo: `scan-images [db]` falló sin cambios en `db` por `perl-DBI` (CVE-2026-78030 y CVE-2026-88815, HIGH con parche en UBI 9.9), y la actualización selectiva habría obligado a perseguir cada paquete a mano. Para que el caché de capas del daemon compartido no conserve una capa vieja, `build-images` pasa `--build-arg SECURITY_PATCH_DATE=<fecha UTC>`; al cambiar la fecha se invalida la capa de actualización y los paquetes se refrescan como mínimo una vez por día. No es un secreto, así que no contradice la regla de `--build-arg`. Cada `$CI_COMMIT_SHORT_SHA` sigue apuntando a una única imagen inmutable y escaneada.

---

## Parte II: Arquitectura de Entornos, Registries y Runners

### 1. Aclaración Oficial de la Cátedra y Diseño de Dos Entornos (`ADR-001`, `ADR-002`)

Con posterioridad a la publicación del enunciado original, la profesora a cargo del TP precisó el 2026-11-02 ([mensaje textual](evidencia/aclaracion-catedra-2026-11-02.md)) que existen **dos modalidades válidas de despliegue** bajo el circuito obligatorio:
`Evento (push o tag) → Controles estáticos (SAST, linters, etc.) → Build → Deploy → Live check desde CI/CD (curl)`

1. **Opción Servidor del Laboratorio (`docker-alumnos01`):** Utiliza el **registry externo del laboratorio** (`$CI_REGISTRY` / `registry-alumnos.labsis.frc.utn.edu.ar:8443`), con credenciales definidas por la cátedra a nivel grupo (`CI_REGISTRY`, `CI_REGISTRY_USER`, `CI_REGISTRY_PASSWORD`, `CA_CERTIFICATE`), y el runner `ssh-docker-alumnos01`, que ya tienen conectividad preconfigurada dentro de la red del laboratorio.
2. **Opción AWS EC2 (Sandbox de AWS Academy):** Las imágenes se publican en **Docker Hub** y el pipeline despliega en la instancia EC2 mediante **SSH**.

#### Decisión Estratégica del Grupo 16: Integrar Ambos Entornos (Staging + Production)

El equipo implementa un flujo de entrega continua de dos etapas donde **la misma imagen inmutable (mismo `$CI_COMMIT_SHORT_SHA`) se valida primero en el laboratorio (`staging`) y, únicamente si supera el live check automático, se promueve a Docker Hub (`fededlv`) para desplegarse en AWS EC2 (`production`)**:

| Dimensión | Entorno **Staging** (Pre-producción) | Entorno **Production** (Producción) |
|---|---|---|
| **Infraestructura destino** | VM compartida del laboratorio `docker-alumnos01` | Instancia EC2 en el Sandbox de AWS Academy (`us-east-1`) |
| **Container Registry** | **Registry externo del laboratorio (`$CI_REGISTRY`)** con credenciales definidas por la cátedra a nivel grupo — *Registry de Candidatos* | **Docker Hub (`docker.io/fededlv`)** — *Registry de Release* |
| **Esquema de nombres de imagen** | `$CI_REGISTRY/<servicio>-$ALUMNO:<tag>` (con `ALUMNO: grupo16`, sufijo obligatorio en registry compartido) | `docker.io/fededlv/<servicio>:<tag>` (sin sufijo) |
| **Runner de despliegue** | `ssh-docker-alumnos01` (ejecuta directamente en la VM) | `runner-without-dind` (o el verificado en Fase 0), conectando por SSH a la EC2 |
| **Condición de disparo** | **Automático** en cada push a `main`, a `develop` (rama de integración protegida) y en tags `v*` | **Manual (`when: manual`)** en `main` (para no fallar cuando el sandbox de 2h está apagado); **automático** en tags `v*` |
| **Verificación (Live check)** | `curl` con reintentos contra el puerto de staging en `docker-alumnos01` | `curl` por HTTPS (`:443`) a la IP pública de la EC2 + **prueba negativa del puerto 80** |
| **Entorno y bloqueo GitLab** | `environment: staging` + `resource_group: staging` | `environment: production` + `resource_group: production` |

#### Política de Nombres de Imágenes y Parametrización

El registry de la cátedra es externo al proyecto (no es el Container Registry integrado de GitLab) y es compartido por todos los grupos de la materia, por lo que utiliza nombres planos con sufijo obligatorio por grupo:

| Entorno | Registry | Formato | Variables en `.env` / Compose |
|---|---|---|---|
| **Staging / candidatas** | `$CI_REGISTRY` (laboratorio) | `$CI_REGISTRY/<servicio>-$ALUMNO:<tag>` con `ALUMNO: grupo16` | `REGISTRY_BASE=$CI_REGISTRY`<br>`IMAGE_SUFFIX=-grupo16` (`-$ALUMNO`) |
| **Production / release** | Docker Hub | `docker.io/fededlv/<servicio>:<tag>` (sin sufijo) | `REGISTRY_BASE=docker.io/fededlv`<br>`IMAGE_SUFFIX=` *(vacío)* |

Donde `<servicio>` toma los 7 valores del stack (`web`, `db`, `api-clientes`, `api-pagos`, `api-facturas`, `api-transacciones`, `api-tarjetas`), `<tag>` es `$CI_COMMIT_SHORT_SHA`, y en [`docker-compose.yml`](../docker-compose.yml) cada servicio declara:
```yaml
${REGISTRY_BASE:-docker.io/fededlv}/<servicio>${IMAGE_SUFFIX:-}:${IMAGE_TAG:?IMAGE_TAG no definido}
```

> [!WARNING]
> **Encuadre Arquitectónico Honesto (Obligatorio en Documentación y Sprint Demo):**
> Contar con dos entornos (`staging` en el laboratorio y `production` en AWS) **NO constituye Alta Disponibilidad (HA) de la aplicación**. No existe balanceo de carga ni failover automático de DNS entre la UTN y AWS, las bases de datos son independientes y `docker-alumnos01` solo es accesible desde la red interna del laboratorio.
>
> **Valor real que aporta este diseño al negocio y al equipo:**
> Aporta **resiliencia en el proceso de entrega y aseguramiento de calidad**:
> 1. **Protección del presupuesto y tiempo del Sandbox:** Permite desarrollar, probar y depurar el pipeline de CI/CD las 24 horas en `staging` sin consumir sesiones de 2 horas de AWS Academy.
> 2. **Promoción de artefactos probados (*Build Once, Deploy Anywhere*):** Ninguna imagen llega a Docker Hub ni a producción sin haber levantado y respondido correctamente a consultas reales de base de datos en `staging`.
> 3. **Plan de Contingencia (Plan B) para la Sprint Demo:** Si el día de la presentación el Sandbox de AWS presenta una caída o problema de red externo, el equipo puede demostrar el flujo completo en vivo sobre `staging` respaldado por las capturas y evidencias de la sesión de `production`.

### 2. Análisis de Runners y Seguridad en un Daemon Compartido

- **`runner-without-dind` (#22) y `devops-runner` (#12):** Ejecutan los jobs de validación, seguridad estática, build, escaneo de imágenes, promoción a Docker Hub y deploy por SSH a AWS EC2.
- **`ssh-docker-alumnos01` (#24):** Ejecuta exclusivamente el job `deploy-staging` dentro de la VM `docker-alumnos01`.

> [!CAUTION]
> **Riesgo del Entorno Compartido:**
> El runner `runner-without-dind` monta el socket `/var/run/docker.sock` del host físico del laboratorio, el cual es **compartido por todos los grupos de la cátedra**. Cualquier contenedor o imagen local dejada en ese daemon es visible para otros jobs en el mismo host.
>
> **Reglas de diseño obligatorias para mitigar este riesgo:**
> 1. **Cero dependencia de imágenes locales entre jobs y validación fail-fast:** Todos los jobs que arman nombres de imagen (`build-images`, `scan-images`, `deploy-staging`, `promote-images`) ejecutan al inicio una validación temprana fail-fast (`: "${CI_REGISTRY:?CI_REGISTRY no definido}"` y `: "${ALUMNO:?ALUMNO no definido}"`) para cortar con un mensaje claro si alguna variable estuviera vacía. El job `build-images` construye la imagen etiquetándola con el sufijo de grupo (`$CI_REGISTRY/<servicio>-$ALUMNO:$CI_COMMIT_SHORT_SHA`, con `ALUMNO: grupo16`), la sube inmediatamente al registry externo del laboratorio y elimina la etiqueta local en su `after_script` (`docker rmi`).
> 2. **Escaneo y promoción desde el Registry:** Tanto `scan-images` como `promote-images` descargan la imagen por su ruta completa `$CI_REGISTRY/<servicio>-$ALUMNO:$CI_COMMIT_SHORT_SHA`, por lo que funcionan sin importar en qué runner caiga cada job y sin pisar imágenes de otros grupos en el registry compartido.
> 3. **Cero secretos en `--build-arg` ni en capas de imágenes:** Ningún secreto se pasa jamás durante el `docker build`.

### 3. Apartamiento Explícito respecto de la Guía de Referencia de la Cátedra

Se adopta de la guía de la Clase 13 (`clase-13-analisis-de-codigo-y-seguridad-en-cicd/.gitlab-ci.yml`) el esquema de nombres planos en el registry del laboratorio (`$CI_REGISTRY/<servicio>-$ALUMNO:$CI_COMMIT_SHORT_SHA` con `ALUMNO: grupo16`) y los nombres de runners/convenciones de la VM del laboratorio, pero el equipo **se aparta explícitamente de sus simplificaciones pedagógicas** por motivos de seguridad e ingeniería:

| Práctica en la Guía de Clase 13 | Qué Implementa el Grupo 16 | Justificación Técnica y de Seguridad |
|---|---|---|
| `docker login -p "$CI_REGISTRY_PASSWORD"` | `echo "$PASS" \| docker login -u "$USER" --password-stdin` | Pasar la contraseña con `-p` la expone en texto plano en la tabla de procesos (`ps aux`) del host compartido y genera advertencias de inseguridad en Docker. |
| `aquasec/trivy:latest` (tags flotantes) | Versiones fijadas en todas las herramientas (`aquasec/trivy:0.75.0`, `semgrep/semgrep:1.100.0`, `hadolint/hadolint:v2.15.1-alpine`, `zricethezav/gitleaks:v8.30.1`, `pipelinecomponents/yamllint:0.35.0`) | Garantiza que el pipeline sea reproducible y no se rompa sorpresivamente por un cambio de interfaz en una versión mayor de la herramienta. |
| `allow_failure: true` en build y escaneos | **`allow_failure: false`** (por defecto) en todos los gates de calidad y seguridad | `allow_failure: true` deja el pipeline "verde con advertencias amarillas" aunque la herramienta falle o detecte vulnerabilidades críticas, anulando el propósito del control. |
| Escanear `:latest` después de publicar | Escanear la imagen candidata `:$CI_COMMIT_SHORT_SHA` **antes** de desplegar en staging y **antes** de promover a Docker Hub | Garantiza trazabilidad exacta entre el código auditado y el binario desplegado, e impide publicar en el registry de producción (`fededlv`) imágenes que no superaron el gate. |
| `CI_DEBUG_TRACE: "true"` (comentado) | **Estrictamente prohibido** (y sin `set -x` en bloques con credenciales) | `CI_DEBUG_TRACE` vuelca en el log público del job todas las variables de entorno, incluyendo tokens y claves privadas. |

### 4. Tag Único por Pipeline y Release Atómico (`ADR-005`)

- **Decisión:** Cada commit produce **siempre los 7 microservicios** etiquetados con el mismo `$CI_COMMIT_SHORT_SHA`. No se utiliza `rules: changes:` para construir solo servicios modificados.
- **Regla de inmutabilidad (`E-06`):** Un mismo `$CI_COMMIT_SHORT_SHA` corresponde a una sola imagen. `build-images` comprueba al inicio con `docker manifest inspect` si la imagen candidata ya existe:
  - **Si existe:** no reconstruye y reutiliza esa imagen, también al reejecutar un pipeline o en un pipeline de tag.
  - **Si no existe en un pipeline de rama:** construye y publica.
  - **Si no existe en un pipeline de tag `v*`:** falla con un mensaje claro, porque el tag debe apuntar a un commit ya procesado en un pipeline de rama.
  - Los controles estáticos, `scan-images` y los live checks se ejecutan igual en todos los casos, por lo que el pipeline de tag mantiene el circuito pedido por la cátedra.
- **Por qué:** [`docker-compose.yml`](../docker-compose.yml) parametriza todo el stack con una única variable `IMAGE_TAG=$CI_COMMIT_SHORT_SHA`. Si un commit modificara solo `api-pagos` y se omitiera el build de los otros 6 servicios, no existirían imágenes con el tag del nuevo commit para `web`, `db`, etc., y el `docker compose pull` fallaría en el despliegue. Gracias al contexto por servicio y la caché de capas, reconstruir un servicio sin cambios toma pocos segundos y garantiza un **Release Atómico**: o las 7 imágenes del commit superan todos los controles y avanzan juntas, o no se promueve ninguna.

---

## Parte III: Diagramas de Arquitectura y del Pipeline (DAG)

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

### 2. Diagrama del Pipeline como DAG

El pipeline utiliza un **Grafo Acíclico Dirigido (DAG)** mediante `needs:`. Siguiendo el circuito indicado por la cátedra ([mensaje del 2026-11-02](evidencia/aclaracion-catedra-2026-11-02.md)), los controles estáticos (linting, secretos, SAST, SCA, IaC) se ejecutan **primero y en paralelo entre sí**. La compilación de las 7 imágenes (`build-images`) declara `needs:` sobre todos ellos y **solo comienza si los 7 terminaron en verde**, por lo que ninguna imagen de un commit rechazado llega al registry compartido. Las 7 imágenes se construyen en paralelo, y el escaneo (`scan-images`) y los despliegues quedan bloqueados hasta que el paso anterior haya finalizado en verde. El escaneo se ejecuta después del push porque necesita la imagen construida y los jobs no comparten imágenes locales:

```mermaid
flowchart LR
    subgraph STATIC_GATES ["Controles Estáticos y Calidad (en paralelo entre sí, needs: [])"]
        direction TB
        L_YAML["lint-yaml<br>(yamllint + compose policy)<br>🛑 Corta en error"]
        L_HADO["lint-dockerfiles<br>(Hadolint x7)<br>🛑 Corta en error/warning"]
        L_CODE["lint-code (x6)<br>(flake8, go vet, eslint,<br>mvn, dotnet format)<br>🛑 Corta en error"]
        S_LEAKS["secret-detection<br>(Gitleaks GIT_DEPTH=0)<br>🛑 Corta + Rotar"]
        S_SAST["sast-semgrep<br>(Semgrep ERROR)<br>🛑 Corta en ERROR<br>📄 Artifact JSON"]
        S_SCA["sca-dependencies<br>(trivy fs)<br>🛑 Corta CRIT/HIGH fixed<br>📄 Artifact JSON"]
        S_IAC["iac-misconfig<br>(trivy config Dockerfiles)<br>🛑 Corta CRIT/HIGH<br>📄 Artifact JSON"]
    end

    BUILD["build-images (x7 matrix)<br>Contexto por servicio<br>Push a $CI_REGISTRY/<svc>-$ALUMNO:<sha><br>Reutiliza la imagen si el sha ya existe"]

    SCAN["scan-images (x7 matrix)<br>(Trivy Report + Gate unificados)<br>🛑 Corta CRIT/HIGH fixed<br>📄 Artifacts JSON/Table"]

    STG_DEP["deploy-staging<br>(VM docker-alumnos01)<br>env: staging"]
    STG_VER["verify-staging<br>(curl HTTPS x6 endpoints)<br>🛑 Corta si != 200"]
    STG_DAST["dast-staging (mejora M-02)<br>(ZAP Baseline pasivo)<br>🛑 Corta en regla FAIL<br>📄 Artifacts HTML/JSON"]

    PROMOTE["promote-images (x7 matrix)<br>Copia $CI_REGISTRY/<svc>-$ALUMNO:<sha><br>a docker.io/fededlv/<svc>:<sha> (sin :latest)"]

    PROD_DEP["deploy-production<br>(AWS EC2 vía SSH)<br>env: production<br>🔘 Manual en main / Auto en tag v*"]
    PROD_VER["verify-production<br>(curl HTTPS :443 x6<br>+ fallo esperado en :80)"]

    STATIC_GATES -->|"needs: [todos los controles]"| BUILD
    BUILD --> SCAN
    SCAN -->|"needs: [todos los 7 scans]"| STG_DEP
    STG_DEP --> STG_VER
    STG_VER --> STG_DAST
    STG_DAST -->|"needs: [verify-staging, dast-staging]"| PROMOTE
    PROMOTE -->|"needs: [todas las 7 promociones]"| PROD_DEP
    PROD_DEP --> PROD_VER
```

---

## Parte IV: Especificación de Seguridad y Calidad en el Pipeline

### 1. Matriz de Políticas del Pipeline (Escalas Nativas)

| Categoría | Herramienta y Versión `[VERIFICAR]` | Escala Nativa | Condición / Severidad | Acción del Pipeline | Justificación y Gobierno |
|---|---|---|---|---|---|
| **1. Detección de Secretos** | **Gitleaks**<br>(`zricethezav/gitleaks` con `GIT_DEPTH: 0`) | Binaria (Hallazgo de secreto) | Cualquier secreto detectado en el árbol actual o en el historial de commits | **BLOQUEA (`exit 1`) + Protocolo de Rotación** | Si una credencial entró a un commit, ya está en el historial de Git aunque se borre después: **se bloquea el pipeline y se revoca/rota inmediatamente la credencial**. Falsos positivos auditados se excluyen por fingerprint en `.gitleaksignore` con justificación en `SEGURIDAD.md`. |
| **2. Análisis Estático de Código (SAST)** | **Semgrep**<br>(`semgrep/semgrep` con `p/default` y `p/owasp-top-ten`; verificado el 2026-11-12: `p/default` ya incluye las reglas de Python, JavaScript, Go, Java, C# y NGINX, por lo que no se agregan packs por lenguaje) | `ERROR`<br>`WARNING`<br>`INFO` | **`ERROR`** | **BLOQUEA (`--severity ERROR --error`, `exit 1`)** | Vulnerabilidades de alta certeza en el código fuente propio (SQLi, Command Injection, SSRF, Path Traversal). Impide avanzar al build, al escaneo de imagen y al deploy. |
| | | | **`WARNING` / `INFO`** | **INFORMA** (Artifact `reports/semgrep-sast.json`, `when: always`) | Se ejecuta un paso previo sin `--error` que exporta todos los hallazgos (`ERROR`, `WARNING`, `INFO`) para revisión del equipo sin frenar por advertencias heurísticas. |
| **3. Buenas Prácticas en Dockerfiles** | **Hadolint**<br>(`hadolint/hadolint`) | `error`<br>`warning`<br>`info`<br>`style` | **`error` y `warning`** (`--failure-threshold warning`) | **BLOQUEA (`exit 1`)** | Hadolint audita **malas prácticas de seguridad e ingeniería**. Reglas como `DL3002` (último `USER` es `root`) o `DL3006` (imagen sin tag) violan requisitos obligatorios del TP y cortan el pipeline. |
| | | | **`info` y `style`** (ej. `DL3008`, `DL3018`) | **INFORMA** | Configuradas en `.hadolint.yaml` bajo nivel informativo: exigir versiones exactas de cada sub-paquete `apk`/`apt` rompe la reproducibilidad cuando la distribución rota parches menores. |
| **4. Vulnerabilidades en Imágenes (Contenedores)** | **Trivy Image**<br>(`aquasec/trivy`) | `CRITICAL`<br>`HIGH`<br>`MEDIUM`<br>`LOW`<br>`UNKNOWN` | **`CRITICAL` y `HIGH` con parche (`fixed`)** no exceptuadas | **BLOQUEA (`--exit-code 1`)** | Si existe versión corregida upstream del paquete o librería, el pipeline falla y la imagen **no se despliega en Staging ni se promueve a Docker Hub**. |
| | | | **`CRITICAL` y `HIGH` con parche (`fixed`) exceptuadas en `.trivyignore.yaml`** | **ACEPTACIÓN TEMPORAL CON VENCIMIENTO (`expired_at`)** | Solo para CVEs con parche cuya aplicación requiera un cambio mayor incompatible, que sean un falso positivo demostrado o *(agregado el 2026-11-13)* cuyo parche ya esté publicado upstream pero todavía no en los repositorios de los que actualiza la imagen base (por ejemplo, UBI detrás de RHEL), siempre que el componente vulnerable esté demostrablemente ausente de la imagen; en este último caso la entrada se ata al paquete exacto con `purls` y vence en dos semanas como máximo. Requiere `id`, `statement` y `expired_at`. **Al vencer la fecha, Trivy reactiva automáticamente el bloqueo**. |
| | | | **`CRITICAL` y `HIGH` sin parche (`unfixed`)** | **NO BLOQUEA en el gate (`--ignore-unfixed`) + Auditoría en `trivy-report`** | En librerías base de espacio de usuario (`glibc`, `musl`, `openssl`, `libcrypto3`, `zlib`), Debian/Alpine pueden demorar el parche. No van en `.trivyignore.yaml` (porque `--ignore-unfixed` ya las filtra en el gate), sino que quedan en `reports/trivy-image-<svc>.json` (`when: always`) y se auditan en `SEGURIDAD.md` bajo controles compensatorios verificables. *(Cruce automático con catálogo CISA KEV: Fuera del camino mínimo: ver `docs/MEJORAS.md`).* |
| | | | **`MEDIUM` y `LOW`** | **INFORMA** (Artifact JSON y tabla con `--exit-code 0`) | Quedan documentadas en los reportes descargables del pipeline para mejora continua. |
| **5. Análisis de Dependencias (SCA)** | **Trivy FS**<br>(`trivy fs`) | `CRITICAL`<br>`HIGH`<br>`MEDIUM`<br>`LOW` | **`CRITICAL` y `HIGH` con parche (`fixed`)** | **BLOQUEA (`--exit-code 1`)** | Audita `requirements.txt`, `package-lock.json`, `pom.xml`, `go.mod` y `packages.lock.json` aplicando la misma política que `trivy image` (reporte completo + gate con `--ignore-unfixed` y `.trivyignore.yaml`). Trivy no analiza `.csproj` (`E-02`). Para evitar errores `429` de Maven Central (`E-03`), un job previo `resolve-maven-deps` ejecuta `mvn dependency:resolve` con `-Dmaven.repo.local=$CI_PROJECT_DIR/.m2/repository`, borra los `.jar` y entrega solo los POM (~9 MB) a `sca-dependencies` por artifact. Trivy lee `~/.m2/repository`, así que el job enlaza `$HOME/.m2` al artifact y escanea con `--offline-scan` y `--skip-dirs .m2` (verificado en local el 2026-11-12: `api-facturas/pom.xml` da 74 paquetes, igual que en modo online, contra 4 sin repositorio local). `web` solo tiene `devDependencies` y no aporta paquetes al reporte. |
| **6. Infraestructura como Código (IaC)** | **Trivy Config** (Dockerfiles) + **Script de Política** (`scripts/validate-compose-policy.sh` sobre `docker-compose.yml`) | `CRITICAL`<br>`HIGH`<br>`MEDIUM`<br>`LOW` | **`CRITICAL` y `HIGH`** / Violación de reglas del TP en Compose | **BLOQUEA (`exit 1`)** | `trivy config` audita los 7 `Dockerfile` contra políticas AVD/CIS. Para `docker-compose.yml` (que `trivy config` no analiza: **verificado el 2026-11-07**, `trivy config docker-compose.yml` informa 0 objetivos escaneados, mientras que sobre `web/Dockerfile` detecta `DS-0002`), `scripts/validate-compose-policy.sh` acepta el puerto parametrizado `"${WEB_HTTPS_PORT:-443}:443"` en `web`, exige el esquema de imagen `${REGISTRY_BASE:-docker.io/fededlv}/<servicio>${IMAGE_SUFFIX:-}:${IMAGE_TAG:?IMAGE_TAG no definido}` (sin default `:latest`), y bloquea si algún servicio aparte de `web` publica puertos, si aparece el puerto `80`, si hay `privileged: true` o `network_mode: host`, o si falta `restart: always`, `deploy.resources.limits` o `healthcheck`. *(KICS: Fuera del camino mínimo: ver `docs/MEJORAS.md`).* |
| **7. Linting de Lenguajes y YAML** | Linters de las **6 tecnologías del stack + `yamllint`** | Error / Advertencia | **Error de sintaxis, tipado, formato obligatorio o YAML inválido** | **BLOQUEA (`exit 1`)** | Garantiza calidad homogénea en Python (`flake8`), Node (`node --check`/ESLint), Vite (`npm run build`), Java (`mvn test-compile`), Go (`gofmt -l` + `go vet`), C# (`dotnet format --verify-no-changes` + `dotnet build -warnaserror`) y YAML (`yamllint`). |
| **8. Análisis Dinámico (DAST, mejora M-02)** | **OWASP ZAP Baseline**<br>(`zaproxy/zap-stable:2.17.0`, job `dast-staging`) | `FAIL`<br>`WARN`<br>`INFO`<br>`IGNORE` (acción por regla en `zap-rules.tsv`) | **Reglas `FAIL`:** `10020` (anti-clickjacking), `10021` (`X-Content-Type-Options`), `10035` (HSTS) y `10036` (header `Server`) | **BLOQUEA (`exit 1`) la promoción a Docker Hub y Producción** | Escaneo pasivo (spider de 1 minuto, sin ataques activos) contra Staging después de `verify-staging`; nunca contra Producción. `-I` evita que los `WARN` fallen el job: lo que bloquea queda versionado en `zap-rules.tsv` (decisión `D-01`). Los 3 headers se agregan en `web/nginx/nginx.conf`. |
| | | | **`WARN`:** `10038` (CSP) y el resto de las reglas pasivas | **INFORMA** (Artifacts `reports/zap-report.html` y `.json`, `when: always`) | La CSP queda como riesgo aceptado temporal (`SEGURIDAD.md` §5): una política mal ajustada rompe la SPA. Diseño en `docs/MEJORAS.md` §3. |

### 2. Job Unificado de Escaneo de Imagen, Autenticación Trivy y Mitigación de `TOOMANYREQUESTS`

Ejecutar 7 servicios × 2 jobs separados (`trivy-report` + `trivy-gate`) provocaría **14 descargas simultáneas de la base de datos de vulnerabilidades de Trivy** en cada corrida desde la misma IP pública de salida del laboratorio compartida con todos los demás grupos, causando fallos por límite de tasa (`TOOMANYREQUESTS`).

Para resolverlo sin perder la separación lógica entre reporte completo y gate estricto (y **sin usar jamás `allow_failure: true`**):

1. **Unificación en un único job `scan-images` por servicio (7 ejecuciones en vez de 14), validación fail-fast y autenticación/TLS contra `$CI_REGISTRY`:**
   - **Validación temprana fail-fast:** Al inicio del script, tanto `build-images` como `scan-images`, `deploy-staging` y `promote-images` ejecutan `: "${CI_REGISTRY:?CI_REGISTRY no definido}"` y `: "${ALUMNO:?ALUMNO no definido}"` para que cualquier variable faltante corte el job inmediatamente con un mensaje claro.
   - **Autenticación y TLS de Docker y Trivy contra `$CI_REGISTRY`:** Como `scan-images` descarga las imágenes candidatas `$CI_REGISTRY/${SERVICE}-${ALUMNO}:$CI_COMMIT_SHORT_SHA` desde el registry externo del laboratorio (`registry-alumnos.labsis.frc.utn.edu.ar:8443`), el job define `TRIVY_USERNAME: "$CI_REGISTRY_USER"` y `TRIVY_PASSWORD: "$CI_REGISTRY_PASSWORD"`. Además, a nivel grupo existe la variable `CA_CERTIFICATE` ("registry certificate") provista por la cátedra: en la **Fase 0** se verificó empíricamente (2026-11-07, ver Parte V.1.A.8) que **Docker no lo necesita** y que **Trivy sí** (con `SSL_CERT_FILE` apuntando al bundle del sistema más `CA_CERTIFICATE`). En consecuencia, `scan-images` concatena `CA_CERTIFICATE` con `/etc/ssl/certs/ca-certificates.crt` en un bundle propio del job y exporta `SSL_CERT_FILE`, mientras que `build-images`, `promote-images` y `deploy-staging` no instalan el certificado.
   - **Paso A (Reporte Completo):** Ejecuta Trivy sobre `$CI_REGISTRY/${SERVICE}-${ALUMNO}:$CI_COMMIT_SHORT_SHA` descargando la base desde el espejo oficial en AWS Public ECR (`--db-repository public.ecr.aws/aquasecurity/trivy-db` y `--java-db-repository public.ecr.aws/aquasecurity/trivy-java-db` `[VERIFICAR]`), con `--image-src remote` para leer del registry y no del daemon compartido, y con `--exit-code 0`, generando `reports/trivy-image-${SERVICE}.json` y `reports/trivy-image-${SERVICE}.txt`.
   - **Paso B (Gate Estricto sin re-descargar la DB):** Ejecuta inmediatamente Trivy sobre `$CI_REGISTRY/${SERVICE}-${ALUMNO}:$CI_COMMIT_SHORT_SHA` con `--image-src remote`, `--skip-db-update`, `--skip-java-db-update`, `--severity CRITICAL,HIGH`, `--ignore-unfixed`, `--ignorefile .trivyignore.yaml` y `--exit-code 1`.
   - **Timeout de Trivy (2026-11-16):** el job define `TRIVY_TIMEOUT: 15m` para los dos pasos. Trivy descarga la Java DB dentro del escaneo (solo en imágenes con JAR) y ese tiempo cuenta contra el timeout por defecto de 5 minutos. En el pipeline 16963, con los 7 scans descargando las bases a la vez, `scan-images [api-facturas]` cortó con `context deadline exceeded` (bitácora §42).
   - **Paso C (Artifacts siempre disponibles):** El bloque `artifacts:` tiene `when: always` (`expire_in: 30 days`). Si el Paso B encuentra un CVE crítico con parche y corta el pipeline con `exit 1`, el reporte completo generado en el Paso A se sube igualmente a GitLab para su inspección.
2. **Autenticación previa condicional en Docker Hub antes del Build:**
   En `build-images`, el runner utiliza `DOCKERHUB_TOKEN_RO` antes de construir para que las descargas de imágenes base (`python`, `node`, `alpine`, etc.) usen el cupo autenticado `[VERIFICAR límites vigentes de Docker Hub]`. Como `DOCKERHUB_TOKEN_RO` está marcada como **`Protected`**, no llega a los pipelines de Merge Request desde ramas no protegidas; por lo tanto, el login a Docker Hub en `build-images` es **condicional**: solo se ejecuta si `[ -n "${DOCKERHUB_TOKEN_RO:-}" ]` y, en caso contrario, emite un mensaje informativo (`"INFO: Pipeline en rama no protegida; usando pull anónimo de imágenes base"`) y continúa sin fallar.

### 3. Escenario Operativo: "¿Qué pasa si el pipeline se pone en rojo sin cambios de código?"

Un commit que ayer pasó en verde hoy puede fallar en `scan-images` porque durante la noche se publicó un nuevo CVE `CRITICAL`/`HIGH` con parche en la base de Trivy para un paquete incluido en la imagen.
**Procedimiento de respuesta (a documentar en `SEGURIDAD.md`):**
1. Inspeccionar el artifact `reports/trivy-image-<servicio>.json` para identificar el paquete afectado y la versión que corrige el CVE (`FixedVersion`).
2. Si el paquete es del SO, alcanza con un commit nuevo en un día posterior: el build vuelve a ejecutar la actualización completa de paquetes (`SECURITY_PATCH_DATE`, Parte I.4) e incorpora el parche. Si el parche se publicó el mismo día de un build anterior, la capa de actualización de ese día está en caché y hace falta esperar al día siguiente o usar la excepción del paso 3. Si es una dependencia de lenguaje (npm, Maven, pip, NuGet) o de la imagen base, el commit nuevo debe actualizar su versión. En todos los casos se necesita un commit nuevo, porque `build-images` no reconstruye un `$CI_COMMIT_SHORT_SHA` existente (Parte II.4).
3. Solo si el parche publicado requiere una migración mayor incompatible en el corto plazo, o si todavía no llegó a los repositorios de la imagen base y el componente vulnerable no está instalado (ver `SEGURIDAD.md` §5.1), registrar el CVE en `.trivyignore.yaml` con su justificación técnica (`statement`), controles compensatorios y una fecha de expiración (`expired_at`) cercana, dejando trazabilidad en el commit.

### 4. Controles Compensatorios Verificables en el Repositorio

Para las vulnerabilidades `unfixed` en librerías base de espacio de usuario (`glibc`, `musl`, `openssl`, `libcrypto3`, `zlib`), la reducción de explotabilidad descansa en **4 controles compensatorios verificables línea por línea en el repositorio** (excluyendo TLS de borde, ya que cifrar el canal HTTPS externo no impide que una petición HTTP legítima alcance una librería interna):

1. **Aislamiento de Red Interna (`docker-compose.yml` y `web/nginx/nginx.conf`):**
   - Solo `web` declara `ports:`. Las 5 APIs y `db` no exponen ningún puerto en la interfaz de red del host EC2 ni de `docker-alumnos01`; solo reciben tráfico HTTP reescrito por NGINX dentro de la red bridge interna.
2. **Ejecución sin Privilegios (`no-root`) en los 7 Contenedores:**
   - `api-clientes` (`USER appuser`), `api-pagos` (`USER node`), `api-facturas` (`USER appuser`), `api-transacciones` (`USER appuser`), `api-tarjetas` (`USER $APP_UID`), `db` (`USER mysql`) y `web` (`USER` no-root, a implementar en Fase 1).
3. **Límites Estrictos de CPU y Memoria (`deploy.resources.limits`):**
   - Definidos en [`docker-compose.yml`](../docker-compose.yml) para los 7 contenedores (`cpus: 0.25–0.5`, `memory: 128m–512m`) más `-Xmx256m` en la JVM de `api-facturas`, conteniendo cualquier intento de agotamiento de recursos (DoS) dentro del cgroup del contenedor.
4. **Imágenes Runtime Mínimas sin Compiladores (Multistage):**
   - Ausencia de compiladores (`gcc`, `javac`, `go`, `dotnet sdk`), cabeceras de desarrollo y código fuente en las imágenes finales.

### 5. Supply Chain (Labels OCI, SBOM CycloneDX y Firma de Imágenes)

- **Labels:** los 7 `Dockerfile` declaran `LABEL com.fintechnova.grupo=grupo16` (`C-28`).
- **SBOM CycloneDX (mejora M-01, `C-21`):** cada job `scan-images` genera `reports/sbom-<servicio>.cdx.json` con `trivy image --format cyclonedx` sobre la candidata, después del reporte y antes del gate, reutilizando la DB descargada por el mismo job. El job falla si el archivo falta, está vacío o no es CycloneDX. Diseño y criterios en `docs/MEJORAS.md` §2.
- **Firma de imágenes (mejora M-03):** solo diseño, sin implementación en esta entrega. Ver `docs/MEJORAS.md` §4 y `docs/adr/ADR-008.md`.

---

## Parte V: Configuración Operativa de Entornos y Variables

### 1. Entorno Staging — VM del Laboratorio `docker-alumnos01`

#### A. Relevamiento Previo en la Fase 0 (Validaciones en el Laboratorio)
Antes de activar el despliegue automático en la VM compartida `docker-alumnos01` o fijar versiones cerradas en los `Dockerfile`, la **Fase 0** verifica empíricamente y registra:

1. **Tabla de Relevamiento de Versiones de Runtime con Soporte Vigente:**
   Se relevan las fuentes oficiales y se completa la tabla de la **Sección I.4** bajo el criterio obligatorio de no elegir ninguna versión cuyo fin de soporte sea anterior a la fecha prevista de defensa del TP. La Fase 1 utiliza exclusivamente los valores confirmados en esa tabla.

2. **Matriz Completa de Conectividad Saliente desde `runner-without-dind`** *(verificada el 2026-11-07 con el job `diag-network`, commit `a8247d4`; un código HTTP distinto de `000`, incluso `401` o `404`, significa que el destino es alcanzable)*:
   El job de diagnóstico de la Fase 0 ejecuta pruebas de alcance hacia todos los destinos que el pipeline documentado necesita y completa la siguiente matriz con el resultado empírico (`OK` o `FALLO`). **Criterio de cierre obligatorio:** para cada destino que falle en la matriz, se registra una nota con su **impacto** y la **acción a tomar** (alternativa técnica verificable o consulta a la cátedra), sin inventar soluciones:

   | Destino / Endpoint | Protocolo / Puerto | Etapa / Job del Pipeline que lo Necesita | Propósito en el Pipeline | Resultado en Fase 0 (2026-11-07) | Nota de Impacto y Acción si Falla |
   |---|---|---|---|---|---|
   | **Docker Hub** (`registry-1.docker.io`, `auth.docker.io`) | HTTPS (`443`) | `build-images`, `promote-images`, `lint-code`, `lint-dockerfiles`, `secret-detection`, `sast-semgrep`, `sca-dependencies`, `iac-misconfig`, `scan-images` | Descarga de imágenes base/herramientas (incluidas `hadolint/hadolint` y `aquasec/trivy`) y push de imágenes promovidas a `docker.io/fededlv/<servicio>` | **OK** (`/v2/` → `401`, `/token` → `200`; además `docker pull alpine:3.24` OK) | Si falla: bloquea descarga de imágenes base y promoción a Docker Hub; registrar impacto y consultar a la cátedra. |
   | **GitHub Container Registry** (`ghcr.io`) | HTTPS (`443`) | `sca-dependencies`, `iac-misconfig`, `scan-images` | Repositorio alternativo de las bases y checks de Trivy | **OK** (`401`) | Si falla: se pierde ese respaldo; documentar impacto. |
   | **Microsoft Container Registry** (`mcr.microsoft.com`, `*.data.mcr.microsoft.com`) | HTTPS (`443`) | `lint-code`, `build-images` (`api-tarjetas`) | Descarga de las imágenes `dotnet/sdk` y `dotnet/aspnet` | **OK** (`mcr.microsoft.com/v2/` → `200`). La descarga de capas desde `*.data.mcr.microsoft.com` se confirma en el primer build de `api-tarjetas` (Etapa B) | Si falla: bloquea `api-tarjetas`; registrar impacto y consultar a la cátedra. |
   | **Google Mirror** (`mirror.gcr.io`) | HTTPS (`443`) | `iac-misconfig` | Repositorio por defecto del paquete de checks de `trivy config` | **OK** (`401`; `trivy config` obtuvo su paquete de checks) | Si falla: evaluar `--checks-bundle-repository` hacia `ghcr.io`; documentar impacto. |
   | **AWS Public ECR** (`public.ecr.aws`) | HTTPS (`443`) | `sca-dependencies`, `scan-images` | Descarga de las bases de Trivy (`public.ecr.aws/aquasecurity/trivy-db` y `trivy-java-db`) | **OK** (`401`; `trivy-db` y `trivy-java-db` descargadas desde ECR en `diag-trivy-registry`) | Si falla: evaluar repositorio alternativo de Trivy DB (`ghcr.io`) o consulta a la cátedra; documentar impacto. |
   | **Reglas de Semgrep** (`semgrep.dev`) | HTTPS (`443`) | `sast-semgrep` | Descarga de rulesets oficiales (`p/default`, `p/owasp-top-ten`, etc.) | **OK** (`200`) | Si falla: evaluar reglas embebidas en la imagen o en el repositorio y consultar a la cátedra; documentar impacto. |
   | **Maven Central** (`repo.maven.apache.org`) | HTTPS (`443`) | `lint-code`, `resolve-maven-deps`, `build-images` (`api-facturas`) | Descarga de dependencias Maven de Java / Spring Boot | **OK** (`200`) | Si falla: bloquea compilación de `api-facturas`; registrar impacto y consultar a la cátedra. |
   | **NuGet** (`api.nuget.org`) | HTTPS (`443`) | `lint-code`, `build-images` (`api-tarjetas`) | Restauración de paquetes NuGet de .NET | **OK** (`200`) | Si falla: bloquea compilación de `api-tarjetas`; registrar impacto y consultar a la cátedra. |
   | **npm Registry** (`registry.npmjs.org`) | HTTPS (`443`) | `lint-code`, `build-images` (`web`, `api-pagos`) | Descarga de paquetes npm de Node.js y React/Vite | **OK** (`200`) | Si falla: bloquea build de `web` y `api-pagos`; registrar impacto y consultar a la cátedra. |
   | **PyPI** (`pypi.org`, `files.pythonhosted.org`) | HTTPS (`443`) | `lint-code`, `build-images` (`api-clientes`) | Instalación de paquetes Python (`pip install` / `flake8`) | **OK** (`pypi.org` → `200`, `files.pythonhosted.org` → `404` en la raíz, alcanzable) | Si falla: bloquea `api-clientes` y `flake8`; registrar impacto y consultar a la cátedra. |
   | **Go Module Proxy** (`proxy.golang.org`, `sum.golang.org`) | HTTPS (`443`) | `lint-code`, `build-images` (`api-transacciones`) | Descarga y verificación de módulos Go (`go mod download`) | **OK** (`200` en ambos) | Si falla: bloquea compilación de `api-transacciones`; registrar impacto y consultar a la cátedra. |
   | **Repositorios OS Alpine / Debian** (`dl-cdn.alpinelinux.org`, `deb.debian.org`) | HTTPS/HTTP (`443`/`80`) | `build-images` (`api-transacciones`, `api-clientes`) | Instalación de `ca-certificates` (`apk add`) y parches de seguridad en imágenes | **OK** (Alpine HTTPS, Debian HTTPS y Debian HTTP → `200`) | Si falla: bloquea instalación de paquetes OS en `build-images`; registrar impacto y consultar a la cátedra. |
   | **Registry del Laboratorio** (`$CI_REGISTRY`: `registry-alumnos.labsis.frc.utn.edu.ar:8443`) | HTTPS (`8443`) | `build-images`, `scan-images`, `deploy-staging`, `promote-images` | Push/pull de imágenes candidatas `$CI_REGISTRY/<servicio>-$ALUMNO:<tag>` | **OK con `CA_CERTIFICATE`** (`/v2/` → `401`). **FALLO TLS con las CA del sistema:** el certificado es autofirmado (`CN=registry-alumnos.labsis.frc.utn.edu.ar`, vence 2033-06-05; `Verify return code: 18`). El daemon Docker del runner y el de la VM ya confían en él (push y login OK sin instalar nada) | Impacto: los clientes TLS que corren dentro del contenedor del job (Trivy, `curl`) fallan. Acción: concatenar `CA_CERTIFICATE` con el bundle del sistema y exportar `SSL_CERT_FILE` (ver punto 8). |
   | **VM de Staging** (`docker-alumnos01`) | HTTPS (`$WEB_HTTPS_PORT`) / SSH | `deploy-staging`, `verify-staging` | Despliegue en la VM compartida y live check de los 6 endpoints en Staging | **OK** (resuelve a `172.16.9.31`; TCP `22` `OPEN`; TCP `8416` `REFUSED`, alcanzable y sin servicio todavía) | Si falla desde `runner-without-dind`: ejecutar `verify-staging` en `ssh-docker-alumnos01` contra `localhost:$WEB_HTTPS_PORT`. |
   | **Instancia EC2 de Prueba en AWS (HTTPS)** | TCP `443` | `verify-production` | Verificación en vivo (`curl -k`) de los 6 endpoints publicados en producción | **OK de ruta** (TCP `443` `REFUSED`: el paquete llega a la EC2 y no hay servicio escuchando; no hay filtrado) | Si falla: registrar impacto sobre `verify-production` y consultar a la cátedra. |
   | **Instancia EC2 de Prueba en AWS (SSH)** | TCP `22` | `deploy-production` | Despliegue por SSH/SCP hacia la instancia EC2 del Sandbox de AWS Academy | **OK** (TCP `22` `OPEN` y handshake SSH con claves `ecdsa-sha2-nistp256` y `ssh-ed25519`) | **Puerta de decisión obligatoria:** ver punto 3 abajo. |

3. **Puerta de Decisión Explícita para SSH Saliente (Puerto 22) hacia AWS (`ADR-007`):**
   - La prueba de conectividad al puerto `22` saliente desde `runner-without-dind` hacia la EC2 de prueba en AWS opera como una **puerta de decisión formal**:
     - **Si el puerto 22 saliente funciona (`OK`):** se continúa con el diseño actual de `deploy-production` vía SSH directo desde el runner del laboratorio.
     - **Si el puerto 22 saliente falla (bloqueado por firewall universitario):** **NO se avanza a la Fase 4**. Se detiene esa vía, se consulta a la cátedra y se documentan como **alternativas a evaluar** (todas marcadas **`[VERIFICAR]`**, sin elegir ninguna de antemano):
       - **(a) AWS Systems Manager (SSM Session Manager / Run Command) por HTTPS (`443`):** `[VERIFICAR]` sujeto a que los permisos IAM del rol `LabRole` del Sandbox de AWS Academy permitan invocar SSM y a cómo pasar las credenciales temporales de sesión.
       - **(b) Runner propio registrado dentro de la instancia EC2:** `[VERIFICAR]` sujeto a que la instancia EC2 en AWS pueda alcanzar por red al servidor GitLab del LabSys y al procedimiento de registro en cada sesión de 2 horas.
       - **(c) La vía que indique expresamente la cátedra.**
     - La decisión final acordada con la cátedra se registra en [`docs/adr/ADR-007.md`](adr/ADR-007.md).
   - **Resultado (2026-11-07, job `diag-aws-gate`): `GATE PORT 22 = PASS`.** Se mantiene el despliegue por SSH directo y `ADR-007` pasa a `Aceptado`. La IP de salida del laboratorio hacia Internet es `200.10.191.20` (confirmada por `checkip.amazonaws.com` y `api.ipify.org`).
4. **Puerto disponible para el Grupo 16 en `docker-alumnos01`:** Al ser una única VM compartida por todos los grupos de la materia, el puerto `443` del host puede estar ocupado. Se verificará con `ss -tulpn` (o consulta a la cátedra) y se asignará un puerto exclusivo para el Grupo 16 en la variable con alcance `staging` **`WEB_HTTPS_PORT`** (por ejemplo `WEB_HTTPS_PORT=8416`, por Grupo 16). **Verificado el 2026-11-07:** los puertos `8416` a `8420` están libres (ni `ss` ni `docker ps` los muestran en uso); se asigna **`WEB_HTTPS_PORT=8416`**. Puertos ocupados por otros servicios: `22`, `3120`, `5052`, `6767`, `7777`, `8080`, `8090`, `8123`, `8444` y `9443`.
5. **Contexto de ejecución del runner:** Confirmar con `whoami`, `hostname`, `pwd` y `docker compose version` que el runner `ssh-docker-alumnos01` ejecuta comandos directamente dentro de `docker-alumnos01` y tiene permisos sobre `/home/<usuario>/devops/$CI_PROJECT_NAME` `[VERIFICAR ruta exacta habilitada]`. Confirmar además con la cátedra si los grupos comparten ese usuario del sistema `[VERIFICAR]`: en ese caso, `chmod 600` no aísla los `.env` entre grupos y se registra como riesgo aceptado en `SEGURIDAD.md` (`E-07`).
   **Verificado el 2026-11-07:** el runner ejecuta directamente en la VM como `deployer-dds` (`uid=1001`, grupo `docker`), con `HOME=/home/deployer-dds` escribible y el checkout en `~/builds/<runner>/0/gitlab/.../tp2026-grupo16`. Existe `/home/deployer-dds/devops` (propiedad de `deployer-dds`). Docker `29.0.2` y Docker Compose `v2.40.3`. Sigue pendiente confirmar con la cátedra si todos los grupos comparten el usuario `deployer-dds` `[VERIFICAR]`.
6. **Recursos disponibles en la VM:** Ejecutar `free -m` y `df -h` para verificar memoria y espacio en disco en la VM compartida.
   **Resultado del 2026-11-07:** 4 CPU y 15992 MB de RAM (11138 MB disponibles). **Bloqueante para la Fase 3:** el disco raíz `/dev/sda1` (48 GB, que también contiene `/var/lib/docker`) está al **100% de uso, con 72 MB libres**. Con ese espacio no entra el `docker compose pull` de las 7 imágenes. Al ser una VM compartida, el grupo no limpia imágenes ajenas. **Respuesta de la cátedra (2026-11-08):** `docker-alumnos01` es el servidor de despliegue, no un runner; los docentes lo revisan y el grupo puede desplegar igual (ver *Preguntas abiertas* §1.5).
7. **Prueba empírica de `docker push` con nombre plano y sufijo por grupo:** Validar `: "${CI_REGISTRY:?CI_REGISTRY no definido}"` y `: "${ALUMNO:?ALUMNO no definido}"`, autenticar en `$CI_REGISTRY` y ejecutar `docker push` de una imagen mínima (por ejemplo `alpine` retagueada como `$CI_REGISTRY/fase0-diag-grupo16:<tag>`) para confirmar empíricamente que el registry externo acepta nombres planos y que el sufijo `-grupo16` no colisiona. **Si falla con `denied` o `unauthorized`, detenerse y consultar a los docentes antes de seguir.**
   **Verificado el 2026-11-07:** el job `diag-registry-seed` publicó `$CI_REGISTRY/fase0-diag-grupo16:a8247d45` sin errores `denied` ni `unauthorized`, y `diag-trivy-registry` lo leyó desde el registry. El registry acepta nombres planos con sufijo de grupo. Nota: `$CI_COMMIT_SHORT_SHA` tiene 8 caracteres en este GitLab.
8. **Confirmación de `CA_CERTIFICATE` para TLS en Docker y Trivy:** Confirmar si hay que montar o instalar la variable de grupo `CA_CERTIFICATE` ("registry certificate") en los jobs de Docker y de Trivy para confiar en el TLS de `registry-alumnos.labsis.frc.utn.edu.ar:8443`, y probar `trivy image` con `TRIVY_USERNAME=$CI_REGISTRY_USER` y `TRIVY_PASSWORD=$CI_REGISTRY_PASSWORD` contra `$CI_REGISTRY/fase0-diag-grupo16:<tag>`.
   **Verificado el 2026-11-07:**
   - **Docker (runner `runner-without-dind` y VM `docker-alumnos01`): no hace falta `CA_CERTIFICATE`.** El daemon ya confía en el registry: `docker push` desde el runner y `docker login` desde la VM funcionaron sin instalar el certificado.
   - **Trivy (y cualquier cliente TLS dentro del contenedor del job): `CA_CERTIFICATE` es obligatorio.** `trivy image --image-src remote` falla con las CA del sistema y funciona al concatenar `CA_CERTIFICATE` con `/etc/ssl/certs/ca-certificates.crt` y exportar `SSL_CERT_FILE` con ese bundle. La autenticación con `TRIVY_USERNAME`/`TRIVY_PASSWORD` funcionó.
   - `CA_CERTIFICATE` llega a los jobs de ramas no protegidas, así que también está disponible en pipelines de Merge Request.

#### B. Aislamiento Estricto en la VM Compartida
Para convivir en `docker-alumnos01` sin colisionar con contenedores, redes, volúmenes ni puertos de otros grupos:
1. **Proyecto de Compose con namespace propio:** Todos los comandos se ejecutan con `COMPOSE_PROJECT_NAME=grupo16-staging`.
2. **Prohibición de `container_name` fijos:** En [`docker-compose.yml`](../docker-compose.yml) no se define `container_name:` en ningún servicio, permitiendo que Docker Compose prefije automáticamente cada contenedor como `grupo16-staging-<servicio>-1`.
3. **Red y Volumen con nombre parametrizado:** En [`docker-compose.yml`](../docker-compose.yml), la red `tp-network` y el volumen `db-data` utilizan `name: ${DOCKER_NETWORK:-grupo16-tp-network}` y `name: ${DB_VOLUME:-grupo16-db-data}`.
4. **Puerto de `web`, `REGISTRY_BASE`, `IMAGE_SUFFIX` e `IMAGE_TAG` parametrizados directamente en `docker-compose.yml` (sin archivo override):**
   En Docker Compose, la lista `ports:` de un archivo override **se concatena** con la del archivo base en lugar de reemplazarla. Por ello **no se usa `docker-compose.staging.yml`** y se parametriza directamente el [`docker-compose.yml`](../docker-compose.yml) único:
   - Puerto de `web`: `"${WEB_HTTPS_PORT:-443}:443"` (en producción toma `443` por defecto; en staging el `.env` generado define `WEB_HTTPS_PORT` con el puerto asignado en la Fase 0).
   - Referencia de imagen parametrizada según la Sección II.1 (`${REGISTRY_BASE:-docker.io/fededlv}/<servicio>${IMAGE_SUFFIX:-}:${IMAGE_TAG:?IMAGE_TAG no definido}`), sin default `:latest`.
5. **Labels en las Imágenes (`LABEL com.fintechnova.grupo=grupo16`) y Script de Limpieza (`scripts/cleanup-old-images.sh`):**
   Los labels declarados en `docker-compose.yml` se aplican únicamente a **contenedores**, no a **imágenes**, y `docker image prune` sin `-a` solo borra imágenes *dangling* sin poder conservar las últimas `N` versiones. Por lo tanto:
   - Se declara `LABEL com.fintechnova.grupo=grupo16` directamente en los **7 `Dockerfile`**.
   - La limpieza post-deploy ejecuta `scripts/cleanup-old-images.sh`, que lista exclusivamente las imágenes del grupo filtrando por `--filter "label=com.fintechnova.grupo=grupo16"`, las ordena por fecha de creación por servicio y elimina todas excepto las últimas `N` versiones (configurable, por defecto `N=3`), sin tocar jamás imágenes de otros equipos.

#### C. Jobs `deploy-staging` y `verify-staging`
- **`deploy-staging`:**
  - **Dónde corre:** Runner `ssh-docker-alumnos01`.
  - **Configuración GitLab:** `environment: { name: staging, url: https://docker-alumnos01:$WEB_HTTPS_PORT }`, `resource_group: staging`.
  - **Reglas de disparo:** Automático en commits a `main`, a `develop` y en tags `v*`; nunca en Merge Requests. En `develop`, el pipeline termina en `verify-staging` y `dast-staging`: `promote-images` y los jobs de producción solo corren en `main` y en tags `v*`.
  - **Credenciales (`E-07`):** El job define `DOCKER_CONFIG: /tmp/docker-config-$CI_JOB_ID`, para que la sesión del registry sea exclusiva del job. La ruta es fija porque `after_script` corre en otro shell y no conserva variables creadas durante `script`.
  - **Corte vertical (Etapa Incremental A de `docs/PLAN.md`):** Mientras solo exista la imagen de `web`, el job ejecuta `docker compose pull web` y `docker compose up -d --no-deps web`. El stack completo se habilita en la Etapa B (`E-08`): desde entonces el job despliega los 7 servicios sin `--no-deps`.
  - **Pasos de ejecución:**
    1. Ejecutar validación temprana fail-fast (`: "${CI_REGISTRY:?CI_REGISTRY no definido}"`, `: "${ALUMNO:?ALUMNO no definido}"`, `: "${CI_COMMIT_SHORT_SHA:?CI_COMMIT_SHORT_SHA no definido}"`), crear el directorio de trabajo `/home/<user>/devops/tp2026-grupo16` y copiar `docker-compose.yml` y `scripts/cleanup-old-images.sh`.
    2. Generar `.env` (`REGISTRY_BASE=$CI_REGISTRY`, `IMAGE_SUFFIX=-$ALUMNO` —que resuelve a `-grupo16`—, `IMAGE_TAG=$CI_COMMIT_SHORT_SHA`, `WEB_HTTPS_PORT=$WEB_HTTPS_PORT`, `COMPOSE_PROJECT_NAME=grupo16-staging`, `DOCKER_NETWORK=grupo16-tp-network`, `DB_VOLUME=grupo16-db-data`) y `envs/*.env` usando las variables de alcance `staging`, aplicando `chmod 600`.
    3. Configurar `CA_CERTIFICATE` si se determinó necesario en la Fase 0 y autenticar contra el registry externo del laboratorio: `echo "$CI_REGISTRY_PASSWORD" | docker login "$CI_REGISTRY" -u "$CI_REGISTRY_USER" --password-stdin`.
    4. Ejecutar `docker compose pull` y `docker compose up -d --remove-orphans --wait --wait-timeout 300`. Con `--wait`, el job falla si algún servicio no queda `healthy` dentro del plazo (`api-facturas` tarda unos 100 s; Compose `v2.40.3` en `docker-alumnos01`). Ante ese fallo, el job muestra `docker compose ps -a` pero no los logs de los contenedores, porque pueden incluir datos de conexión.
    5. Ejecutar `docker logout "$CI_REGISTRY"` inmediatamente.
    6. Ejecutar `./scripts/cleanup-old-images.sh 3` para conservar las últimas 3 versiones de cada imagen del grupo filtrando por `label=com.fintechnova.grupo=grupo16`.
    7. En `after_script`: eliminar `$DOCKER_CONFIG` y borrar archivos temporales del workspace del runner. Así, la credencial no queda en la VM aunque falle un paso anterior y no llegue a ejecutarse el `docker logout` del paso 5.
- **`verify-staging`:**
  - **Quién lo ejecuta y alcance de entorno:** Job dependiente (`needs: [deploy-staging]`). Como `WEB_HTTPS_PORT` tiene alcance `staging`, se configura con `environment: { name: staging, action: verify }` *(soporte verificado el 2026-11-07: GitLab `19.3.6` acepta `action: verify` y el job recibe `CI_ENVIRONMENT_NAME=staging` y `CI_ENVIRONMENT_ACTION=verify`)*. Que las variables con alcance `staging` lleguen al job se confirma en la Etapa A sobre `develop`. **Confirmado el 2026-11-10:** en el pipeline de `develop` (commit `80d7d1a`), `verify-staging` recibió `WEB_HTTPS_PORT` y respondió `/ -> 200`. **Corrección del 2026-11-09 (primer pipeline de la Etapa A en `develop`):** el plan alternativo de exportar `WEB_HTTPS_PORT` desde `deploy-staging` en un artifact `dotenv` no es viable, porque el runner `ssh-docker-alumnos01` (executor SSH) no tiene el binario `gitlab-runner` en la VM y deshabilita los artifacts (`Missing gitlab-runner. Artifacts downloading is disabled.`). Si la variable no llegara a `verify-staging`, la alternativa es quitarle el alcance `staging` a `WEB_HTTPS_PORT`, que no es un secreto. En ese mismo pipeline, `deploy-staging` sí recibió todas sus variables con alcance `staging` (`WEB_HTTPS_PORT`, `DB_USER`, `DB_PASSWORD`, `MYSQL_ROOT_PASSWORD`).
  - **Qué verifica:** Ejecuta `curl -k --fail --silent --show-error --retry 10 --retry-delay 6 --retry-all-errors` contra `/` y contra los 5 endpoints que consultan MariaDB (`/api/clientes`, `/api/pagos`, `/api/facturas`, `/api/transacciones`, `/api/tarjetas`; *verificado el 2026-11-09 en la Tarea 1.5: coinciden con los 5 bloques `location` de `web/nginx/nginx.conf`, que reescriben a `/clientes`, `/pagos`, `/facturas`, `/transacciones` y `/tarjetas`, rutas implementadas en cada API, y los 6 endpoints respondieron `200` con el stack completo levantado por Compose*).
  - **Efecto de bloqueo:** Si cualquiera de los 6 endpoints no devuelve HTTP `200`, `verify-staging` falla y **bloquea la ejecución de `promote-images`**.

#### D. Troubleshooting Específico de Staging
| Síntoma en `deploy-staging` / `verify-staging` / `build-images` | Causa Probable | Acción de Resolución |
|---|---|---|
| `error parsing reference: "/..." is not a valid repository/tag` | Una variable que integra el nombre de la imagen (`CI_REGISTRY`, `REGISTRY_BASE` o `ALUMNO`) llegó vacía al armar la referencia (por ejemplo, al intentar usar una variable predefinida de registry integrado inexistente). | Asegurar que `ALUMNO: grupo16` esté definida en `variables:` global de `.gitlab-ci.yml`, verificar que `CI_REGISTRY` llegue desde el grupo de GitLab, configurar `REGISTRY_BASE=$CI_REGISTRY` e `IMAGE_SUFFIX=-$ALUMNO` en el `.env` de staging e incluir las validaciones fail-fast `: "${CI_REGISTRY:?CI_REGISTRY no definido}"` y `: "${ALUMNO:?ALUMNO no definido}"` al inicio del job. |
| `Bind for 0.0.0.0:8416 failed: port is already allocated` | Otro grupo o proceso ocupó ese puerto en `docker-alumnos01`. | Actualizar la variable `WEB_HTTPS_PORT` (alcance `staging`) en GitLab UI a un puerto libre verificado con `ss -tulpn` y re-ejecutar el job. |
| `manifest unknown` al hacer `docker compose pull` | Falló el push previo en `build-images` o hay discrepancia en el nombre armado con `REGISTRY_BASE`, el `<servicio>`, `IMAGE_SUFFIX` e `IMAGE_TAG`. | Verificar que `REGISTRY_BASE` (`$CI_REGISTRY`), `IMAGE_SUFFIX` (`-grupo16`) e `IMAGE_TAG` (`$CI_COMMIT_SHORT_SHA`) en el `.env` de staging coincidan exactamente con `$CI_REGISTRY/<servicio>-$ALUMNO:$CI_COMMIT_SHORT_SHA` publicado por `build-images` en el mismo commit. |
| `no space left on device` en `docker-alumnos01` | Disco lleno en la VM compartida por acumulación de capas de todos los grupos. | Ejecutar limpieza filtrada de contenedores/imágenes detenidos o dar aviso a la cátedra para mantenimiento de la VM. |
| `Access denied for user` en las APIs al consultar MariaDB | El volumen `grupo16-db-data` ya existía con una contraseña anterior distinta a la variable actual. | Si se rotó `DB_PASSWORD` en staging, ejecutar por única vez `docker compose down -v` para re-ejecutar `init-scripts/` con la nueva credencial. |
| `db` queda `unhealthy` con `Access denied for user 'mysql'@'localhost' (using password: NO)` en el log y el volumen sin bases `db_*` *(observado el 2026-11-11 en el primer deploy completo, pipeline de `develop` `6c4cdd8`)* | La primera inicialización se cortó: el entrypoint de MariaDB espera al servidor temporal con un loop fijo de 30 intentos (~48 s) y en la VM compartida no alcanzó (`Unable to start server.`, exit 1). Al reiniciar, como `mysql/` ya existía, el entrypoint salteó la inicialización: sin `init-scripts/` ni usuario del healthcheck (`.my-healthcheck.cnf`). | `db/Dockerfile` sube el loop a 180 intentos y el build falla si el patrón upstream cambia (reproducido en local con `--cpus 0.1`: la imagen sin el ajuste falla a los 88 s; con el ajuste, el servidor responde a los 91 s). Si un volumen ya quedó a medias, borrarlo una vez (`docker compose down` + `docker volume rm grupo16-db-data`) antes de redesplegar. |

---

### 2. Entorno Production — AWS EC2 en el Sandbox de AWS Academy

#### A. Preparación Única y Preservación de la Línea Base "Antes" (Fase 0 y Fase 4)
1. **Cuenta y Repositorios en Docker Hub:**
   - Utilizar la cuenta **`fededlV`** (namespace de imágenes: `docker.io/fededlv`), correspondiente a la **cuenta personal de un integrante del equipo** utilizada para alojar las imágenes de release del grupo en el contexto académico. Se registra explícitamente en `ADR-002` y `SEGURIDAD.md` que los tokens del pipeline (`DOCKERHUB_TOKEN_RW` y `DOCKERHUB_TOKEN_RO`) dependen de esa cuenta personal como decisión consciente para el trabajo práctico.
   - El plan gratuito de Docker Hub permite **1 solo repositorio privado** `[VERIFICAR límites vigentes del plan Personal de Docker Hub]`. Dado que se despliegan **7 imágenes** (`fededlv/web`, `fededlv/db`, `fededlv/api-clientes`, `fededlv/api-pagos`, `fededlv/api-facturas`, `fededlv/api-transacciones`, `fededlv/api-tarjetas`), los repositorios son **públicos**.
   - **Registro como Riesgo Aceptado en `SEGURIDAD.md`:** Al ser repositorios públicos en Docker Hub, cualquier tercero puede descargar las imágenes y ver los binarios compilados o los scripts SQL de estructura inicial. Esto es seguro y aceptable porque: (a) no existen secretos, `.env` ni claves privadas dentro de ninguna capa de las imágenes (validado con Gitleaks e inspección de `docker history`), (b) el certificado TLS se genera en memoria en runtime al iniciar `web`, y (c) para subir imágenes se requiere `DOCKERHUB_TOKEN_RW`.
2. **Preservación de las Imágenes de la Parte 1 en Docker Hub y Política de Tags en `promote-images`:**
   - **Tarea obligatoria de la Fase 0 antes de la primera ejecución de `promote-images` (a cargo de un integrante del equipo):**
     1. **Relevar qué tags existen hoy** en los 7 repositorios de `docker.io/fededlv/<servicio>` (`[VERIFICAR]` en Docker Hub; no asumir cuáles son).
     2. **Registrar el digest inmutable (`sha256:...`)** de cada una de las 7 imágenes de la Parte 1 en un archivo versionado del repositorio: **[`docs/evidencia/parte1-digests.md`](evidencia/parte1-digests.md)**.
     3. **Re-etiquetar y publicar esas 7 imágenes con el tag inmutable `parte1`** (`docker.io/fededlv/<servicio>:parte1`), de modo que la medición oficial de la **Fase 5** escanee `fededlv/<servicio>:parte1` (o los digests registrados en `docs/evidencia/parte1-digests.md`) contra las imágenes de la Parte 2 el mismo día y con la misma base de vulnerabilidades de Trivy.
   - **Separación de tags entre la Parte 1 y la Parte 2 (decisión del equipo, 2026-11-07):** No se modifican los tags existentes de la Parte 1 en ninguna cuenta. Las imágenes de la Parte 2 se almacenan en `docker.io/fededlv/<servicio>` con sus propios tags, y `:parte1` se conserva como línea base "Antes". Como `:parte1` no contiene los mismos binarios desplegados en la entrega de la Parte 1, esa limitación se declara en `SEGURIDAD.md` (detalle en [`docs/evidencia/parte1-digests.md`](evidencia/parte1-digests.md)).
   - **Eliminación de `:latest` en `promote-images`:** El job `promote-images` **no publica el tag `:latest`**. Publica únicamente `docker.io/fededlv/<servicio>:$CI_COMMIT_SHORT_SHA` y, cuando el pipeline corre por un tag protegido `v*`, también `docker.io/fededlv/<servicio>:$CI_COMMIT_TAG`. **Justificación:** [`docker-compose.yml`](../docker-compose.yml) exige un tag explícito (`${IMAGE_TAG:?IMAGE_TAG no definido}`), por lo que `:latest` no aporta ningún valor operativo, es un tag mutable y su publicación en `main` sobrescribiría la imagen previa en Docker Hub.
3. **Creación de Personal Access Tokens (PAT) en Docker Hub (`fededlV`):**
   - En Docker Hub → **Account Settings → Personal access tokens → Generate new token** (con fecha de expiración posterior al cierre de la materia, ej. `2026-12-31`):
     - **`DOCKERHUB_TOKEN_RW`:** Permisos **Read & Write** (usado exclusivamente por el job `promote-images` en GitLab para publicar releases aprobados).
     - **`DOCKERHUB_TOKEN_RO`:** Permisos **Read-only** (usado en `build-images` para evitar rate-limits y en la instancia EC2 durante `deploy-production` para hacer `docker compose pull` con mínimo privilegio).
4. **Protección de Ramas y Tags en GitLab LabSys:**
   - En **Settings → Repository → Protected branches**: confirmar que `main` está protegida.
   - En **Settings → Repository → Protected tags**: agregar el comodín `v*` como protegido (solo Maintainers pueden crear tags de release).
5. **Creación del Access Token para el Script de Sesión:**
   - En **Settings → Access tokens → Add new token**: crear `aws-session-updater` con rol `Maintainer` y scope `api` `[VERIFICAR si el GitLab del LabSys habilita Project Access Tokens para alumnos; si está deshabilitado a nivel proyecto, generar un Personal Access Token en el perfil del integrante con scope api]`. Guardar el token localmente en una variable de entorno fuera del repositorio (`GITLAB_API_TOKEN`).

#### B. Runbook Operativo de Sesión en AWS Academy Sandbox (Duración objetivo: < 8 minutos)
Dado que el Sandbox de AWS Academy **destruye la instancia y rota todas las credenciales en cada sesión de 2 horas**, cada vez que el equipo inicia una sesión para desplegar en producción o realizar la Sprint Demo ejecuta este runbook:

| Paso | Qué se hace | Dónde / Quién lo ejecuta | Cómo se verifica |
|---|---|---|---|
| **1. Iniciar Sandbox y descargar llave** | Iniciar el laboratorio en AWS Academy, esperar el indicador en verde, anotar la hora de expiración (2h) y descargar la nueva llave privada `vockey.pem` (`labsuser.pem`). | Consola de AWS Academy (Integrante) | El archivo `.pem` se descargó localmente. |
| **2. Crear el Security Group `tp-devops-https`** | Crear el SG en la VPC por defecto con 2 reglas de entrada:<br>• **TCP 443 (HTTPS):** Origen `0.0.0.0/0`.<br>• **TCP 22 (SSH):** Origen `<IP_SALIDA_LAB>/32` obtenida en Fase 0 (o `0.0.0.0/0` documentado como riesgo aceptado si el lab rota su IP de salida).<br>• **Puerto 80:** **Sin regla (CERRADO).** | Consola AWS EC2 → Security Groups o AWS CLI (Integrante) | En la pestaña *Inbound rules* solo figuran los puertos `443` y `22`. |
| **3. Lanzar la instancia EC2** | Lanzar instancia `tp-devops-2026-ec2`:<br>• **AMI:** Amazon Linux 2023 (o Ubuntu 24.04 LTS `[VERIFICAR]`).<br>• **Tipo:** `t3.medium` (2 vCPU, 4 GB RAM) `[VERIFICAR tipos habilitados en el sandbox]`.<br>• **Key pair:** `vockey`.<br>• **Security Group:** `tp-devops-https`. | Consola AWS EC2 → Launch instance (Integrante) | Estado de la instancia `Running` y `2/2 checks passed`; copiar la nueva **Public IPv4 address**. |
| **4. Actualizar variables de sesión en GitLab** | Ejecutar desde la terminal local el script versionado:<br>`./scripts/actualizar-variables-sesion.sh <NUEVA_EC2_IP> <RUTA_VOCKEY_PEM>`<br>que invoca la API REST de GitLab sobre `/api/v4/projects/:id/variables/:key`: incluye `filter[environment_scope]=production` en cada `PUT`, si la variable aún no existe (`HTTP 404`) la crea automáticamente con `POST`, y envía `SSH_PRIVATE_KEY` con `variable_type=file`. | Terminal local del integrante (`scripts/actualizar-variables-sesion.sh`) | El script imprime `HTTP 200 OK` (o `201 Created`) para ambas variables con alcance `production` y verifica que `EC2_IP` coincida con la IP pasada. |
| **5. Disparar el despliegue a Producción** | En el último pipeline de `main` (que estará en estado esperado `blocked` tras completar `promote-images`), hacer clic en el botón **Play (▶)** del job manual `deploy-production` (o pushear un tag `git tag v1.0.0 && git push origin v1.0.0` para disparo automático). | GitLab UI → Build → Pipelines (Integrante) | `deploy-production` y `verify-production` finalizan en verde. |
| **6. Capturar evidencia y actualizar `AWS_EC2.md`** | Tomar en esa misma sesión las capturas del pipeline en verde, de la consola EC2 y del navegador accediendo a `https://<EC2_IP>`, y actualizar los metadatos de sesión en [`AWS_EC2.md`](../AWS_EC2.md). | Navegador + Repositorio (Integrante) | Todas las capturas muestran la misma IP pública y fecha de sesión. |

> *Nota sobre el job opcional `provision-ec2` con AWS CLI:* Fuera del camino mínimo: ver `docs/MEJORAS.md`.

#### C. Detalle Técnico de los Jobs `promote-images`, `deploy-production` y `verify-production`
*(Sujeto a que la puerta de decisión de conectividad SSH al puerto 22 en la Fase 0 resulte `OK`; si fallara, no se avanza a la Fase 4 sin antes resolver la vía con la cátedra y documentarla en `ADR-007`).*

- **`promote-images` (`parallel: matrix` x7):**
  - Configurado con `needs: [verify-staging, dast-staging]` (solo corre en `main` y tags `v*` si Staging pasó el live check y el baseline de ZAP no tuvo reglas `FAIL`; decisión `D-02` de `docs/MEJORAS.md`).
  - Ejecuta al inicio validación temprana fail-fast (`: "${CI_REGISTRY:?CI_REGISTRY no definido}"`, `: "${ALUMNO:?ALUMNO no definido}"`), configura `CA_CERTIFICATE` si se determinó en Fase 0 y autentica en `$CI_REGISTRY` y en Docker Hub (`DOCKERHUB_USER=fededlv` + `DOCKERHUB_TOKEN_RW` con `--password-stdin`).
  - Descarga `$CI_REGISTRY/<servicio>-$ALUMNO:$CI_COMMIT_SHORT_SHA`, la re-etiqueta sin sufijo y **publica únicamente `docker.io/fededlv/<servicio>:$CI_COMMIT_SHORT_SHA` y, en tags `v*`, también `docker.io/fededlv/<servicio>:$CI_COMMIT_TAG` (sin publicar `:latest`)**, hace `docker push`, ejecuta `docker logout` y limpia las imágenes locales en `after_script`.
  - **Sin sobrescritura (`E-06`):** Si `docker.io/fededlv/<servicio>:$CI_COMMIT_SHORT_SHA` ya existe, no se vuelve a publicar. En un pipeline de tag solo se agrega `:$CI_COMMIT_TAG` a la imagen ya validada. Se comprueba en Fase 4 que el digest de `:<sha>` no cambie. *(Implementado en la Tarea 4.1: la existencia de `:<sha>` en Docker Hub se consulta con `docker buildx imagetools inspect`, y solo `not found` habilita el push; cualquier otro error corta el job. El tag `:$CI_COMMIT_TAG` se crea del lado del registry con `docker buildx imagetools create --prefer-index=false` a partir del digest de `:<sha>`, y el job falla si ambos digests no coinciden. Verificado en local el 2026-11-13: sin `--prefer-index=false`, buildx envuelve la imagen en un index nuevo y el tag queda con otro digest.)*
- **`deploy-production`:**
  - **Configuración GitLab:** Extiende `.deploy-template`; `environment: { name: production, url: https://$EC2_IP }`; `resource_group: production`.
  - **Reglas de disparo y estado `blocked` esperado:** `when: manual` en `main` con `allow_failure: false`; automático en tags protegidos `v*`; requiere `needs: [promote-images]`. Dado que un job manual con `allow_failure: false` detiene el avance de los jobs aguas abajo (`verify-production`), **los pipelines de la rama `main` quedan en estado `blocked` (esperando acción manual) una vez superada la promoción desde Staging hasta que se ejecute el deploy a producción; ese estado es el comportamiento esperado y correcto, no un error**.
  - **Secuencia paso a paso:**
    1. **Fail-Fast de Variables:** Verifica que `EC2_IP`, `SSH_PRIVATE_KEY`, `DOCKERHUB_USER`, `DOCKERHUB_TOKEN_RO`, `MYSQL_ROOT_PASSWORD`, `DB_USER`, `DB_PASSWORD` y `CI_COMMIT_SHORT_SHA` estén definidas.
    2. **Preparación de SSH y Host Key:** Crea `~/.ssh/id_ec2.pem` desde la variable tipo `File` (`tr -d '\r' < "$SSH_PRIVATE_KEY" > ~/.ssh/id_ec2.pem && chmod 600 ~/.ssh/id_ec2.pem`). Como la EC2 es nueva en cada sesión de 2 horas, su host key cambia siempre: el job ejecuta `ssh-keyscan -H -T 10 "$EC2_IP" >> ~/.ssh/known_hosts` (modelo *Trust On First Use* acotado al inicio del job; documentado como riesgo aceptado del sandbox en `SEGURIDAD.md` y `ADR-006`).
    3. **Preflight de Conectividad SSH:** Ejecuta `ssh -i ~/.ssh/id_ec2.pem -o ConnectTimeout=10 ec2-user@"$EC2_IP" "echo SSH_OK"`. Si da timeout, aborta inmediatamente con mensaje accionable:
       `"ERROR: No se pudo conectar por SSH a $EC2_IP:22. Verificá que la sesión del Sandbox de AWS esté activa, que el Security Group permita el puerto 22 y que hayas ejecutado ./scripts/actualizar-variables-sesion.sh"`.
    4. **Provisionamiento Idempotente de la EC2:**
       En **Amazon Linux 2023** (AMI utilizada en la Parte 1 y documentada en [`AWS_EC2.md`](../AWS_EC2.md)), el paquete `docker` se instala desde los repositorios oficiales con `sudo dnf install -y docker`, mientras que el plugin `docker-compose` v2 se instala descargando el binario oficial de la arquitectura (`uname -m`) en `/usr/local/lib/docker/cli-plugins/docker-compose` con verificación de ejecución (`docker compose version`) `[VERIFICAR si se mantiene AL2023 o se prefiere Ubuntu 24.04 LTS donde apt instala docker.io y docker-compose-v2 directamente]`.
    5. **Generación y envío de `.env` y `docker-compose.yml`:**
       Genera `.env` con `REGISTRY_BASE=docker.io/fededlv`, `IMAGE_SUFFIX=` (vacío, sin sufijo en producción) e `IMAGE_TAG=$CI_COMMIT_SHORT_SHA` (`WEB_HTTPS_PORT` toma por defecto `443` en `docker-compose.yml`), más los 6 archivos `envs/*.env` con las credenciales del alcance `production`. Los transfiere por `scp` a `~/tp-grupo16/` y aplica `chmod 600 ~/tp-grupo16/.env ~/tp-grupo16/envs/*.env`.
    6. **Login a Docker Hub por `stdin`, Pull, Up y Logout:**
       La variable `$DOCKERHUB_TOKEN_RO` vive en el runner, no en la EC2; se inyecta por `stdin` a través del canal SSH. El `logout` se ejecuta aunque falle `pull` o `up`, y el job conserva el código de salida del despliegue (`E-07`):
       ```bash
       echo "$DOCKERHUB_TOKEN_RO" | ssh -i ~/.ssh/id_ec2.pem ec2-user@"$EC2_IP" \
         "sudo docker login -u '$DOCKERHUB_USER' --password-stdin"
       ssh -i ~/.ssh/id_ec2.pem ec2-user@"$EC2_IP" \
         "cd ~/tp-grupo16 && sudo docker compose pull && sudo docker compose up -d --remove-orphans; rc=\$?; sudo docker logout; exit \$rc"
       ```
    7. **Limpieza garantizada (`after_script`):** Intenta un `sudo docker logout` remoto por si se cortó la conexión SSH antes del paso 6, sin afectar el resultado del job. Después elimina `~/.ssh/id_ec2.pem`, `~/.ssh/known_hosts`, `.env` y `envs/` del workspace del runner.
  - **Implementación (Tarea 4.3, 2026-11-14):** lo que corre en la EC2 vive en scripts versionados que el job ejecuta por SSH: [`scripts/production/provision-ec2.sh`](../scripts/production/provision-ec2.sh) (paso 4; Docker con `dnf` y el plugin Compose `v2.40.3`, la misma versión que `docker-alumnos01`, verificado contra el SHA-256 publicado), [`scripts/production/deploy-remote.sh`](../scripts/production/deploy-remote.sh) (paso 6) y [`scripts/production/cleanup-remote.sh`](../scripts/production/cleanup-remote.sh) (paso 7). Diferencias con la secuencia anterior: (a) `docker login` usa un `DOCKER_CONFIG` propio del job (`/tmp/docker-config-$CI_JOB_ID`, modo `700`) en lugar de `/root/.docker/config.json`; el token llega por el `stdin` de una única sesión SSH que hace login, `pull`, `up` y, con un `trap`, `logout` y borrado del directorio aunque falle cualquier paso, conservando el código de salida del despliegue. El `after_script` repite la limpieza e informa cuántas credenciales quedan en `/root/.docker/config.json` (sin mostrar el contenido). (b) `up` usa `--wait --wait-timeout 300`, como `deploy-staging`. (c) Los archivos se copian con `scp` nombrándolos uno por uno, no con `scp -r`. (d) Los jobs no extienden un `.deploy-template` (no existe en `.gitlab-ci.yml`); usan los stages `production` y `verify-production`, después de `promote`. Prueba local del paso 6 con stubs de `sudo` y `docker`: [`scripts/tests/deploy-remote.test.sh`](../scripts/tests/deploy-remote.test.sh).
- **`verify-production`:**
  - **0. Alcance de variables por entorno:** Como `EC2_IP` tiene alcance `production`, se configura con `environment: { name: production, action: verify }` *(soporte verificado el 2026-11-07 en GitLab `19.3.6`, ver Parte V.1.C)* (o, si las variables con alcance `production` no llegaran al job, `deploy-production` exporta `EC2_IP` en un artifact `dotenv` consumido por `verify-production`).
  - **1. Verificación positiva por HTTPS (`:443`) con reintentos:**
    Consulta con `curl -k --fail --silent --show-error --retry 10 --retry-delay 6 --retry-all-errors` la portada `https://$EC2_IP/` y los 5 endpoints que leen de las tablas de MariaDB (`/api/clientes`, `/api/pagos`, `/api/facturas`, `/api/transacciones`, `/api/tarjetas`; *verificado el 2026-11-09 en la Tarea 1.5: coinciden con los 5 bloques `location` de `web/nginx/nginx.conf`, que reescriben a `/clientes`, `/pagos`, `/facturas`, `/transacciones` y `/tarjetas`, rutas implementadas en cada API, y los 6 endpoints respondieron `200` con el stack completo levantado por Compose*), guardando las respuestas en un artifact `reports/verify-production.log`.
  - **2. Prueba negativa obligatoria del Puerto 80:**
    Ejecuta `if curl --connect-timeout 5 --max-time 8 -sI "http://$EC2_IP:80/"; then exit 1; else echo "OK: Puerto 80 cerrado correctamente"; fi`. Si el puerto 80 respondiera, el pipeline falla.

#### D. Procedimiento de Rollback Real desde GitLab Environments
Gracias a que se declara `environment: production` (y `staging`) y a que las imágenes en `docker.io/fededlv/<servicio>:$CI_COMMIT_SHORT_SHA` son inmutables y permanecen publicadas en Docker Hub:
1. En GitLab LabSys, ir a **Operate → Environments → production**.
2. Se visualiza el historial cronológico de todos los despliegues realizados, cada uno asociado a su commit (`SHA`).
3. En la fila del despliegue anterior al que se desea volver, hacer clic en el botón **Rollback environment (🔄 Re-deploy to environment)**.
4. GitLab relanza el job `deploy-production` de ese commit histórico: el job usa **su propio `$CI_COMMIT_SHORT_SHA`** (por lo que descarga de Docker Hub la versión anterior exacta de las 7 imágenes), pero lee el valor **actual** de las variables de CI/CD de proyecto (`EC2_IP` y `SSH_PRIVATE_KEY` de la sesión vigente).
5. El stack vuelve a la versión estable previa con los `healthcheck` de los 7 servicios dentro del job. *(Corrección del 2026-11-18 con el dato de la Tarea 4.4: el job de Rollback `112706` duró 114 s, unos 2 minutos, y no menos de 1 minuto como se estimaba. Tampoco dispara `verify-production`: GitLab solo vuelve a ejecutar `deploy-production`; ver `docs/evidencia/fase0-bitacora.md` §41).*

#### E. Troubleshooting Específico de Producción (AWS Sandbox)
| Síntoma en Producción | Causa Probable | Acción de Resolución |
|---|---|---|
| Fallo en el preflight SSH (`Connection timed out` al puerto 22) | La sesión de 2h del Sandbox expiró, `EC2_IP` quedó con la IP de la sesión anterior o el SG bloquea la IP del runner. | Verificar que la instancia esté `Running`, correr `./scripts/actualizar-variables-sesion.sh` y confirmar la regla del puerto 22 en el Security Group. |
| `Load key "...": invalid format` o `Permissions 0644 are too open` | La variable `SSH_PRIVATE_KEY` se cargó con saltos de línea Windows (`CRLF`) o incompleta. | El script limpia `\r` con `tr -d '\r'` y aplica `chmod 600`; verificar que el archivo `.pem` incluya las líneas `BEGIN` y `END`. |
| `toomanyrequests: You have reached your pull rate limit` | Límite de descargas anónimas de Docker Hub excedido. | Confirmar que el paso `docker login` con `DOCKERHUB_TOKEN_RO` se haya ejecutado antes del `docker compose pull`. |
| Un contenedor se reinicia con `Exit Code 137` (`OOMKilled`) | El servicio superó su límite de RAM en `docker-compose.yml` (ej. `api-facturas` o `api-tarjetas`). | Revisar `docker stats` y `docker inspect <contenedor>`; verificar que `api-facturas` mantenga `-Xmx256m` dentro de sus `512m` asignados. |

---

### 3. Tabla Maestra de Variables de GitLab CI/CD

> [!IMPORTANT]
> **Reglas de GitLab para Variables:**
> - **Longitud mínima para `Masked`:** GitLab exige al menos **8 caracteres** sin espacios ni saltos de línea `[VERIFICAR reglas exactas de la versión de GitLab del LabSys]`. Por eso, el usuario de base de datos se define con 8+ caracteres (ej. `fintech_app` en lugar de `appuser` que tenía 7) o se deja sin `Masked` por ser un identificador y no una contraseña.
> - **Claves privadas multilínea:** No pueden marcarse como `Masked` en GitLab; por eso `SSH_PRIVATE_KEY` se configura como tipo **`File`** y **`Protected`**.
> - **Alcance por Entorno (*Environment Scope*):** Las variables con alcance `staging` o `production` (`WEB_HTTPS_PORT`, `EC2_IP`) solo llegan a los jobs que declaran ese entorno. Por ello `verify-staging` y `verify-production` declaran `environment: { name: <env>, action: verify }`, soportado por GitLab `19.3.6` (verificado el 2026-11-07), o reciben el valor por artifact `dotenv` (solo desde jobs del runner `runner-without-dind`: el runner SSH de staging no maneja artifacts, ver Parte V.1.C). Las variables `Protected` no llegan a ramas sin proteger: en `test/fase0-diagnostico` (sin proteger) `DB_USER`, `DB_PASSWORD` y `MYSQL_ROOT_PASSWORD` figuraron `unset`, como corresponde. **Verificado el 2026-11-07:** el GitLab del LabSys habilita Environment Scope en las variables del proyecto, por lo que se usan los mismos nombres (`DB_USER`, `DB_PASSWORD`, `MYSQL_ROOT_PASSWORD`) con alcance `staging` o `production` y se descarta el uso de prefijos `STAGING_*`/`PROD_*` (ver [`docs/evidencia/fase0-bitacora.md`](evidencia/fase0-bitacora.md))..
> - **Variables protegidas en pipelines de Merge Request:** Las variables marcadas como `Protected` (`DOCKERHUB_TOKEN_RO`) no se exponen en pipelines de MR originados desde ramas no protegidas; `build-images` comprueba si la variable está definida antes de ejecutar `docker login` y, si está vacía, continúa con pull anónimo informándolo en el log.

#### A. Variables Definidas en la UI del Proyecto (GitLab Settings → CI/CD → Variables)

| Clave (Key) | Tipo | Protegida (`Protected`) | Enmascarada (`Masked`) | Alcance (`Environment scope`) | Quién la usa (Jobs) | Cuándo se actualiza |
|---|---|:---:|:---:|---|---|---|
| `DOCKERHUB_USER` | Variable | Sí | No | `*` (Todos) | `build-images` (condicional), `promote-images`, `deploy-production` | **Una sola vez** (valor: `fededlv`). |
| `DOCKERHUB_TOKEN_RW` | Variable | **Sí** | **Sí** | `*` | Solo `promote-images` | **Una sola vez** (PAT de Docker Hub con permisos Read & Write). |
| `DOCKERHUB_TOKEN_RO` | Variable | **Sí** | **Sí** | `*` | `build-images` (login condicional si está definida; pull anónimo en MR), `deploy-production` (pull en EC2) | **Una sola vez** (PAT de Docker Hub con permisos Read-Only). |
| `WEB_HTTPS_PORT` | Variable | Sí | No | `staging` | `deploy-staging`, `verify-staging`, `dast-staging` (con `environment: { name: staging, action: verify }`; el `dotenv` no es viable desde el runner SSH) | **Una sola vez** tras verificar el puerto libre en `docker-alumnos01` (ej. `8416`; en producción toma el default `443` del compose). |
| `EC2_IP` | Variable | **Sí** | No | `production` | `deploy-production`, `verify-production` (con `environment: { name: production, action: verify }` o `dotenv`) | **En cada sesión de 2 horas de AWS** (vía `scripts/actualizar-variables-sesion.sh` con `filter[environment_scope]=production` y fallback a `POST`). |
| `SSH_PRIVATE_KEY` | **File** | **Sí** | No *(multilínea)* | `production` | `deploy-production` | **En cada sesión de 2 horas de AWS** (vía `scripts/actualizar-variables-sesion.sh` con `filter[environment_scope]=production`, fallback a `POST` y `variable_type=file`). |
| `MYSQL_ROOT_PASSWORD` | Variable | **Sí** | **Sí** (>= 8 chars) | `staging` *(valor A)*<br>`production` *(valor B)* | `deploy-staging`, `deploy-production` | **Una sola vez** (valores independientes por entorno; rotar si hay incidente). |
| `DB_USER` | Variable | Sí | Sí *(si >= 8 chars, ej. `fintech_app`)* | `staging` *(valor A)*<br>`production` *(valor B)* | `deploy-staging`, `deploy-production` | **Una sola vez**. |
| `DB_PASSWORD` | Variable | **Sí** | **Sí** (>= 8 chars) | `staging` *(valor A)*<br>`production` *(valor B)* | `deploy-staging`, `deploy-production` | **Una sola vez** (valores independientes por entorno; rotar si hay incidente). |

#### B. Variables Propias Definidas en `.gitlab-ci.yml` y en el `.env` Generado (No en la UI)

| Variable | Dónde se define | Valor en Staging / Candidatas | Valor en Production / Release | Propósito |
|---|---|---|---|---|
| `ALUMNO` | `variables:` global en `.gitlab-ci.yml` | `grupo16` | `grupo16` *(no se usa en el nombre de imagen de Docker Hub)* | Identificador obligatorio de grupo en el registry compartido del laboratorio (`$CI_REGISTRY/<servicio>-$ALUMNO:<tag>`). |
| `REGISTRY_BASE` | `.env` generado por el job de deploy (y default en `docker-compose.yml`) | `$CI_REGISTRY` (`registry-alumnos.labsis.frc.utn.edu.ar:8443`) | `docker.io/fededlv` | Prefijo del registry en `${REGISTRY_BASE:-docker.io/fededlv}/<servicio>${IMAGE_SUFFIX:-}:${IMAGE_TAG:?IMAGE_TAG no definido}`. |
| `IMAGE_SUFFIX` | `.env` generado por el job de deploy (y default en `docker-compose.yml`) | `-grupo16` (`-$ALUMNO`) | *(vacío)* | Sufijo del nombre de imagen: `-grupo16` en el laboratorio y vacío en Docker Hub. |

*(Nota sobre las variables del Registry del Laboratorio: El registry de la cátedra es externo y el proyecto no tiene habilitado el Container Registry integrado de GitLab. Por ello, **`CI_REGISTRY` (`registry-alumnos.labsis.frc.utn.edu.ar:8443`), `CI_REGISTRY_USER`, `CI_REGISTRY_PASSWORD` y `CA_CERTIFICATE`** ("registry certificate"), junto con `DOCKER_DRIVER`, `DOCKER_TLS_CERTDIR`, `SERVER_USR` y `SERVER_INSTANCE`, **ya vienen definidas manualmente por la cátedra a nivel grupo** ("Desarrollo y Operaciones DevOps"): no se crean a nivel proyecto ni las inyecta automáticamente GitLab. Asimismo, la variable predefinida `CI_REGISTRY_IMAGE` **no existe en este entorno** y no debe definirse ni habilitarse).*

---

### 4. Architecture Decision Records (`docs/adr/`)

Las decisiones arquitectónicas se encuentran desglosadas en archivos individuales dentro de [`docs/adr/`](adr/):
- **[`ADR-001.md`](adr/ADR-001.md):** Uso de dos entornos (`staging` en `docker-alumnos01` y `production` en AWS EC2) y encuadre frente a Alta Disponibilidad.
- **[`ADR-002.md`](adr/ADR-002.md):** Arquitectura de dos registries, cuenta académica de release (`fededlV`), preservación de línea base (`:parte1` y digests, sin `:latest` en `promote-images`) y esquema de nombres de imágenes.
- **[`ADR-003.md`](adr/ADR-003.md):** Política de seguridad escalonada (separación lógica reporte/gate en un solo job `scan-images`, `--ignore-unfixed` vs `.trivyignore.yaml` con vencimiento).
- **[`ADR-004.md`](adr/ADR-004.md):** Adopción de contexto de build por servicio (`<servicio>/`) frente a contexto en la raíz del monorepo.
- **[`ADR-005.md`](adr/ADR-005.md):** Versionado con tag único (`$CI_COMMIT_SHORT_SHA`) para los 7 microservicios y estrategia de release atómico (sin `:latest`).
- **[`ADR-006.md`](adr/ADR-006.md):** Estrategia de verificación de Host Key SSH (`ssh-keyscan` TOFU por job) y automatización de variables en el entorno efímero de AWS Academy Sandbox.
- **[`ADR-007.md`](adr/ADR-007.md):** Puerta de decisión para el despliegue hacia AWS EC2 ante posible bloqueo de conectividad SSH saliente (puerto 22) en Fase 0 (`Estado: Aceptado`).
- **[`ADR-008.md`](adr/ADR-008.md):** Firma criptográfica de imágenes con Cosign en `promote-images` y verificación previa al despliegue en `deploy-production` (`Estado: Propuesto`, mejora opcional `M-03` de [`docs/MEJORAS.md`](MEJORAS.md)).

---

## Parte VI: Negocio, Riesgos y Estrategia para la Sprint Demo

### 1. Respuestas Ejecutivas a las 4 Preguntas de "Para pensar / responder" (Enfoque CTO)

#### Pregunta 1: *¿Qué ventajas concretas obtiene FinTech Nova al pasar de un `deploy.sh` ejecutado a mano a un pipeline de GitLab? Respondan como si se lo explicaran al CTO.*
- **Eliminación del factor "máquina del desarrollador" y reducción del riesgo operativo:** Con `deploy.sh`, publicar una versión dependía de que un integrante construyera 7 imágenes manualmente en su computadora, tuviera los archivos `.env` locales actualizados y corriera un script sin validaciones previas. Si cometía un error o subía código vulnerable, impactaba directo en producción.
- **Controles de seguridad obligatorios antes de llegar al cliente (*Shift-Left*):** Hoy ningún cambio llega a producción sin pasar automáticamente por detección de secretos, análisis estático de código en las 6 tecnologías del stack, auditoría de configuración, escaneo de vulnerabilidades en las imágenes y una prueba real en un entorno de pre-producción (`staging`).
- **Trazabilidad total y capacidad de vuelta atrás (Rollback) en unos 2 minutos:** Cada despliegue queda vinculado a un identificador único de versión (`SHA` del commit) en el panel de entornos de GitLab. Si un cambio presenta un problema de negocio en producción, cualquier miembro autorizado revierte a la versión anterior probada con un clic, sin depender de quién esté conectado ni de reconstruir nada.

#### Pregunta 2: *Si el escaneo de imágenes encuentra una vulnerabilidad crítica en una imagen base oficial que todavía no tiene parche, ¿qué decisión toman y por qué?*
- **Paso 1 — Primero reducir la superficie antes de aceptar el riesgo:** Antes de asumir que no hay solución, evaluamos cambiar la imagen base por una variante minimalista (como Alpine o imágenes solo-runtime sin herramientas de compilación) y actualizar los entornos de ejecución en EOL a versiones vigentes con soporte verificadas en la Fase 0. **Resultado medido el 2026-11-16** (Trivy `0.75.0`, misma DB para ambas versiones, [`docs/evidencia/fase5-antes-despues/`](evidencia/fase5-antes-despues/README.md)): al actualizar las bases y pasar a imágenes solo-runtime, las vulnerabilidades `CRITICAL` de las 7 imágenes bajaron de 28 a 0, el total de hallazgos de 2116 a 656, y las `CRITICAL` + `HIGH` con parche de 339 a 14. Esas 14 son las de `krb5-libs` en `db`, con excepción temporal documentada en `SEGURIDAD.md` §5.1.
- **Paso 2 — Si el CVE persiste sin parche oficial (`unfixed`) en una librería base (por ejemplo `glibc`, `openssl` o `zlib`), no frenamos el negocio pero tampoco lo ignoramos a ciegas:**
  Bloquear el pipeline cuando el fabricante del sistema operativo aún no publicó el arreglo paralizaría todas las entregas de producto (incluso parches urgentes de nuestro propio código) sin que el equipo tenga un parche para aplicar.
- **Paso 3 — Mitigación con controles compensatorios verificables y seguimiento activo:**
  Permitimos el avance verificando que ese componente está protegido por múltiples capas en nuestra arquitectura: las APIs y la base de datos no tienen ningún puerto abierto a Internet (solo hablan dentro de la red privada interna), corren con usuarios sin privilegios (`no-root`), tienen límites estrictos de memoria y CPU para contener cualquier fallo, y el hallazgo queda registrado en el reporte de auditoría de cada sprint hasta que el proveedor publique el parche.

#### Pregunta 3: *¿Qué parte del pipeline les ahorra más tiempo gracias a la ejecución en paralelo?*
- **La ejecución simultánea de los controles estáticos y la construcción/escaneo matricial de los 7 servicios:**
  1. Los 7 controles estáticos (linters, detección de secretos, SAST, dependencias e infraestructura) corren **al mismo tiempo entre sí**, y la compilación comienza solo cuando todos terminaron en verde, para no gastar recursos ni publicar imágenes de un cambio rechazado.
  2. A su vez, la construcción (`build-images`), el escaneo con Trivy (`scan-images`) y la promoción a Docker Hub (`promote-images`) de los 7 microservicios (Java, .NET, Go, Python, Node, Web y MariaDB) corren en paralelo. Pasar de construir y escanear 7 servicios en serie a hacerlo en paralelo reduce el tiempo de espera del equipo de **36 min 26 s a 9 min 35 s** (un 74 % menos, medido el 2026-11-16 en GitLab sobre las etapas de controles, build y escaneo: pipeline 16966 en serie contra pipeline 16974 con DAG, [`docs/evidencia/fase5-dag-vs-serie/`](evidencia/fase5-dag-vs-serie/README.md)), acelerando el tiempo de respuesta ante incidentes.

#### Pregunta 4: *Si la aplicación estuviera caída una hora, ¿qué impacto tendría para el negocio? ¿Qué parte de su solución reduce ese riesgo y qué les faltaría para reducirlo más?*
- **Impacto de negocio de 1 hora de caída en FinTech Nova (Supuesto hipotético de negocio):**
  En una fintech que procesa pagos, transferencias, emisión de facturas y operaciones con tarjetas:
  - *Impacto financiero directo (modelo hipotético):* Como **supuesto hipotético de negocio** (no un dato medido) para ilustrar órdenes de magnitud ante el directorio: asumiendo un volumen conservador de 3.000 operaciones por hora con un ticket promedio de USD 50 (USD 150.000 procesados/hora) y una comisión neta del 1,5%, una hora de caída representaría **USD 2.250 de pérdida directa estimada en comisiones**, sin contar recargos por incumplimiento de SLA frente a comercios.
  - *Impacto reputacional y regulatorio:* En servicios financieros, que un cliente no pueda pagar o ver su tarjeta genera abandono inmediato hacia la competencia y posibles requerimientos de auditoría regulatoria.
- **Qué parte de nuestra solución actual reduce este riesgo:**
  1. **Prevención antes del despliegue:** El entorno de **Staging** y los **Live Checks automáticos** en el pipeline impiden que una versión rota reemplace a la versión en producción.
  2. **Recuperación automática de procesos y aislamiento de recursos:** Todos los contenedores tienen `restart: always`, `healthchecks` activos y límites de memoria/CPU (`deploy.resources.limits`), evitando que un pico de consumo en el servicio de Facturas agote la memoria del servidor y deje fuera de servicio al módulo de Pagos.
  3. **Tolerancia a fallos de proveedores externos (*Graceful Degradation*):** Si el proveedor externo de cotización de divisas o el de geolocalización de IP se cae o tarda más de 5 segundos, Pagos y Transacciones registran la operación igualmente sin interrumpir la venta.
  4. **Rollback rápido:** Si un despliegue degrada el servicio, volvemos a la imagen anterior desde GitLab en unos 2 minutos (114 s medidos en la Tarea 4.4).
- **Diagnóstico honesto — Qué nos falta para una arquitectura de Alta Disponibilidad real:**
  1. **Eliminar el Punto Único de Falla (SPOF) del servidor y de la base de datos:** Hoy los 7 contenedores corren en **una única instancia EC2** y comparten **un único contenedor de MariaDB**. Si esa máquina virtual sufre un fallo físico en AWS, toda la aplicación cae. Para mitigarlo necesitamos al menos 2 instancias EC2 en distintas Zonas de Disponibilidad detrás de un Application Load Balancer (ALB) y migrar la base de datos a **Amazon RDS Multi-AZ**.
  2. **Backups automatizados y persistencia fuera del entorno efímero:** Hoy los datos viven en un volumen local de la EC2 (sin backups automáticos a S3) y, por las reglas del Sandbox académico, se destruyen cada 2 horas. En producción real son indispensables snapshots automáticos y pruebas periódicas de restauración (RPO/RTO).
  3. **Despliegue sin corte (*Blue/Green* o *Rolling Update*):** Hoy `docker compose up -d` recrea los contenedores en el mismo host generando unos segundos de reconexión.

---

### 2. Estructura y Guion de la Sprint Demo (Máximo 10 Minutos — 4 Integrantes)

> [!IMPORTANT]
> **Reglas de oro de la exposición:**
> - **Duración objetivo:** **8 minutos 30 segundos** (dejando 1m 30s de margen de seguridad antes del límite estricto de 10 minutos).
> - **Cero teoría, cero flags de comandos, cero versiones de paquetes, cero jerga informal.** Se expone ante el CTO de *FinTech Nova*.

| Bloque y Orador | Tiempo | Contenido Clave a Presentar (Foco en Valor e Impacto) | Material en Pantalla |
|---|---:|---|---|
| **1. Valor de Negocio, Evolución desde Parte 1 y Arquitectura de Entrega**<br>*(Integrante 1)* | `0:00 – 2:10`<br>(2m 10s) | • Qué se logró en este sprint: paso de un despliegue manual desde la máquina de un desarrollador a un circuito automatizado que valida, asegura, prueba en un entorno previo de Staging y promueve la misma imagen verificada a Producción en AWS.<br>• Deudas de la Parte 1 saldadas: todos los servicios corren ahora sin privilegios de administrador, con controles de salud en todos los módulos y sin manejo manual de archivos de credenciales. | Diagrama de Arquitectura y Promoción (Staging → Production) en `README.md`. |
| **2. Seguridad Integrada en el Pipeline y Reducción de Riesgos**<br>*(Integrante 2)* | `2:10 – 4:25`<br>(2m 15s) | • Presentar en una frase cada control: detección de secretos en el historial, análisis de código fuente en las 6 tecnologías del stack, auditoría de configuración y escaneo de vulnerabilidades en las imágenes antes de publicarlas.<br>• **Dato concreto del equipo:** mostrar la tabla comparativa *Antes vs. Después* (completada: `CRITICAL` 28 → 0, `CRITICAL` + `HIGH` con parche 339 → 14, total 2116 → 656; ver [`DEMO_CTO.md`](../DEMO_CTO.md)) obtenida al actualizar los entornos de ejecución vencidos y cómo se gestionan las vulnerabilidades sin parche mediante excepciones con fecha de vencimiento y aislamiento de red.<br>• Mostrar la evidencia de cómo el pipeline bloqueó en rojo un intento de subir una configuración insegura. | Vista del Pipeline DAG en GitLab + Tabla Antes/Después y captura del bloqueo en rojo en `SEGURIDAD.md`. |
| **3. Disponibilidad, Costo de Caída y Un Único Error Interesante**<br>*(Integrante 3)* | `4:25 – 6:35`<br>(2m 10s) | • Impacto de 1 hora de caída en FinTech Nova (bajo el supuesto hipotético de negocio de pérdida por transacciones no procesadas y reputación), cómo se mitiga hoy (aislamiento de memoria por servicio, degradación elegante ante caída de servicios externos de cotización/geolocalización, chequeos de salud y rollback en 1 clic) y qué falta para alta disponibilidad real (base de datos administrada Multi-AZ y múltiples servidores).<br>• **El único error interesante del sprint:** contar en 45 segundos el problema real más valioso (completado: el pipeline en rojo sin cambios de código por un CVE nuevo con parche, `SEGURIDAD.md` §5.3; ver [`DEMO_CTO.md`](../DEMO_CTO.md)) y su impacto. | Panel de Environments en GitLab (botón de Rollback) + Aplicación funcionando en vivo por HTTPS. |
| **4. Demostración del Circuito y Cierre Ejecutivo**<br>*(Integrante 4)* | `6:35 – 8:30`<br>(1m 55s) | • Como un pipeline completo no entra en 2 minutos, mostrar **la última ejecución completa ya terminada** (junto con los reportes de auditoría descargables) y, como mucho, **relanzar en vivo únicamente el job `verify-production`** verificando automáticamente los 6 módulos en producción y confirmando que el puerto inseguro 80 está cerrado.<br>• Cierre de 20 segundos resumiendo el estado listo para escalar. | Pipeline completo finalizado + relanzamiento en vivo de `verify-production` en verde + Artifacts descargables en GitLab. |

#### Plan B de Contingencia para el Día de la Demo
Si el día de la presentación el Sandbox de AWS Academy tuviera una caída de plataforma o de red externa:
1. No se improvisa ni se pierde tiempo intentando levantar AWS en vivo.
2. Se muestra el **entorno de Staging (`docker-alumnos01`) funcionando en vivo** dentro de la red del laboratorio, junto con la **última ejecución exitosa completa del pipeline en GitLab** y las **capturas de pantalla tomadas en una misma sesión de AWS** ya embebidas en el [`README.md`](../README.md) y [`AWS_EC2.md`](../AWS_EC2.md).

---

## Preguntas abiertas

Esta sección consolida las contradicciones detectadas entre los documentos fuente `v2.3`, los puntos necesarios no definidos en las fuentes y los ítems cuyo encuadre entre camino mínimo u opcional requiere confirmación:

### 1. Contradicciones entre documentos o con el estado actual del repositorio
1. **Tabla de versiones de runtime en Parte V.1.A.1 vs. regla de `C-35` (Parte I.2, I.4 y Plan Fase 0/1):**
   - `C-35` establece que *"ningún número de versión objetivo se asume sin verificación previa"* y que todo valor debe marcarse como `[VERIFICAR]` hasta completar la Fase 0. En la Parte V.1.A.1 de `ANALISIS_Y_ESPECIFICACION_PARTE2.md` figuraban escritas versiones tentativas (`node:24-alpine`, `nginx:1.30-alpine`, `golang:1.27-alpine`, `alpine:3.24`, `.NET 10 LTS`), mientras que I.4 mantenía `[VERIFICAR]` e incluía `python:3.11-slim`, `eclipse-temurin:21-jre` y `mariadb:11.8.9-ubi9`. **Resuelta el 2026-11-07:** Se verificaron las versiones oficiales y los entornos locales. Todas las versiones ratificadas tienen fecha de fin de soporte (EOL) posterior a la fecha de defensa del TP (20/11/2026). En particular, se constató que `.NET 8` vence el 10/11/2026 (haciendo obligatoria la migración a `.NET 10 LTS`), mientras que `python:3.11-slim` (soporte hasta 10/2027), `eclipse-temurin:21-jre` (soporte LTS > 2029) y `mariadb:11.8.9-ubi9` son vigentes. No obstante, por reducción de CVEs y tamaño se adoptan `python:3.12-slim` (ver §3.2) y `eclipse-temurin:21-jre-alpine` (ver §3.1); los valores definitivos son los de la tabla oficial de la Sección I.4, cerrando los estados `[VERIFICAR]` de la Fase 0.
2. **Estado del relevamiento de tags y digests de la Parte 1 (`C-36`):**
   - `ANALISIS_Y_ESPECIFICACION_PARTE2.md` (Parte V.2.A.2) y `PLAN_IMPLEMENTACION_PARTE2.md` (Fase 0, tarea 2) listaban como pendiente relevar tags en Docker Hub y crear `docs/evidencia/parte1-digests.md`. **Resuelta el 2026-11-07:** Los 7 tags `:parte1` existen en la cuenta `docker.io/fededlv` y sus digests coinciden punto por punto con [`docs/evidencia/parte1-digests.md`](evidencia/parte1-digests.md). El equipo resolvió utilizar formalmente `fededlv/<servicio>:parte1` como la Línea Base "Antes" para la medición comparativa de la Fase 5, preservando las imágenes originales de la Parte 1 sin alteraciones para evitar confusiones de multi-cuentas.
3. **Desfase del `.gitlab-ci.yml` de diagnóstico presente en el repositorio frente a `v2.3` (`C-32`, `C-34`, `C-37`):**
   - El archivo [`.gitlab-ci.yml`](../.gitlab-ci.yml) previo en la rama `test/fase0-diagnostico` (v2.1) utilizaba indebidamente `$CI_REGISTRY_IMAGE` (prohibido por `C-32`), no aplicaba el sufijo plano `$CI_REGISTRY/<servicio>-$ALUMNO:<tag>` (`C-34`) y no utilizaba la configuración probada de la cátedra. **Resuelta el 2026-11-07:** Se descarta el pipeline previo desactualizado y se adopta [`gitlab-ci-ejemplo.yml`](../gitlab-ci-ejemplo.yml) como **plantilla estructural** (no como archivo canónico copiable tal cual) para definir `.gitlab-ci.yml`. Se reutiliza de ella la configuración del laboratorio: `ALUMNO: grupo16`, variables `$CI_REGISTRY`, runners `runner-without-dind` y `ssh-docker-alumnos01`, login por `--password-stdin` y deploy en la VM. **No se reutilizan** sus apartamientos de las reglas del proyecto: `allow_failure: true` en build y scan (regla 1 de `CLAUDE.md`), tags `:latest` y `aquasec/trivy:latest` (reglas 7 y 8, `C-24`, `C-35`) y la ausencia de `docker logout` en `after_script` (regla 3). A partir de esta base corregida se extenderá el pipeline a los 7 servicios y a los controles estáticos de seguridad de forma incremental, empezando por el pipeline de diagnóstico de la Fase 0 (tarea 0.6 de `docs/PLAN.md`).
4. **Mención de `SBOM` en el diagrama DAG de la Parte III.2 vs. alcance del camino mínimo (`C-21`):**
   - En `ANALISIS_Y_ESPECIFICACION_PARTE2.md` Parte III.2, el nodo `SCAN` mencionaba `Artifacts JSON/Table/SBOM`, mientras que la Parte VII y `C-21` lo excluían del camino mínimo. **Resuelta el 2026-11-07:** Decisión técnica de **excluir SBOM de la etapa inicial** del camino mínimo obligatorio (`C-21`). El `Enunciado-TP-Parte-2.md` no lo exige como requisito evaluable y su inclusión temprana agregaría sobrecarga y posibles puntos de falla innecesarios. El análisis de vulnerabilidades en dependencias y capas queda cubierto de forma nativa y robusta por `trivy image` y `trivy fs` (SCA). La generación de SBOM (CycloneDX / SPDX) queda registrada como mejora opcional en `docs/MEJORAS.md` para ser abordada solo si se dispone de tiempo tras completar las Fases 1 a 4.
5. **Disco lleno en la VM compartida `docker-alumnos01` (Parte V.1.A.6, `C-28`):**
   - El job `diag-staging-vm` (2026-11-07) informó que `/dev/sda1` (48 GB, que también contiene `/var/lib/docker`) está al 100% de uso con 72 MB libres. `deploy-staging` necesita descargar las 7 imágenes, así que fallaría por falta de espacio. La VM es compartida y las imágenes que ocupan el disco no son del Grupo 16, por lo que el grupo no ejecuta `docker system prune` ni borra imágenes ajenas. **Resuelta el 2026-11-08:** la cátedra respondió que `docker-alumnos01` es el servidor donde se despliega (no un runner), que lo revisan y que el grupo puede desplegar igual. Deja de bloquear el plan, pero la medición del 100% se tomó justamente en ese servidor (el runner `ssh-docker-alumnos01` ejecuta en la propia VM, cuyo `hostname` coincide con `docker-alumnos01`), así que el espacio sigue siendo un riesgo para `docker compose pull`. Medidas: (1) volver a medir con `df -h` en la VM antes de la Etapa A; (2) `deploy-staging` comprueba el espacio libre antes del `pull` y falla con un mensaje claro si no alcanza; (3) el grupo sigue sin borrar recursos ajenos. **Nueva medición del 2026-11-09 (antes de la Etapa A):** al reejecutar `diag-staging-vm`, `/dev/sda1` tiene 79 GB (antes 48 GB), con 46 GB usados y 30 GB libres (61%). La cátedra amplió el disco. `deploy-staging` incluye el chequeo de la medida (2), con un mínimo de 2048 MB libres. **Observado el 2026-11-10:** el daemon usa `userns-remap` y su `DockerRootDir` (`/var/lib/docker/231072.231072`) no es legible por `deployer-dds`, así que el chequeo mide `$HOME`, que está en el mismo `/dev/sda1` (30194 MB libres).

### 2. Definiciones técnicas necesarias no especificadas en los documentos v2.3
1. **Versiones fijas exactas de las imágenes de herramientas de CI/CD (`[VERIFICAR]`):**
   - La especificación exige no usar `:latest` y fijar versiones en `aquasec/trivy:<ver>`, `semgrep/semgrep:<ver>`, `hadolint/hadolint:<ver>`, `zricethezav/gitleaks:<ver>` y la imagen de `yamllint` (Parte II.3 y IV.1). **Resuelta el 2026-11-07:** Se definieron y verificaron en el entorno local las siguientes versiones fijas exactas:
     - `aquasec/trivy:0.75.0` (Trivy 0.75.0, probada y operativa en el laboratorio).
     - `hadolint/hadolint:v2.15.1` (Haskell Dockerfile Linter 2.15.1). *Corrección 2026-11-12:* ese tag es una imagen `scratch` sin `/bin/sh` (`docker run --entrypoint /bin/sh` falla con `stat /bin/sh: no such file or directory`), así que no sirve como imagen de un job de GitLab. El job `lint-dockerfiles` usa `hadolint/hadolint:v2.15.1-alpine`, la variante Alpine de la misma versión (`hadolint --version` → `2.15.1`). Para correr Hadolint en local sigue sirviendo el tag sin sufijo.
     - `zricethezav/gitleaks:v8.30.1` (Gitleaks 8.30.1).
     - `semgrep/semgrep:1.100.0` (Semgrep estable para SAST con reglas `p/default` y `p/owasp-top-ten`).
     - `pipelinecomponents/yamllint:0.35.0` (incluye yamllint 1.37.1, verificado con `yamllint --version` el 2026-11-07). *Corrección 2026-11-07:* el tag `cytopia/yamllint:1.35.1` registrado inicialmente no existe en Docker Hub (`docker manifest inspect` falla; ese repositorio solo publica `1`, `1.26` y `latest`).
2. **Comandos exactos de `healthcheck` para los 7 servicios (seguridad y resiliencia):**
   - Para no engordar las imágenes finales de producción ni añadir dependencias vulnerables, se utilizan las herramientas y comandos nativos ya presentes en cada imagen base. **Resuelta el 2026-11-07:**
     - **`web` (`nginx:1.30-alpine`):** `wget --no-check-certificate --quiet --spider https://127.0.0.1:443/ || exit 1` (usa Busybox `wget` nativo de Alpine y comprueba el handshake TLS y servicio estático).
     - **`api-clientes` (`python:3.12-slim`):** `python -c "import urllib.request; urllib.request.urlopen('http://localhost:8080/')" || exit 1` (usa la stdlib de Python).
     - **`api-pagos` (`node:24-alpine`):** `wget -q -O /dev/null http://127.0.0.1:8080/ || exit 1` (consulta el endpoint `GET /` implementado en `server.js`).
     - **`api-transacciones` (`alpine:3.24`):** `wget --quiet --spider http://127.0.0.1:8080/ || exit 1` (consulta `GET /` implementado en `main.go`).
     - **`api-facturas` (`eclipse-temurin:21-jre-alpine`):** `wget -q -O /dev/null http://127.0.0.1:8080/facturas || exit 1` (usa el `wget` de BusyBox incluido en la base Alpine). *Ajuste del 2026-11-09 (Tarea 1.5):* con el límite de `0.5` CPU, Spring Boot tarda unos 95 s en arrancar, por lo que este servicio usa `start_period: 120s` (el resto usa entre 10 s y 60 s). El `start_period` no demora el estado `healthy`: los fallos dentro de ese período no cuentan.
     - **`api-tarjetas` (`mcr.microsoft.com/dotnet/aspnet:10.0`):** `bash -c 'exec 3<>/dev/tcp/127.0.0.1/8080 && echo -e "GET / HTTP/1.1\r\nHost: 127.0.0.1\r\nConnection: close\r\n\r\n" >&3 && cat <&3 | grep -q "200 OK"' || exit 1` (comprueba respuesta HTTP 200 en `GET /` vía `/dev/tcp` nativo de Bash sin requerir instalación de paquetes `curl` o `wget` en la imagen slim de ASP.NET).
     - **`db` (`mariadb:11.8.9-ubi9`):** `/usr/local/bin/healthcheck.sh --connect --innodb_initialized` (script oficial provisto en la imagen MariaDB UBI9; verifica conexión e inicialización de InnoDB).
3. **Topología e imágenes del job `lint-code` para las 6 tecnologías del stack:**
   - La especificación indicaba auditar los 6 lenguajes con cache. **Resuelta el 2026-11-07:** Para evitar una imagen monolítica pesada de CI propensa a conflictos entre compiladores, se adopta la topología de **6 jobs paralelos independientes** (o jobs bajo una matriz), cada uno ejecutando con su imagen oficial de runtime:
     - `lint-python`: `python:3.12-slim` (`flake8`) sobre `api-clientes/`.
     - `lint-node-pagos`: `node:24-alpine` (`npm ci` y `npx eslint .`) sobre `api-pagos/`.
     - `lint-vite-web`: `node:24-alpine` (`npm ci`, `npx eslint .` y `npm run build`) sobre `web/`.
     - `lint-java`: `maven:3.9-eclipse-temurin-21` (`mvn -B test-compile`) sobre `api-facturas/`.
     - `lint-go`: `golang:1.27-alpine` (`gofmt -l .` y `go vet ./...`) sobre `api-transacciones/`.
     - `lint-dotnet`: `mcr.microsoft.com/dotnet/sdk:10.0` (mismo SDK que el build de `api-tarjetas`; `dotnet format --verify-no-changes` y `dotnet build -warnaserror`) sobre `api-tarjetas/`.
     Esto garantiza ejecución concurrente ultra rápida, aislamiento total de fallos y cero interferencia entre librerías.
4. **Configuración de ESLint en `web` y `api-pagos`:**
   - **Resuelta el 2026-11-07:** Se confirma la incorporación de `eslint` como dependencia de desarrollo (`devDependencies`) en `web/package.json` y `api-pagos/package.json`, junto con sus respectivos archivos de configuración y scripts `"lint": "eslint ."`. En la construcción de imágenes de producción, `npm ci --omit=dev` y el multistage build garantizan que ESLint quede estrictamente fuera del runtime final.
5. **Rama de integración protegida para probar el despliegue antes de `main` (`E-08`):**
   - **Resuelta el 2026-11-07:** La rama `develop` ya está creada, sincronizada con el repositorio remoto (`origin/develop`) y activa en el workspace. Ha sido configurada como rama protegida en GitLab, permitiendo la inyección de variables protegidas (`Protected`) para el despliegue automático en el entorno Staging (`docker-alumnos01`).
6. **Estrategia de remediación para `db` (tag de MariaDB) y `api-facturas` (versión de Spring Boot) ante el pre-scan de la Etapa B (resuelta para ambos):**
   - El pre-scan local del 2026-11-10 (`aquasec/trivy:0.75.0`, `--severity CRITICAL,HIGH --ignore-unfixed --ignorefile .trivyignore.yaml --exit-code 1`, versionado en [`docs/evidencia/etapa-b-prescan/README.md`](evidencia/etapa-b-prescan/README.md)) reveló que 5 de las 6 imágenes restantes de la Etapa B no superan el gate estricto de seguridad. Dos servicios plantean decisiones técnicas y arquitectónicas de versionado marcadas con `[VERIFICAR]`:
     - **`db` (`mariadb:11.8.9-ubi9`):** Presenta 2 hallazgos CRITICAL y 69 HIGH en paquetes del SO base UBI9 (`ca-certificates`, `curl-minimal`) y binarios compilados con Go stdlib `1.24.6`. **Resuelta el 2026-11-10 (Tarea 2.4.5):** No hay tag más nuevo al que subir: `11.8.9` es el último parche de la serie 11.8 LTS. Los 45 hallazgos de paquetes RPM eran de un digest viejo de la base que estaba en la caché local cuando se hizo el pre-scan. El digest actual de `mariadb:11.8.9-ubi9` (creado el 2026-11-05) ya no los trae, y el pipeline construye con `docker build --pull`. Los 26 restantes (1 CRITICAL) son de `/usr/local/bin/gosu` 1.19, compilado con Go `1.24.6`, y aparecen igual en la variante `11.8.9-noble`, que además suma 2 HIGH del SO. El entrypoint usa `gosu` solo para bajar de root a `mysql`, y esta imagen siempre arranca como `USER mysql`. El equipo decidió **mantener `mariadb:11.8.9-ubi9` y borrar `gosu` en `db/Dockerfile`**, en lugar de recompilarlo o registrar 26 excepciones en `.trivyignore.yaml`. Consecuencia: la imagen ya no puede arrancar como root (`--user 0` falla con `gosu: not found`), y ningún entorno del TP lo hace. Evidencia en [`docs/evidencia/etapa-b-prescan/README.md`](evidencia/etapa-b-prescan/README.md#remediaciones-tarea-24).
     - **`api-facturas`:** Presenta 9 hallazgos CRITICAL y 32 HIGH atribuibles a dependencias desactualizadas de Spring Boot (`tomcat-embed-core 10.1.30` CVE-2025-24813, `spring-webmvc` y `jackson-core 2.17.2`). **Resuelta el 2026-11-10 (Tarea 2.4.4):** Quedarse en la línea `3.x` no alcanza. Con Spring Boot `3.5.16` (último `3.x`) el gate sigue fallando con 13 hallazgos (7 CRITICAL): Tomcat y Jackson se podrían subir con propiedades del `pom.xml`, pero `spring-webmvc` CVE-2026-47884 (CRITICAL) y CVE-2026-47890 solo tienen arreglo en Spring Framework `7.0.9`, sin parche en la línea `6.2`. El equipo decidió migrar a **Spring Boot `4.1.2`** (Spring Framework `7.0.10`, Tomcat `11.0.27`, Jackson `3.1.7`, Hibernate `7.4.13`) en lugar de registrar excepciones en `.trivyignore.yaml`. La migración solo cambia el `pom.xml` (`spring-boot-starter-web` pasa a `spring-boot-starter-webmvc`) y sigue en Java 21. `spring.jpa.properties.hibernate.dialect=org.hibernate.dialect.MySQLDialect` tiene que quedar explícito: sin él, la app no arranca contra MariaDB, porque `mysql-connector-j` 9.x consulta la columna `INFORMATION_SCHEMA.KEYWORDS.RESERVED`, que MariaDB no tiene. Evidencia en [`docs/evidencia/etapa-b-prescan/README.md`](evidencia/etapa-b-prescan/README.md#remediaciones-tarea-24).

### 3. Ítems a confirmar si integran el camino mínimo o mejoras opcionales (`[CONFIRMAR CONTRA ENUNCIADO]`)
1. **Migración de imagen base JRE de `api-facturas` a variante `-alpine` (`eclipse-temurin:21-jre-alpine`, Parte I.2 y I.4):**
   - **Resuelta el 2026-11-07:** Se confirma la migración a `eclipse-temurin:21-jre-alpine` como parte obligatoria del camino mínimo en la Fase 1. Esta variante reduce el tamaño de la imagen de 327MB a ~160MB y disminuye drásticamente los CVEs asociados a paquetes del sistema operativo Debian/Ubuntu, alineándose con las mejores prácticas de DevSecOps y estandarizando las bases en Alpine Linux.
2. **Actualización de versión de Python en `api-clientes` (`python:3.12-slim`, Parte I.4):**
   - **Resuelta el 2026-11-07:** Se comprobó empíricamente mediante escaneo con Trivy que `python:3.11-slim` presentaba vulnerabilidades HIGH en paquetes base de Python (`jaraco.context`, `wheel`). Se verificó la compatibilidad total de `api-clientes` (Flask, PyMySQL) con `python:3.12-slim`, la cual elimina dichos CVEs, reduce el peso de la imagen a 119MB y extiende el soporte oficial hasta octubre de 2028. Se confirma la migración a `python:3.12-slim` en la Fase 1.
3. **Consolidación de la documentación de seguridad y errores en la raíz del repositorio (`SEGURIDAD.md` y `ERRORES.md`):**
   - **Resuelta el 2026-11-07:** Se confirma que la documentación de seguridad y registro de errores se centraliza exclusivamente en los dos archivos dedicados a nivel raíz del proyecto: `SEGURIDAD.md` y `ERRORES.md`, dando cumplimiento directo a los puntos de entrega 5 y 6 del `Enunciado-TP-Parte-2.md`. Se evita la dispersión y desincronización de mantener 14 archivos individuales por microservicio en subcarpetas.

---

## Apéndice: Trazabilidad (`C-01` a `C-37`)

| ID | Sección en `docs/ESPECIFICACION.md` |
|---|---|
| `C-01` | Parte II.1, Parte V.1, Parte V.2, Parte V.4 (`ADR-001`, `ADR-002`) |
| `C-02` | Parte V.2.A.5, Parte V.2.B, Parte V.2.C, Parte V.4 (`ADR-006`) |
| `C-03` | Parte II.2, Parte IV.2 |
| `C-04` | Parte II.4, Parte V.4 (`ADR-005`) |
| `C-05` | Parte V.1.A.2, Parte V.1.A.3, Parte V.2.B |
| `C-06` | Parte I.2, Parte I.3, Parte V.4 (`ADR-004`) |
| `C-07` | Parte I.2, Parte I.4 |
| `C-08` | Parte IV.1 (fila 6), Parte IV.4, Parte V.1.A |
| `C-09` | Parte IV.1 (fila 2), Parte V.4 (`ADR-003`) |
| `C-10` | Parte IV.1 (fila 4), Parte IV.3, Parte V.4 (`ADR-003`) |
| `C-11` | Parte IV.2, Parte V.1.A.2, Parte V.4 (`ADR-003`) |
| `C-12` | Parte II.3, Parte V.1.C, Parte V.2.A.4, Parte V.2.C, Parte V.3 |
| `C-13` | Parte I.2, Parte IV.1 (fila 7) |
| `C-14` | Parte I.2 |
| `C-15` | Parte IV.1 (fila 1) |
| `C-16` | Parte I.2, Parte I.4 (nota trade-off), Parte V.2.B, Parte V.2.C |
| `C-17` | Parte II.1, Parte V.1.C, Parte V.2.C, Parte V.2.D |
| `C-18` | Parte III.2, Parte VI.1 (Pregunta 3) |
| `C-19` | Parte III.2, Parte V.1.C, Parte V.2.C |
| `C-20` | Parte V.1.C, Parte V.2.C |
| `C-21` | Parte IV.5 (`Fuera del camino mínimo: ver docs/MEJORAS.md`) |
| `C-22` | Parte V.4 (`docs/adr/ADR-001.md` a `ADR-006.md`) |
| `C-23` | Parte IV.1 (fila 6), Parte V.1.A.4, Parte V.1.B.4, Parte V.1.C, Parte V.3.A |
| `C-24` | Parte II.1, Parte IV.1 (fila 6), Parte V.1.B.4, Parte V.2.A.2, Parte V.4 (`ADR-005`) |
| `C-25` | Parte V.1.C, Parte V.2.B (paso 4), Parte V.2.C, Parte V.3 |
| `C-26` | Parte IV.2.2, Parte V.3 |
| `C-27` | Parte IV.2.1, Parte V.1.A.8 |
| `C-28` | Parte I.2, Parte V.1.B.5, Parte V.1.C |
| `C-29` | Parte VI.1 (Preguntas 2, 3 y 4), Parte VI.2 |
| `C-30` | Parte V.2.A.2, Parte VI.1 (Pregunta 2) |
| `C-31` | Encabezado, Parte IV.1 (fila 7), Parte V.1.C, Parte V.2.A.1, Parte V.2.B, Parte V.2.C, Parte V.4 (`ADR-002`), Parte VI.2 (Bloque 4) |
| `C-32` | Parte II.1, Parte II.2, Parte II.3, Parte III.1, Parte III.2, Parte IV.2.1, Parte V.1.A.7, Parte V.1.C, Parte V.1.D, Parte V.2.C, Parte V.3.B, Parte V.4 (`ADR-002`) |
| `C-33` | Parte II.1, Parte IV.1 (fila 6), Parte V.1.B.4, Parte V.1.C, Parte V.1.D, Parte V.2.C, Parte V.3.B, Parte V.4 (`ADR-002`) |
| `C-34` | Parte IV.2.1, Parte V.1.A.2, Parte V.1.A.7, Parte V.1.A.8, Parte V.1.C, Parte V.2.C, Parte V.3.B, Parte V.4 (`ADR-002`) |
| `C-35` | Parte I.2, Parte I.4, Parte V.1.A.1 |
| `C-36` | Parte III.1, Parte III.2, Parte V.2.A.2, Parte V.2.C (`promote-images`), Parte V.4 (`ADR-002`, `ADR-005`), Parte VI.1 (Pregunta 2) |
| `C-37` | Parte V.1.A.2, Parte V.1.A.3, Parte V.2.C, Parte V.4 (`ADR-007`) |

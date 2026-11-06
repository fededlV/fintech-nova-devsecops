# Plan de Implementación Detallado (v2.3) — TP Parte 2 (Grupo 16 — FinTech Nova)

> [!IMPORTANT]
> **Versión del Documento:** `v2.3`.
> **Alineación con Especificación v2.3:** Este plan está en total correlación con **[ANALISIS_Y_ESPECIFICACION_PARTE2.md](ANALISIS_Y_ESPECIFICACION_PARTE2.md)** (`v2.3`) e incorpora todas las correcciones arquitectónicas y técnicas (`C-01` a `C-37`).
> **Regla rectora de ejecución:** No avanzar al despliegue en AWS EC2 (**Fase 4**) hasta tener el circuito completo (validación, seguridad, build, escaneo, deploy y live check) funcionando de punta a punta en **Staging (`docker-alumnos01`, Fase 3)**, ni avanzar a la Fase 4 si la puerta de decisión de conectividad SSH saliente (puerto 22) en la **Fase 0** falla (`C-37`).
> **Cuenta de Docker Hub utilizada para Release:** **`fededlV`** (cuenta personal de un integrante utilizada por el equipo en el contexto académico; namespace OCI/Docker: `docker.io/fededlv`, `C-31`).

---

## Registro de Cambios

### v2 → v2.1

| ID | Ajuste Incorporado en el Plan v2.1 | Fase(s) Impactada(s) |
|---|---|---|
| **`C-23`** | Eliminación de `docker-compose.staging.yml` (en Compose `ports` suma en vez de reemplazar); parametrización de `"${WEB_HTTPS_PORT:-443}:443"` en el `docker-compose.yml` base, renombre de `STAGING_HTTPS_PORT` a `WEB_HTTPS_PORT` y ajuste de `scripts/validate-compose-policy.sh`. | Fase 0, 1, 2, 3 |
| **`C-24`** | Reemplazo de `${IMAGE_TAG:-latest}` por `${IMAGE_TAG:?IMAGE_TAG no definido}` en `docker-compose.yml` (Fase 1, tarea 5) para fallar explícitamente si falta el tag sin usar `:latest`. | Fase 1, 2 |
| **`C-25`** | Declaración de `environment: { name: <env>, action: verify }` en `verify-staging` y `verify-production` (verificando soporte en Fase 0, o alternativa por artifact `dotenv`), y actualización de `scripts/actualizar-variables-sesion.sh` con `filter[environment_scope]=production`, fallback a `POST` y `variable_type=file` para `SSH_PRIVATE_KEY`. | Fase 0, 3, 4 |
| **`C-26`** | Login condicional a Docker Hub en `build-images` (solo si `DOCKERHUB_TOKEN_RO` está definida; pull anónimo con mensaje informativo en pipelines de MR desde ramas no protegidas). | Fase 2 |
| **`C-27`** | Definición de `TRIVY_USERNAME=$CI_REGISTRY_USER` y `TRIVY_PASSWORD=$CI_REGISTRY_PASSWORD` en `scan-images` y adición en Fase 0 de la prueba de `trivy image` contra `$CI_REGISTRY` para verificar el certificado TLS de `registry-alumnos.labsis.frc.utn.edu.ar:8443` (montando CA de la facultad si corresponde). | Fase 0, 2 |
| **`C-28`** | Adición de `LABEL com.fintechnova.grupo=grupo16` en los 7 `Dockerfile` (junto con los labels OCI de `C-21`) y reemplazo de `docker image prune` por `scripts/cleanup-old-images.sh` para conservar las últimas `N` versiones por servicio (ej. `N=3`) filtrando por label de imagen. | Fase 1, 3 |
| **`C-29`** | Marcado de resultados pendientes con `[COMPLETAR EN FASE 5]`, aclaración del supuesto hipotético de negocio (USD 2.250) y adición en Fase 5 de la medición real de duración del pipeline con DAG frente a una corrida en serie. | Fase 5, 6 |
| **`C-30`** | Estandarización de la medición oficial "Antes vs. Después": preservar las imágenes de la Parte 1 en Docker Hub (mediante digest en `docs/evidencia/parte1-digests.md` y tag inmutable `:parte1`, `C-36`) y escanearlas junto con las de la Parte 2 **el mismo día, con la misma versión de Trivy y la misma base de vulnerabilidades** en la Fase 5 (dejando la medición de la Fase 1 como referencia de trabajo). | Fase 0, 1, 5 |
| **`C-31`** | Aclaración de `fededlV` como cuenta personal de un integrante (documentada en `ADR-002` y `SEGURIDAD.md`), verificación de los 5 endpoints `/api/*` contra `web/nginx/nginx.conf` en Fase 1, ajuste del Bloque 4 de la demo (mostrar pipeline terminado y relanzar solo `verify-production`), unificación a "6 tecnologías del stack" y documentación del estado esperado `blocked` en pipelines de `main`. | Encabezado, Fase 0, 1, 3, 4, 5, 6 |

### v2.1 → v2.2

| ID | Ajuste Incorporado en el Plan v2.2 | Fase(s) Impactada(s) |
|---|---|---|
| **`C-32`** | Registry externo de la cátedra (`registry-alumnos.labsis.frc.utn.edu.ar:8443` con credenciales definidas a nivel grupo), eliminación de `$CI_REGISTRY_IMAGE`, validación temprana fail-fast (`: "${CI_REGISTRY:?CI_REGISTRY no definido}"`, `: "${ALUMNO:?ALUMNO no definido}"`) y esquema de nombres planos con sufijo obligatorio por grupo (`$CI_REGISTRY/<servicio>-$ALUMNO:<tag>` con `ALUMNO: grupo16`). | Fase 0, 2, 3, 4, 5 |
| **`C-33`** | Parametrización del `docker-compose.yml` con `REGISTRY_BASE` e `IMAGE_SUFFIX` (`${REGISTRY_BASE:-docker.io/fededlv}/<servicio>${IMAGE_SUFFIX:-}:${IMAGE_TAG:?IMAGE_TAG no definido}`) para soportar los dos esquemas de nombres (laboratorio con `-grupo16` y Docker Hub sin sufijo). | Fase 1, 2, 3, 4, 5 |
| **`C-34`** | Verificación empírica en Fase 0 del esquema de nombres mediante `docker push` de prueba (`$CI_REGISTRY/fase0-diag-grupo16:<tag>`, con criterio de corte y consulta a docentes si falla con `denied`/`unauthorized`), y confirmación del uso de `CA_CERTIFICATE` para el TLS del registry en Docker y Trivy. | Fase 0, 2, 3, 5 |

### v2.2 → v2.3

| ID | Ajuste Incorporado en el Plan v2.3 | Fase(s) Impactada(s) |
|---|---|---|
| **`C-35`** | Versiones de runtime (`Go`, `Alpine`, `Node`, `NGINX`, `.NET`) verificadas en Fase 0 contra calendarios oficiales de soporte: reemplazo de versiones destino fijas por `"versión vigente con soporte, verificada en Fase 0"` (`[VERIFICAR]`), tabla obligatoria en Fase 0 con versión elegida, fecha de fin de soporte (>= fecha prevista de defensa del TP) y URL oficial consultada, y uso exclusivo de esa tabla en la Fase 1 manteniendo el objetivo de `C-07` para los CVEs de la `stdlib` de Go. | Fase 0, 1 |
| **`C-36`** | Preservación de las imágenes de la Parte 1 por digest (`docs/evidencia/parte1-digests.md`) y tag inmutable `docker.io/fededlv/<servicio>:parte1` en la Fase 0 antes del primer `promote-images` (con responsable asignado), eliminación del tag `:latest` en `promote-images` (publica solo `:$CI_COMMIT_SHORT_SHA` y `:$CI_COMMIT_TAG` en tags `v*`), y escaneo oficial en Fase 5 contra `:parte1` (o digests registrados). | Fase 0, 1, 4, 5 |
| **`C-37`** | Matriz completa de conectividad saliente en Fase 0 desde `runner-without-dind` (Docker Hub, `ghcr.io`, `public.ecr.aws`, Semgrep, Maven Central, NuGet, npm, PyPI, Go module proxy, repositorios OS Alpine/Debian, `$CI_REGISTRY`, `docker-alumnos01` y puertos `22`/`443` hacia EC2 de prueba, exigiendo nota de impacto y acción en el criterio de cierre ante cualquier fallo) y puerta de decisión explícita ante bloqueo de SSH hacia AWS (no avanzar a Fase 4, consultar a la cátedra y evaluar `[VERIFICAR]` SSM por HTTPS, runner en EC2 o vía indicada por docentes en `ADR-007`). | Encabezado, Fase 0, 4, 5 |

---

## Mapa General de Fases

```mermaid
flowchart LR
    F0["Fase 0<br>Matriz Red, Runtimes,<br>Push/TLS ($CI_REGISTRY)<br>y Resguardo :parte1"] --> F1["Fase 1<br>Ref. Inicial, Contexto<br>por Servicio, Runtimes<br>(Tabla F0) y No-Root"]
    F1 --> F2["Fase 2<br>Pipeline CI (DAG):<br>Linters x6, SAST, SCA,<br>IaC, Build y Scan"]
    F2 --> F3["Fase 3<br>CD en Staging:<br>VM docker-alumnos01<br>+ Live Check"]
    F3 --> F4["Fase 4<br>Promoción a fededlv<br>(sin :latest), CD AWS EC2,<br>Script Sesión y Rollback"]
    F4 --> F5["Fase 5<br>Antes (:parte1) vs Después,<br>Tiempos DAG vs Serie,<br>Gate Rojo, Docs y ADRs"]
    F5 --> F6["Fase 6<br>Sprint Demo (10 min):<br>Material, Ensayo<br>y Plan B"]
```

---

## Fase 0: Validaciones de Entorno, Relevamiento y Preparación Inicial

**Objetivo:** Verificar empíricamente todos los puntos marcados como **`[VERIFICAR]`** en la especificación antes de escribir la lógica final del pipeline o fijar versiones en los `Dockerfile`: registrar la tabla de versiones vigentes de runtimes contra sus calendarios oficiales (`C-35`), preservar las imágenes de la Parte 1 en Docker Hub mediante digest y tag `:parte1` antes del primer `promote-images` (`C-36`), relevar la matriz completa de conectividad saliente desde `runner-without-dind` y la puerta de decisión de SSH hacia AWS (`C-37`), probar el esquema de nombres planos y TLS en `$CI_REGISTRY` (`C-34`) y auditar el historial de Git.

### Tareas Paso a Paso
1. **Auditoría inicial de secretos en el historial completo (`C-15`):**
   - Ejecutar **Gitleaks** localmente sobre todo el historial de commits (`git log --all` / `GIT_DEPTH=0`).
   - Confirmar que no existan secretos filtrados desde la Parte 1. Si apareciera alguno, aplicar el protocolo de rotación y registrarlo para [`ERRORES.md`](ERRORES.md) y `SEGURIDAD.md`.
2. **Preparación de la cuenta de Docker Hub `fededlV` y preservación de la línea base "Antes" (`C-01`, `C-30`, `C-31`, `C-36`):**
   - Utilizar la cuenta personal del integrante **`fededlV`** (`docker.io/fededlv`) para alojar las imágenes de release del grupo en el contexto académico (dejando registrado en `ADR-002` y `SEGURIDAD.md` que los tokens del pipeline dependen de esta cuenta personal, `C-31`). Verificar los repositorios de los 7 servicios (sin sufijo): `web`, `db`, `api-clientes`, `api-pagos`, `api-facturas`, `api-transacciones` y `api-tarjetas`.
   - **Preservación obligatoria de las imágenes de la Parte 1 antes de la primera ejecución de `promote-images` (responsable asignado: un integrante del equipo, `C-36`):**
     1. **Relevar qué tags existen hoy** en los 7 repositorios de `docker.io/fededlv/<servicio>` (`[VERIFICAR]` en Docker Hub; no asumir cuáles son).
     2. **Registrar el digest (`sha256:...`)** de cada una de las 7 imágenes de la Parte 1 en un archivo versionado del repositorio: **`docs/evidencia/parte1-digests.md`**.
     3. **Re-etiquetar y publicar esas 7 imágenes con el tag inmutable `parte1`** (`docker.io/fededlv/<servicio>:parte1`) para garantizar que la medición oficial de la Fase 5 compare exactamente las imágenes de la Parte 1 frente a las de la Parte 2.
   - Generar dos **Personal Access Tokens (PAT)** con vencimiento posterior al cierre de la materia:
     - `DOCKERHUB_TOKEN_RW` (permisos *Read & Write*, exclusivo para el job `promote-images`).
     - `DOCKERHUB_TOKEN_RO` (permisos *Read-Only*, para pulls autenticados en `build-images` y en la EC2 durante `deploy-production`).
3. **Relevamiento y tabla de versiones vigentes de runtimes con soporte (`C-07`, `C-35`):**
   - Consultar las fuentes oficiales de ciclo de vida de cada runtime:
     - **Go:** `https://go.dev/doc/devel/release`
     - **Alpine Linux:** `https://alpinelinux.org/releases/`
     - **Node.js:** `https://nodejs.org/en/about/previous-releases` (calendario de releases)
     - **NGINX:** `https://nginx.org/en/download.html` (rama `stable`)
     - **.NET:** `https://dotnet.microsoft.com/en-us/platform/support/policy/dotnet-core` (ciclo de vida oficial de Microsoft)
   - **Registrar en una tabla** (ver estructura en Parte V.1.A de la especificación) la **versión elegida** de cada runtime (`[VERIFICAR]`), su **fecha de fin de soporte** y la **URL consultada**.
   - **Criterio obligatorio (`C-35`):** no se elige ninguna versión cuyo fin de soporte sea anterior a la fecha prevista de defensa del TP. La **Fase 1** debe usar **únicamente** los valores registrados en esta tabla.
4. **Configuración de Ramas, Tags y Variables Iniciales en GitLab (`C-12`, `C-23`, `C-25`, `C-32`, `C-33`, `C-34`):**
   - Verificar en **Settings → Repository** que la rama `main` y el patrón de tags `v*` estén configurados como **Protected**.
   - Verificar en **Settings → CI/CD → Variables** si la instancia de GitLab del LabSys permite configurar **Environment scope** (`staging` vs `production`). Cargar `DOCKERHUB_USER=fededlv`, `DOCKERHUB_TOKEN_RW` y `DOCKERHUB_TOKEN_RO` (Protected + Masked), `WEB_HTTPS_PORT` con alcance `staging` (`C-23`), y las credenciales de base de datos independientes para `staging` y `production` (con longitud >= 8 caracteres para permitir `Masked`).
   - **Variables del Registry Externo de la Cátedra (`C-32`, `C-33`, `C-34`):** Tener presente que `CI_REGISTRY` (`registry-alumnos.labsis.frc.utn.edu.ar:8443`), `CI_REGISTRY_USER`, `CI_REGISTRY_PASSWORD` y `CA_CERTIFICATE` ("registry certificate"), junto con `DOCKER_DRIVER`, `DOCKER_TLS_CERTDIR`, `SERVER_USR` y `SERVER_INSTANCE`, **ya están definidas manualmente por la cátedra a nivel grupo** ("Desarrollo y Operaciones DevOps"): no se crean en la UI del proyecto ni las inyecta automáticamente GitLab. La variable predefinida de ruta de imagen por proyecto de GitLab (`C-32`, `ADR-002`) **no existe** en este entorno y no debe definirse ni habilitarse; en su lugar, `ALUMNO: grupo16`, `REGISTRY_BASE` e `IMAGE_SUFFIX` se definen como variables propias en `.gitlab-ci.yml` y en el `.env` generado.
5. **Job de diagnóstico, Matriz de Conectividad Saliente y Puerta de Decisión SSH en los Runners del Laboratorio (`C-05`, `C-08`, `C-11`, `C-25`, `C-27`, `C-32`, `C-34`, `C-37`, Sección V.1.A):**
   - Ejecutar un job ligero de relevamiento en `runner-without-dind` y en `ssh-docker-alumnos01` para confirmar:
     - IP pública de salida del laboratorio (`curl -s ifconfig.me`) para la regla del puerto 22 del Security Group en AWS.
     - **`[VERIFICAR]` Matriz completa de conectividad saliente desde `runner-without-dind` (`C-37`):** Probar y registrar una fila por destino con el resultado (`OK` o `FALLO`) para todos los destinos que el pipeline documentado necesita:
       1. **Docker Hub** (`registry-1.docker.io`, `auth.docker.io`), **`ghcr.io`** y **`public.ecr.aws`** (Trivy DB).
       2. **Reglas de Semgrep** (`semgrep.dev`).
       3. **Repositorios de dependencias del stack:** Maven Central (`repo.maven.apache.org`), NuGet (`api.nuget.org`), npm (`registry.npmjs.org`), PyPI (`pypi.org`, `files.pythonhosted.org`) y el proxy de módulos de Go (`proxy.golang.org`, `sum.golang.org`), además de los repositorios de paquetes OS (`dl-cdn.alpinelinux.org`, `deb.debian.org`) utilizados durante `build-images`.
       4. **`$CI_REGISTRY`** (`registry-alumnos.labsis.frc.utn.edu.ar:8443`) y **`docker-alumnos01`**.
       5. **Puertos `22` y `443`** hacia una instancia EC2 de prueba en AWS.
     - **`[VERIFICAR]` Puerta de decisión explícita para SSH saliente (puerto 22) hacia AWS (`C-37`):**
       - **Si el puerto 22 saliente funciona (`OK`):** se continúa con el diseño actual de `deploy-production` por SSH.
       - **Si falla:** **no se avanza a la Fase 4**. Se consulta a la cátedra y se documentan como **alternativas a evaluar** (todas **`[VERIFICAR]`**, sin elegir ninguna de antemano): **(a)** AWS Systems Manager (SSM) por HTTPS, sujeto a los permisos IAM del `LabRole` del sandbox; **(b)** un runner registrado en la propia EC2, sujeto a que la EC2 pueda alcanzar el GitLab del LabSys; **(c)** la vía que indique la cátedra. La decisión final se registra en un nuevo ADR (**`ADR-007`**).
     - En `docker-alumnos01` (`ssh-docker-alumnos01`): puerto libre para publicar el `web` del Grupo 16 en `WEB_HTTPS_PORT` (ej. `8416` verificado con `ss -tulpn`, `C-23`), ruta de trabajo habilitada, versión de `docker compose`, recursos disponibles (`free -m`, `df -h`) y cómo se resuelve `docker-alumnos01` desde el runner de verificación.
     - **`[VERIFICAR]` Prueba empírica del esquema de nombres planos mediante `docker push` (`C-32`, `C-34`):** Validar `: "${CI_REGISTRY:?CI_REGISTRY no definido}"` y `: "${ALUMNO:?ALUMNO no definido}"` (`ALUMNO: grupo16`), hacer `docker login` con `$CI_REGISTRY_USER` y `$CI_REGISTRY_PASSWORD` (`--password-stdin`) y ejecutar `docker push` de una imagen mínima (por ejemplo `alpine` retagueada como `$CI_REGISTRY/fase0-diag-grupo16:<tag>`) para confirmar que el registry externo acepta nombres planos y que el sufijo `-grupo16` no colisiona. **Si falla con `denied` o `unauthorized`, detenerse y consultar a los docentes antes de seguir.**
     - **`[VERIFICAR]` Confirmación de `CA_CERTIFICATE` y prueba de `trivy image` contra `$CI_REGISTRY` (`C-27`, `C-34`):** Confirmar si es necesario montar o instalar `CA_CERTIFICATE` en los jobs de Docker y de Trivy para confiar en el certificado TLS de `registry-alumnos.labsis.frc.utn.edu.ar:8443`, y autenticar Trivy con `TRIVY_USERNAME=$CI_REGISTRY_USER` y `TRIVY_PASSWORD=$CI_REGISTRY_PASSWORD` contra la imagen de prueba `$CI_REGISTRY/fase0-diag-grupo16:<tag>` (dejando documentado el resultado y limpiando la imagen local con `docker rmi`).
     - **Soporte de `environment: { name: <env>, action: verify }` (`C-25`):** comprobar que la versión de GitLab del LabSys soporte `action: verify` para inyectar variables con alcance por entorno en los jobs de verificación (o definir el paso de variables mediante artifact `dotenv`).
     - Comportamiento real de `trivy config` sobre `docker-compose.yml` (`C-08`) y descarga de la DB de Trivy desde `--db-repository public.ecr.aws/aquasecurity/trivy-db` (`C-11`).

**Criterio de cierre de la Fase 0:**
1. Todos los ítems `[VERIFICAR]` tienen respuesta empírica confirmada.
2. **Tabla de versiones vigentes de runtimes (`Go`, `Alpine`, `Node`, `NGINX`, `.NET`) registrada con fecha de fin de soporte posterior a la defensa del TP y URL oficial consultada (`C-35`).**
3. **Tags actuales relevados en `docker.io/fededlv/<servicio>`, digests `sha256:...` de la Parte 1 versionados en `docs/evidencia/parte1-digests.md` y las 7 imágenes re-etiquetadas como `docker.io/fededlv/<servicio>:parte1` antes de la primera ejecución de `promote-images` (`C-36`).**
4. **Matriz de conectividad saliente desde `runner-without-dind` completada; para cada destino que falle en la matriz, queda registrada una nota con su impacto y la acción a tomar (alternativa o consulta, sin inventar soluciones), y la puerta de decisión de SSH (puerto 22) hacia AWS está evaluada (`C-37`).**
5. **Esquema de nombres planos (`$CI_REGISTRY/<servicio>-$ALUMNO:<tag>`) confirmado mediante `docker push` exitoso de prueba (sin `denied`/`unauthorized`) y registrado (`C-34`)**, uso de `CA_CERTIFICATE` en Docker y Trivy contra `$CI_REGISTRY` validado, tokens creados en `fededlV` y `WEB_HTTPS_PORT` asignado.

---

## Fase 1: Medición de Referencia, Saneamiento del Repositorio, Contexto por Servicio y Hardening de Dockerfiles

**Objetivo:** Tomar una medición inicial de referencia de trabajo ("Antes" de referencia), estandarizar el contexto de build por servicio (`<servicio>/`), actualizar runtimes en EOL utilizando **únicamente** las versiones vigentes con soporte registradas en la tabla de la Fase 0 (`C-35`), incorporar usuarios `no-root`, `LABEL` de grupo y `healthchecks` en los 7 servicios, parametrizar el `docker-compose.yml` para los dos esquemas de nombres y dejar el código fuente limpio para las 6 tecnologías del stack.

### Tareas Paso a Paso
1. **Medición inicial de referencia de trabajo (`C-30`, `C-36`):**
   - Antes de modificar cualquier `Dockerfile` o dependencia, construir localmente las 7 imágenes tal como quedaron en la Parte 1 y ejecutar **Trivy (`image` y `fs`)** y **Hadolint** como **referencia de trabajo** para guiar el saneamiento.
   - Verificar que las 7 imágenes de la Parte 1 en Docker Hub ya se encuentren resguardadas con sus digests en `docs/evidencia/parte1-digests.md` y bajo el tag inmutable `docker.io/fededlv/<servicio>:parte1` (tarea 2 de la Fase 0, sin que `promote-images` publique `:latest`), ya que **la medición oficial "Antes vs. Después" se ejecutará en la Fase 5 escaneando `fededlv/<servicio>:parte1` (o los digests registrados) contra las imágenes de la Parte 2 el mismo día y con la misma base de datos de Trivy** (`C-30`, `C-36`).
2. **Higiene del repositorio y limpieza de archivos residuales (`C-14`):**
   - Eliminar del control de versiones [`api-transacciones/geolocation.go.orig`](api-transacciones/geolocation.go.orig) y [`api-transacciones/geolocation.go.patch`](api-transacciones/geolocation.go.patch) (`git rm`).
   - Eliminar la carpeta local vacía `db/db/init-scripts` y limpiar directorios locales ignorados (`api-clientes/venv/`, `api-clientes/__pycache__/`, `api-facturas/target/`, `api-pagos/node_modules/`).
3. **Adopción de Build Context por Servicio (`<servicio>/`, `C-06`):**
   - Actualizar las rutas `COPY` en [`web/Dockerfile`](web/Dockerfile), [`api-facturas/Dockerfile`](api-facturas/Dockerfile), [`api-transacciones/Dockerfile`](api-transacciones/Dockerfile), [`api-tarjetas/Dockerfile`](api-tarjetas/Dockerfile) y [`db/Dockerfile`](db/Dockerfile) para que todos los 7 servicios se construyan desde su propia carpeta:
     ```bash
     docker build -f <servicio>/Dockerfile <servicio>/
     ```
   - Corregir el typo `node_moules/` → `node_modules/` en [`api-pagos/.dockerignore`](api-pagos/.dockerignore) y estandarizar los 7 `<servicio>/.dockerignore` (eliminando `api-tarjetas/Dockerfile.dockerignore` y `db/Dockerfile.dockerignore`).
   - Actualizar [`build_and_push.sh`](build_and_push.sh) para usar contexto por servicio y apuntar por defecto a `fededlv`.
4. **Actualización de Runtimes en EOL (según Tabla de Fase 0), Usuarios `no-root` y Labels en los 7 `Dockerfile` (`C-07`, `C-16`, `C-21`, `C-28`, `C-35`):**
   - **Regla obligatoria (`C-35`):** Utilizar **únicamente** los valores registrados en la **tabla de relevamiento de versiones de runtime de la Fase 0** (donde cada versión elegida tiene fin de soporte posterior a la fecha prevista de defensa del TP).
   - Agregar `LABEL com.fintechnova.grupo=grupo16` en los **7 `Dockerfile`** (junto con los labels OCI de `C-21` o vía `docker build --label` en `build-images`) para que las imágenes lleven el label del grupo y puedan ser filtradas por `scripts/cleanup-old-images.sh` (`C-28`).
   - [`web/Dockerfile`](web/Dockerfile): Migrar el builder de Node.js (en EOL) a la **"versión vigente con soporte, verificada en Fase 0"** `[VERIFICAR en calendario de releases de nodejs.org]` y el runtime de NGINX a la **"versión vigente con soporte, verificada en Fase 0"** `[VERIFICAR en rama stable de nginx.org y alpinelinux.org/releases]` según los valores de la tabla de la Fase 0.
   - [`api-pagos/Dockerfile`](api-pagos/Dockerfile): Migrar Node.js (en EOL) a la **"versión vigente con soporte, verificada en Fase 0"** `[VERIFICAR en calendario de releases de nodejs.org y alpinelinux.org/releases]` (tomada de la tabla de la Fase 0) y usar `npm ci --omit=dev` manteniendo `USER node`.
   - [`api-transacciones/Dockerfile`](api-transacciones/Dockerfile): Migrar el builder de Go (en EOL) a la **"versión vigente con soporte, verificada en Fase 0"** `[VERIFICAR en go.dev/doc/devel/release]` tomada de la tabla de la Fase 0 (actualizando `go.mod` y manteniendo el objetivo de `C-07`: **compilar Go con una versión con soporte para eliminar los CVEs de la `stdlib` embebidos en el binario**), fijar Alpine en la **"versión vigente con soporte, verificada en Fase 0"** `[VERIFICAR en alpinelinux.org/releases]`, instalar certificados con `apk add --no-cache ca-certificates`, crear usuario sin privilegios (`addgroup -S appgroup && adduser -S appuser -G appgroup`) y declarar `USER appuser`.
   - [`api-facturas/Dockerfile`](api-facturas/Dockerfile): Evaluar runtime `eclipse-temurin:21-jre-alpine` sobre la versión de Alpine vigente verificada en la Fase 0 `[VERIFICAR en alpinelinux.org/releases]`, crear grupo/usuario del sistema (`appgroup`/`appuser`) y declarar `USER appuser`.
   - [`api-tarjetas/Dockerfile`](api-tarjetas/Dockerfile): Utilizar la **"versión vigente con soporte, verificada en Fase 0"** `[VERIFICAR en ciclo de vida oficial de Microsoft para .NET]` registrada en la tabla de la Fase 0 (cuyo fin de soporte sea posterior a la fecha prevista de defensa del TP), conservando `USER $APP_UID`.
   - [`api-clientes/Dockerfile`](api-clientes/Dockerfile): Aplicar parches de seguridad en la imagen slim manteniendo `USER appuser`.
5. **Parametrización de `docker-compose.yml`, Healthchecks y Verificación de Endpoints (`C-16`, `C-23`, `C-24`, `C-31`, `C-33`):**
   - Parametrizar las imágenes de los 7 servicios en [`docker-compose.yml`](docker-compose.yml) con el nuevo formato que soporta tanto el registry externo del laboratorio (con sufijo `-grupo16`) como Docker Hub (sin sufijo), manteniendo el `:?` sin default `latest` (`C-24`, `C-33`):
     ```yaml
     ${REGISTRY_BASE:-docker.io/fededlv}/<servicio>${IMAGE_SUFFIX:-}:${IMAGE_TAG:?IMAGE_TAG no definido}
     ```
     y parametrizar la red y el volumen sin usar `container_name` fijos.
   - Parametrizar el puerto publicado de `web` directamente en el [`docker-compose.yml`](docker-compose.yml) base como `"${WEB_HTTPS_PORT:-443}:443"` (evitando usar un archivo override que en Compose concatenaría los puertos, `C-23`).
   - Configurar `healthcheck` en `db` (`healthcheck.sh --connect --innodb_initialized` o `mariadb-admin ping`) y `depends_on: db: condition: service_healthy` en las 5 APIs.
   - Incorporar `healthcheck` individual en cada una de las 5 APIs y en `web` empleando herramientas nativas de cada imagen.
   - **Verificar los 5 endpoints del live check (`/api/clientes`, `/api/pagos`, `/api/facturas`, `/api/transacciones`, `/api/tarjetas`) contra los bloques `location` de [`web/nginx/nginx.conf`](web/nginx/nginx.conf) (`C-31`).**
6. **Adecuación de código fuente para los Linters de las 6 Tecnologías del Stack (`C-13`, `C-31`):**
   - Normalizar indentación PEP8 (4 espacios en vez de tabs y separación de sentencias de una línea) en [`api-clientes/main.py`](api-clientes/main.py), [`api-clientes/app.py`](api-clientes/app.py) y [`api-clientes/db_config.py`](api-clientes/db_config.py).
   - Verificar localmente que pasen sin errores: `flake8` (`api-clientes`), `node --check` / ESLint (`api-pagos`), `npm run build` (`web`), `mvn -B test-compile` (`api-facturas`), `gofmt -l .` y `go vet ./...` (`api-transacciones`), y `dotnet format --verify-no-changes` + `dotnet build -warnaserror` (`api-tarjetas`).

**Criterio de cierre de la Fase 1:** Los 7 servicios construyen localmente con contexto `<servicio>/`, usan exclusivamente las versiones de runtime vigentes con soporte registradas en la tabla de la Fase 0 (`C-35`), incluyen `LABEL com.fintechnova.grupo=grupo16`, corren como usuarios `no-root`, usan el formato `${REGISTRY_BASE:-docker.io/fededlv}/<servicio>${IMAGE_SUFFIX:-}:${IMAGE_TAG:?IMAGE_TAG no definido}` en Docker Compose, levantan con estado `healthy` y pasan los linters de las 6 tecnologías del stack.

---

## Fase 2: Pipeline de CI (DAG, Controles Estáticos, Build y Escaneo de Candidatos)

**Objetivo:** Configurar los archivos de gobierno de políticas y poner en marcha la mitad de Integración Continua (CI) de `.gitlab-ci.yml` publicando candidatos con el esquema `$CI_REGISTRY/<servicio>-$ALUMNO:$CI_COMMIT_SHORT_SHA` (`ALUMNO: grupo16`) en el registry externo del laboratorio y validando todos los gates.

### Tareas Paso a Paso
1. **Archivos de configuración de políticas en el repositorio (`C-08` a `C-15`, `C-23`, `C-24`, `C-33`):**
   - Crear `.yamllint.yml` para validar `.gitlab-ci.yml` y `docker-compose.yml`.
   - Crear `.hadolint.yaml` con `failure-threshold: warning` (bloqueando ante `USER root` o imágenes sin tag, y dejando reglas de pineo de sub-paquetes OS como `DL3008`/`DL3018` en nivel `info`).
   - Crear `.trivyignore.yaml` con estructura formal (`id`, `statement`, `expired_at`) para excepciones auditadas con parche o reglas IaC justificadas.
   - Crear `.gitleaksignore` documentado.
   - Crear `scripts/validate-compose-policy.sh` (`C-08`, `C-23`, `C-24`, `C-33`): script verificador de política sobre [`docker-compose.yml`](docker-compose.yml) que acepta el puerto parametrizado `"${WEB_HTTPS_PORT:-443}:443"` en `web`, exige el formato de imagen `${REGISTRY_BASE:-docker.io/fededlv}/<servicio>${IMAGE_SUFFIX:-}:${IMAGE_TAG:?IMAGE_TAG no definido}` (sin default `:latest`), y falla (`exit 1`) si algún servicio aparte de `web` publica puertos, si se publica el puerto `80`, si hay `privileged: true` o `network_mode: host`, o si falta `restart: always`, `deploy.resources.limits` o `healthcheck`.
2. **Implementación de la etapa CI en `.gitlab-ci.yml` (`C-03`, `C-04`, `C-09`, `C-11`, `C-18`, `C-19`, `C-26`, `C-27`, `C-32`, `C-34`):**
   - Configurar `workflow: rules` para ejecutar en Merge Requests, en la rama `main` y en tags `v*` sin duplicar pipelines, y declarar `ALUMNO: grupo16` en el bloque `variables:` global del pipeline (`C-32`).
   - **Jobs paralelos iniciales (`needs: []` — corren en simultáneo con el build):**
     - `lint-yaml`: Ejecuta `yamllint` y `scripts/validate-compose-policy.sh`.
     - `lint-dockerfiles`: Ejecuta `hadolint` sobre los 7 `Dockerfile`.
     - `lint-code`: Ejecuta los linters de las 6 tecnologías del stack (`flake8`, `node --check`/ESLint, `npm run build`, `mvn test-compile`, `gofmt`/`go vet`, `dotnet format`/`dotnet build -warnaserror`) usando `cache` por lenguaje.
     - `secret-detection`: Ejecuta **Gitleaks** con `GIT_DEPTH: 0` y exporta `reports/gitleaks.json` (`when: always`).
     - `sast-semgrep`: Ejecuta **Semgrep** en dos pasos dentro del mismo job: primero genera `reports/semgrep-sast.json` (`WARNING`/`INFO`/`ERROR`, `when: always`) y luego ejecuta el gate estricto con `--severity ERROR --error` (`C-09`).
     - `sca-dependencies`: Ejecuta `trivy fs` sobre el repositorio (primero reporte JSON `reports/trivy-sca.json` con `--exit-code 0`, luego gate en `CRITICAL,HIGH` con `--ignore-unfixed`, `.trivyignore.yaml` y `--skip-db-update`).
     - `iac-misconfig`: Ejecuta `trivy config` sobre los 7 `Dockerfile` (reporte JSON `reports/trivy-iac.json` + gate en `CRITICAL,HIGH`).
     - `build-images`: Job matricial (`parallel: matrix` para los 7 servicios) en `runner-without-dind`. Ejecuta al inicio **validación temprana fail-fast** (`: "${CI_REGISTRY:?CI_REGISTRY no definido}"`, `: "${ALUMNO:?ALUMNO no definido}"`, `C-32`), realiza **login condicional** a Docker Hub (`if [ -n "${DOCKERHUB_TOKEN_RO:-}" ]; then ... else echo "INFO: Pull anónimo en MR"; fi`, `C-26`), configura `CA_CERTIFICATE` si se determinó en Fase 0 (`C-34`), hace login a `$CI_REGISTRY` con `--password-stdin`, construye con contexto `<servicio>/`, sube `$CI_REGISTRY/<servicio>-$ALUMNO:$CI_COMMIT_SHORT_SHA` y limpia la imagen local en `after_script` (`C-03`, `C-04`, `C-32`).
   - **Job `scan-images` (`parallel: matrix` x7, bloqueado por `needs:` a `build-images` y a todos los controles estáticos):**
     - Ejecuta al inicio **validación temprana fail-fast** (`: "${CI_REGISTRY:?CI_REGISTRY no definido}"`, `: "${ALUMNO:?ALUMNO no definido}"`, `C-32`), define `TRIVY_USERNAME: "$CI_REGISTRY_USER"` y `TRIVY_PASSWORD: "$CI_REGISTRY_PASSWORD"` y monta `CA_CERTIFICATE` si se confirmó en la Fase 0 (`C-27`, `C-34`) para autenticar a Trivy contra `$CI_REGISTRY`.
     - Unifica reporte y gate en un solo job por servicio (`C-11`, `C-32`):
       1. Descarga e inspecciona `$CI_REGISTRY/<servicio>-$ALUMNO:$CI_COMMIT_SHORT_SHA` usando `--db-repository public.ecr.aws/aquasecurity/trivy-db`, generando `reports/trivy-image-<servicio>.json` y `.txt` (`--exit-code 0`).
       2. Ejecuta el gate sobre `$CI_REGISTRY/<servicio>-$ALUMNO:$CI_COMMIT_SHORT_SHA` con `--skip-db-update --severity CRITICAL,HIGH --ignore-unfixed --ignorefile .trivyignore.yaml --exit-code 1` (sin `allow_failure`).
       3. Sube los reportes como artifacts (`when: always`, `expire_in: 30 days`).

**Criterio de cierre de la Fase 2:** El pipeline corre en GitLab LabSys (tanto en ramas de MR sin variables protegidas como en `main`), ejecuta el DAG en paralelo, sube las 7 imágenes candidatas `$CI_REGISTRY/<servicio>-$ALUMNO:$CI_COMMIT_SHORT_SHA` y pasa `scan-images` en verde exportando todos los artifacts JSON/TXT.

---

## Fase 3: Despliegue Continuo en Staging (`docker-alumnos01`)

**Objetivo:** Completar el circuito automático en la VM del laboratorio (`docker-alumnos01`) con aislamiento total respecto de otros grupos y live check real contra las 5 bases de datos.

### Tareas Paso a Paso
1. **Crear `scripts/cleanup-old-images.sh` (`C-23`, `C-28`):**
   - No se crea `docker-compose.staging.yml` porque el puerto ya está parametrizado en el `docker-compose.yml` base como `"${WEB_HTTPS_PORT:-443}:443"` (`C-23`).
   - Crear `scripts/cleanup-old-images.sh`: script ejecutable que lista únicamente las imágenes del grupo filtrando por `--filter "label=com.fintechnova.grupo=grupo16"`, las ordena por fecha por servicio y elimina todas excepto las últimas `N` versiones (configurable, por defecto `N=3`), sin tocar jamás imágenes de otros grupos (`C-28`).
2. **Implementar `.deploy-template` y el job `deploy-staging` (Sección V.1.C, `C-12`, `C-17`, `C-19`, `C-23`, `C-28`, `C-32`, `C-33`, `C-34`):**
   - Configurar `tags: [ssh-docker-alumnos01]`, `environment: { name: staging, url: https://docker-alumnos01:$WEB_HTTPS_PORT }`, `resource_group: staging`, y `needs: [scan-images]` (esperando a las 7 celdas de la matriz).
   - Ejecutar al inicio validación temprana fail-fast (`: "${CI_REGISTRY:?CI_REGISTRY no definido}"`, `: "${ALUMNO:?ALUMNO no definido}"`, `C-32`).
   - Generar dinámicamente `.env` (`REGISTRY_BASE=$CI_REGISTRY`, `IMAGE_SUFFIX=-$ALUMNO` —es decir, `-grupo16`—, `IMAGE_TAG=$CI_COMMIT_SHORT_SHA`, `WEB_HTTPS_PORT=$WEB_HTTPS_PORT`, `COMPOSE_PROJECT_NAME=grupo16-staging`, `DOCKER_NETWORK=grupo16-tp-network`, `DB_VOLUME=grupo16-db-data`, `C-32`, `C-33`) y `envs/*.env` con las credenciales de alcance `staging` (`chmod 600`).
   - Hacer login a `$CI_REGISTRY` con `--password-stdin` (configurando `CA_CERTIFICATE` si se determinó en Fase 0, `C-34`), ejecutar `docker compose pull` y `docker compose up -d --remove-orphans`, ejecutar `docker logout "$CI_REGISTRY"` inmediatamente e invocar `./scripts/cleanup-old-images.sh 3` (`C-28`).
3. **Implementar el job `verify-staging` (`C-20`, `C-25`, `C-31`):**
   - Declarar `environment: { name: staging, action: verify }` (o consumir `WEB_HTTPS_PORT` desde un artifact `dotenv` exportado por `deploy-staging`, según lo verificado en la Fase 0, `C-25`) para que la variable con alcance `staging` llegue al job.
   - Ejecutar `curl -k --fail --silent --show-error --retry 10 --retry-delay 6 --retry-all-errors` contra `/` y los 5 endpoints de base de datos (`/api/clientes`, `/api/pagos`, `/api/facturas`, `/api/transacciones`, `/api/tarjetas`, verificados en Fase 1 contra [`web/nginx/nginx.conf`](web/nginx/nginx.conf), `C-31`) en `$WEB_HTTPS_PORT`.

**Criterio de cierre de la Fase 3:** Un push a `main` ejecuta automáticamente todo el pipeline hasta `verify-staging` en verde y el stack responde en `docker-alumnos01`.

---

## Fase 4: Promoción a Docker Hub (`fededlV`) y Despliegue en Producción (AWS EC2)

**Objetivo:** Promover las imágenes verificadas en Staging hacia la cuenta de Docker Hub `fededlV` (sin publicar `:latest`), automatizar la actualización de variables por sesión de AWS y validar el despliegue y rollback en AWS EC2.
*(Precondición obligatoria `C-36` y `C-37`: Antes de la primera ejecución de `promote-images` deben estar registrados los digests en `docs/evidencia/parte1-digests.md` y publicado el tag `:parte1` en Docker Hub; asimismo, no se avanza a la Fase 4 si la puerta de decisión de conectividad SSH al puerto 22 en la Fase 0 falló, hasta acordar la vía con la cátedra y registrarla en `ADR-007`).*

### Tareas Paso a Paso
1. **Implementar el job `promote-images` (`parallel: matrix` x7, `C-01`, `C-04`, `C-32`, `C-34`, `C-36`):**
   - Configurado con `needs: [verify-staging]` (solo corre en `main` y tags `v*` si Staging pasó el live check).
   - Ejecuta al inicio validación temprana fail-fast (`: "${CI_REGISTRY:?CI_REGISTRY no definido}"`, `: "${ALUMNO:?ALUMNO no definido}"`, `C-32`), configura `CA_CERTIFICATE` si se determinó en Fase 0 (`C-34`) y autentica en `$CI_REGISTRY` y en Docker Hub (`DOCKERHUB_USER=fededlv` + `DOCKERHUB_TOKEN_RW` con `--password-stdin`).
   - Descarga `$CI_REGISTRY/<servicio>-$ALUMNO:$CI_COMMIT_SHORT_SHA`, la re-etiqueta sin sufijo y **publica únicamente `docker.io/fededlv/<servicio>:$CI_COMMIT_SHORT_SHA` y, en tags `v*`, también `docker.io/fededlv/<servicio>:$CI_COMMIT_TAG` (`promote-images` NO publica `:latest`, dado que `docker-compose.yml` exige tag explícito `${IMAGE_TAG:?IMAGE_TAG no definido}`, por lo que `latest` no aporta valor y es un tag mutable, `C-36`)**, hace `docker push`, ejecuta `docker logout` y limpia las imágenes locales en `after_script` (`C-32`, `C-36`).
2. **Crear `scripts/actualizar-variables-sesion.sh` (`C-02`, `C-25`):**
   - Script bash versionado que recibe `<NUEVA_EC2_IP> <RUTA_VOCKEY_PEM>` y actualiza `EC2_IP` y `SSH_PRIVATE_KEY` en GitLab mediante la API `/api/v4/projects/:id/variables/:key` leyendo el token desde `GITLAB_API_TOKEN`:
     - Incluye `filter[environment_scope]=production` en las peticiones `PUT` (`C-25`).
     - Si la variable no existe aún (`HTTP 404`), la crea automáticamente con `POST` incluyendo `environment_scope=production` (`C-25`).
     - Envía `SSH_PRIVATE_KEY` con `variable_type=file` (`C-25`).
3. **Implementar `deploy-production` (Sección V.2.C, `C-12`, `C-16`, `C-17`, `C-19`, `C-31`, `C-33`, `C-37`):**
   - Configurado con `needs: [promote-images]` (esperando las 7 imágenes en Docker Hub), `environment: { name: production, url: https://$EC2_IP }`, `resource_group: production`, `when: manual` (`allow_failure: false`) en `main` y automático en tags `v*` (dejando documentado que en `main` el pipeline queda en estado esperado `blocked` hasta que se accione manualmente `deploy-production`, `C-31`).
   - Incluye: validación fail-fast de variables, preparación de `~/.ssh/id_ec2.pem` (`tr -d '\r'`, `chmod 600`), registro de host key con `ssh-keyscan -H -T 10 "$EC2_IP" >> ~/.ssh/known_hosts`, preflight SSH con mensaje accionable, provisión idempotente de Docker y Compose en la EC2, generación y envío por `scp` de `docker-compose.yml`, `.env` (`REGISTRY_BASE=docker.io/fededlv`, `IMAGE_SUFFIX=` vacío, `IMAGE_TAG=$CI_COMMIT_SHORT_SHA`, `C-33`) y `envs/*.env` con permisos `600`, `docker login` en la EC2 enviando `$DOCKERHUB_TOKEN_RO` por `stdin` desde el runner, `docker compose pull`, `docker compose up -d --remove-orphans`, `docker logout` y limpieza en `after_script`.
4. **Implementar `verify-production` (`C-20`, `C-25`, `C-31`):**
   - Configurado con `environment: { name: production, action: verify }` (o consumiendo `EC2_IP` desde artifact `dotenv` exportado por `deploy-production`, `C-25`).
   - Verifica con `curl -k --retry 10 --retry-delay 6 --retry-all-errors` los 6 endpoints en `https://$EC2_IP` (`/` y los 5 `/api/*` verificados contra [`web/nginx/nginx.conf`](web/nginx/nginx.conf), `C-31`) y ejecuta la **prueba negativa del puerto 80** (`http://$EC2_IP:80` debe fallar).
5. **Prueba de Rollback Real (`C-17`):**
   - Durante una sesión de AWS, probar el botón de Rollback en **Operate → Environments → production** hacia el commit anterior y capturar la evidencia.

**Criterio de cierre de la Fase 4:** El circuito completo `CI → Staging → Promote (fededlv, sin :latest) → Production (AWS EC2) → Verify` y el Rollback funcionan de punta a punta.

---

## Fase 5: Evidencia Empírica, Mediciones en la Misma Fecha, Documentación Integral y ADRs

**Objetivo:** Realizar la medición oficial Antes/Después el mismo día con la misma base de Trivy escaneando `fededlv/<servicio>:parte1` (o los digests registrados en `docs/evidencia/parte1-digests.md`) contra las imágenes de la Parte 2, medir la ganancia real del DAG frente a una corrida en serie, consolidar las capturas en una misma sesión de AWS y completar toda la documentación y ADRs.

### Tareas Paso a Paso
1. **Medición Oficial "Antes vs. Después" en la Misma Fecha (`C-29`, `C-30`, `C-36`):**
   - Dado que la base de vulnerabilidades de Trivy cambia a diario, **escanear el mismo día, con la misma versión de Trivy y la misma base de vulnerabilidades (`trivy --version`) las 7 imágenes de la Parte 1 preservadas como `docker.io/fededlv/<servicio>:parte1` (o por sus digests registrados en `docs/evidencia/parte1-digests.md`) contra las 7 imágenes de la Parte 2** (`C-30`, `C-36`).
   - Registrar en la tabla comparativa **"Parte 1 vs. Parte 2"** de `SEGURIDAD.md` la fecha exacta del escaneo, la versión de la base de datos de Trivy y la referencia a `docs/evidencia/parte1-digests.md`, y reemplazar los marcadores `[COMPLETAR EN FASE 5]` en la Pregunta 2 y en el guion de la demo (`C-29`).
2. **Medición de Duración del Pipeline con DAG frente a Corrida en Serie (`C-29`):**
   - Medir la duración real del pipeline con el grafo paralelo (`DAG`) y compararla con una corrida en serie (por ejemplo, en una rama de prueba con `needs` encadenados secuencialmente) para respaldar con datos empíricos la respuesta a la Pregunta 3 (`[COMPLETAR EN FASE 5]`).
3. **Prueba controlada de bloqueo ("Pipeline en Rojo"):**
   - En una rama de prueba (`test/security-gate-block`), introducir intencionalmente una violación a la política (ej. un `USER root` en un Dockerfile o un hallazgo de SAST/secreto ficticio), pushear, verificar que el gate correspondiente corta el pipeline en **ROJO** impidiendo el deploy y tomar la captura de pantalla.
4. **Capturas de Producción en una Misma Sesión del Sandbox de AWS:**
   - En una misma sesión de 2 horas, capturar: el grafo del pipeline completo en verde (incluyendo `deploy-production` y `verify-production`), las imágenes publicadas en `$CI_REGISTRY` (`<servicio>-grupo16:<sha>`) y en Docker Hub (`fededlv/<servicio>:<sha>` y `:parte1`), los artifacts descargables, la consola de AWS EC2 y los 5 ABMs funcionando por HTTPS.
5. **Redacción y Actualización de Documentación y ADRs (`C-22`, `C-31`, `C-32`, `C-33`, `C-34`, `C-35`, `C-36`, `C-37`):**
   - Crear `SEGURIDAD.md` en la raíz (herramientas, matriz completa en escalas nativas, tabla de versiones de runtime verificadas en Fase 0 con sus fechas de fin de soporte, tabla Antes/Después medida el mismo día contra `:parte1` / `docs/evidencia/parte1-digests.md` con fecha y versión de DB, excepciones en `.trivyignore.yaml` con fecha de expiración, controles compensatorios verificables, protocolo de rotación de Gitleaks, riesgo del socket Docker compartido en runners, dependencia de los tokens respecto de la cuenta personal `fededlV` en el contexto académico, y tabla de variables protegidas/enmascaradas con alcance por entorno y variables heredadas del grupo de la cátedra).
   - Corregir [`api-pagos/SEGURIDAD.md`](api-pagos/SEGURIDAD.md), [`api-facturas/SEGURIDAD.md`](api-facturas/SEGURIDAD.md), [`api-transacciones/SEGURIDAD.md`](api-transacciones/SEGURIDAD.md), [`web/SEGURIDAD.md`](web/SEGURIDAD.md) y crear `api-tarjetas/SEGURIDAD.md` y `api-tarjetas/ERRORES.md`.
   - Actualizar [`README.md`](README.md) (citando la aclaración de la cátedra, los diagramas de arquitectura multi-entorno y DAG del pipeline, el esquema de nombres de imágenes con `REGISTRY_BASE` e `IMAGE_SUFFIX`, el estado esperado `blocked` en pipelines de `main` hasta accionar `deploy-production`, las mejoras de Parte 1 implementadas, el uso de contexto por servicio, el runbook de sesión y las respuestas ejecutivas para el CTO con todos los marcadores `[COMPLETAR EN FASE 5]` completados).
   - Actualizar [`AWS_EC2.md`](AWS_EC2.md) con los datos de la sesión final y [`ERRORES.md`](ERRORES.md) con los problemas reales resueltos en la Parte 2 (incluyendo el error de Fase 0 `error parsing reference: "/fase0-diag:43298768" is not a valid repository/tag` y su resolución).
   - Crear `docs/adr/ADR-001.md` a `ADR-006.md` (incluyendo en `ADR-002.md` el uso de la cuenta personal `fededlV`, el fallo histórico de `CI_REGISTRY_IMAGE` vacía por tratarse de un registry externo de la cátedra, el esquema `$CI_REGISTRY/<servicio>-$ALUMNO:<tag>` con sufijo obligatorio `-grupo16`, la parametrización con `REGISTRY_BASE` e `IMAGE_SUFFIX`, la preservación de `:parte1` y la eliminación de `:latest` en `promote-images`, `C-31` a `C-36`), y crear **`docs/adr/ADR-007.md`** en caso de haberse activado la puerta de decisión de conectividad SSH en la Fase 0 (`C-37`).

---

## Fase 6: Preparación y Ensayo de la Sprint Demo (10 Minutos ante el CTO)

**Objetivo:** Preparar el material visual de apoyo en el repositorio y ensayar la presentación ejecutiva cronometrada bajo las reglas estrictas del enunciado.

### Tareas Paso a Paso
1. **Crear el material de apoyo en el repositorio (`DEMO_CTO.md` / slides, `C-29`, `C-31`):**
   - Estructurado en los 4 bloques de la Parte VI.2 de la especificación con todas las métricas reales medidas en la Fase 5.
   - En el **Bloque 4**, dado que un pipeline completo no entra en 2 minutos, mostrar **la última ejecución completa ya terminada** (y sus reportes descargables) y, como mucho, **relanzar en vivo únicamente el job `verify-production`** (`C-31`).
2. **Validación del Plan B y Ensayo Cronometrado:**
   - Verificar que todas las capturas y el entorno de Staging estén listos como respaldo y realizar al menos 2 ensayos cronometrados con los 4 integrantes asegurando un tiempo total entre **8:00 y 8:45 minutos** (máximo absoluto: 10:00 minutos).

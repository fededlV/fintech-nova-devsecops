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
| 0.3 Tokens de Docker Hub | ✅ Cerrada | Login con `--password-stdin` probado con ambos tokens y tokens cargados en GitLab (2026-11-08) |
| 0.4 Versiones de runtime | ✅ Cerrada | Tabla I.4 y correcciones de la sección 1 |
| 0.5 Ramas, variables y token | ✅ Cerrada | Ver detalle abajo y la sección 8 |
| 0.6 Pipeline de diagnóstico | ✅ Cerrada | Pipeline verde con `a8247d4`. Resultados en la sección 7 |
| 0.7 Puerta del puerto 22 hacia AWS | ✅ Cerrada | `GATE PORT 22 = PASS`; `ADR-007` aceptado. **Falta:** borrar la EC2 de prueba (sección 4) |

#### Detalle de la tarea 0.5

- **Hecho:**
  - `develop` está protegida en GitLab.
  - `DB_USER`, `DB_PASSWORD` y `MYSQL_ROOT_PASSWORD` están cargadas con `Environment scope = staging`. Se renombraron desde `STAGING_*` para usar el mismo nombre por entorno (opción A).
  - `GITLAB_API_TOKEN` está guardado en la máquina local, fuera del repositorio.
  - `WEB_HTTPS_PORT=8416` cargada con scope `staging` (2026-11-08).
- **Hallazgo:** el GitLab del LabSys **soporta Environment Scope** en variables. Se descarta el plan B de prefijos `STAGING_*`/`PROD_*`.
- **Pendiente:**
  - Confirmar la protección de `main` y de los tags `v*`.
  - Confirmar la carga de `DOCKERHUB_USER`, `DOCKERHUB_TOKEN_RW` y `DOCKERHUB_TOKEN_RO`.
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

### 4. Infraestructura temporal en AWS (eliminada el 2026-11-08)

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

### 7. Resultados del pipeline de diagnóstico (commit `a8247d4`)

#### Incidentes antes de obtener resultados

1. **Pipeline rechazado por GitLab** (`jobs:diag-registry-seed:script config should be a string or a nested array of strings`). Dos líneas de `script` sin comillas contenían `": "` (`echo "RESULT: ..."`), y YAML las interpretó como un par clave–valor en lugar de texto. yamllint no lo detecta, porque es YAML válido. Corrección: bloques `- |` (commit `a8247d4`). Desde entonces, antes de cada push se valida que todas las entradas de `before_script`, `script` y `after_script` sean strings, o se usa CI Lint.
2. **`diag-aws-gate` falló con `EC2_TEST_IP not available`**: la variable no llegaba al job (estaba `Protected` en una rama sin proteger o tenía un scope distinto de `*`). Se corrigió la configuración de la variable y se reintentó el job.

#### Resultados por job

| Job | Resultado |
|---|---|
| `diag-aws-gate` | IP de salida del laboratorio `200.10.191.20`. TCP 443 `REFUSED` (alcanzable, sin servicio), TCP 22 `OPEN`, handshake SSH OK (`ecdsa-sha2-nistp256`, `ssh-ed25519`). **`GATE PORT 22 = PASS`** |
| `diag-network` | 17 de los 18 endpoints HTTP(S) responden (`200`, `401` o `404`); el restante es el registry, que solo responde con la CA. El registry del laboratorio usa un certificado **autofirmado** (`CN=registry-alumnos.labsis.frc.utn.edu.ar`, vence 2033-06-05): falla con las CA del sistema y responde `401` con `CA_CERTIFICATE`. `docker-alumnos01` resuelve a `172.16.9.31`; TCP 22 `OPEN`, TCP 8416 `REFUSED` |
| `diag-registry-seed` | Push de `$CI_REGISTRY/fase0-diag-grupo16:a8247d45` OK, sin instalar la CA en el daemon |
| `diag-trivy-registry` | Falla sin CA y funciona con `SSL_CERT_FILE` (bundle del sistema más `CA_CERTIFICATE`). Autenticación con `TRIVY_USERNAME`/`TRIVY_PASSWORD` OK. Java DB descargada desde ECR (unos 90 s) |
| `diag-trivy-config` | `docker-compose.yml`: 0 objetivos (Trivy no lo analiza). `web/Dockerfile`: detecta `DS-0002 (HIGH)`, el control positivo esperado |
| `diag-environment-verify` | GitLab `19.3.6`; `CI_ENVIRONMENT_ACTION=verify` (soportado). Rama sin proteger: `CA_CERTIFICATE` llega; `DB_*`, `DOCKERHUB_*` y `WEB_HTTPS_PORT` aparecen `unset`, lo esperable para variables `Protected` o todavía no cargadas |
| `diag-staging-vm` | Usuario `deployer-dds` (`uid=1001`, grupo `docker`), `HOME` escribible, `~/devops` existe. Puertos 8416 a 8420 libres. Docker 29.0.2, Compose v2.40.3, 4 CPU, 16 GB de RAM. **Disco `/` al 100% (72 MB libres)**. `docker login` desde la VM OK, sin CA |

#### Decisiones derivadas

- `WEB_HTTPS_PORT=8416` (scope `staging`).
- `scan-images` arma un bundle de CA propio del job con `CA_CERTIFICATE` y exporta `SSL_CERT_FILE`. Los jobs de Docker no instalan la CA.
- `iac-misconfig` usa `trivy config` solo sobre los Dockerfiles; la política de Compose queda en `scripts/validate-compose-policy.sh`.
- `ADR-007` aceptado: despliegue por SSH directo. Mejora posible: limitar el puerto 22 del Security Group de producción a `200.10.191.20/32`.

#### Bloqueante abierto

- **Disco lleno en `docker-alumnos01`.** El grupo no limpia recursos ajenos en la VM compartida. Hay que consultar a la cátedra antes de la Etapa A (`ESPECIFICACION.md` → *Preguntas abiertas* §1.5).

#### Próximos pasos actualizados

1. `[YO]` Borrar la EC2 de prueba, su Security Group y la variable `EC2_TEST_IP`.
2. `[YO]` Consultar a la cátedra por el disco de `docker-alumnos01`.
3. `[YO]` Confirmar la protección de `main` y de los tags `v*` y cargar las variables `DOCKERHUB_*` (tarea 0.5). `WEB_HTTPS_PORT=8416` ya está cargada.
4. `[YO]` Probar `docker login --password-stdin` con los dos tokens de Docker Hub (tarea 0.3).
5. Push de `docs/fase0-resoluciones` y MR hacia `develop`.

## Sesión 2026-11-08 — Cierre de la Fase 0

### 8. Tareas cerradas

- **0.3:** `docker login --password-stdin` funciona con `DOCKERHUB_TOKEN_RW` y `DOCKERHUB_TOKEN_RO`.
- **0.5:** `main`, `develop` y los tags `v*` están protegidos. Cargadas: `DOCKERHUB_USER`, `DOCKERHUB_TOKEN_RW`, `DOCKERHUB_TOKEN_RO` y `WEB_HTTPS_PORT=8416` (scope `staging`), además de las variables de base de datos de la sesión anterior.
- El MR !8 (`docs/fase0-resoluciones` → `develop`) fue mergeado (`dbc17d0`).
- **La Fase 0 queda `Completada`.**

### 9. Respuesta de la cátedra sobre el disco de `docker-alumnos01`

> "Ese server es el servidor donde se deployan, no los runner. Lo checkeamos, prueban deployar nomás porque ese no es el runner."

Interpretación: el disco lleno no bloquea el plan, porque los docentes lo revisan. Pero la medición del 100% se tomó en el propio servidor de despliegue: el runner `ssh-docker-alumnos01` ejecuta dentro de `docker-alumnos01`, y su `hostname` coincide con ese nombre (aparece enmascarado igual en `diag-network` y en `diag-staging-vm`). Si el espacio no se libera, el `docker compose pull` de `deploy-staging` va a fallar.

Medidas acordadas:
1. Antes de la Etapa A, volver a correr `diag-staging-vm` (o `df -h` en la VM) para confirmar que hay espacio.
2. `deploy-staging` comprueba el espacio libre antes del `pull` y falla con un mensaje claro si no alcanza.
3. El grupo no borra imágenes ni volúmenes ajenos.

### 10. Pendientes

- ✅ La EC2 de prueba, su Security Group y la variable `EC2_TEST_IP` fueron eliminados (confirmado el 2026-11-08).
- La rama `test/fase0-diagnostico` se conserva hasta la nueva medición del disco y después se borra (no se mergea).
- Próximo paso: Fase 1, empezando por la tarea 1.1 (medición de referencia local).

## Sesión 2026-11-09 — Nueva medición del disco antes de la Etapa A

### 11. Disco de `docker-alumnos01`

Se reejecutó el job `diag-staging-vm` del pipeline de `test/fase0-diagnostico`:

| Dato | 2026-11-07 | 2026-11-09 |
|---|---|---|
| Tamaño de `/dev/sda1` | 48 GB | 79 GB |
| Libre | 72 MB | 30 GB |
| Uso | 100% | 61% |

Docker `29.0.2`, Compose `v2.40.3`, 4 CPU y 16 GB de RAM sin cambios. `docker login` desde la VM sigue funcionando sin CA.

Conclusión: la cátedra amplió el disco y el bloqueante queda resuelto. `deploy-staging` igual comprueba el espacio libre antes del `pull` (mínimo 2048 MB), porque la VM es compartida y se puede volver a llenar. La rama `test/fase0-diagnostico` ya no hace falta y se puede borrar.

## Sesión 2026-11-09 — Primer pipeline de la Etapa A en `develop`

### 12. Resultado y corrección

- El pipeline del MR !16 (`build-images` y `scan-images` de `web`) terminó en verde.
- En `develop` (commit `30aa49a`) falló `deploy-staging`. Todas las validaciones de variables pasaron, así que las variables `Protected` con alcance `staging` llegan al job. El bloque del chequeo de disco terminó con `exit 1` sin imprimir nada.
- **Causa:** el runner ejecuta el script con `errexit` y `pipefail`. Si `df` falla sobre el directorio que informa `docker info`, la asignación `free_mb=$(df ... | awk ...)` devuelve error y el shell corta antes de llegar al fallback y al `echo`. Se reprodujo localmente con `bash -eo pipefail` y el mismo síntoma.
- **Corrección:** cada medición queda protegida y registrada en el log (ruta informada por el daemon, error de `df` si lo hay, ruta finalmente medida). Si no se puede medir ninguna ruta, el job falla con un mensaje explícito.
- **Hallazgo adicional:** el log muestra `Missing gitlab-runner. Artifacts downloading is disabled.` El executor SSH de `docker-alumnos01` no maneja artifacts, así que se descarta el `dotenv` como plan alternativo para pasar `WEB_HTTPS_PORT` a `verify-staging` (corregido en `docs/ESPECIFICACION.md` Parte V.1.C).


## Sesión 2026-11-10 — Etapa A en verde en `develop`

### 13. Resultado

Pipeline de `develop` tras el merge del MR !17 (commit `80d7d1a`): `build-images`, `scan-images`, `deploy-staging` y `verify-staging` de `web` en verde. `verify-staging` informó `RESULT: / -> 200` contra `docker-alumnos01:8416`.

### 14. Hallazgos

- **Variables con alcance `staging` en `verify-staging`:** el job declara `environment: { name: staging, action: verify }` y recibe `WEB_HTTPS_PORT`. Queda cerrada la comprobación pendiente de la Parte V.1.C y no hace falta quitarle el alcance a la variable.
- **Disco medido por `deploy-staging`:** el daemon de `docker-alumnos01` usa `userns-remap` (`DockerRootDir` = `/var/lib/docker/231072.231072`), que `deployer-dds` no puede leer, así que `df` sobre esa ruta falla. El chequeo mide entonces `$HOME`, que está en el mismo sistema de archivos `/dev/sda1`: 30194 MB libres, por encima del mínimo de 2048 MB.
- **Runners:** los dos runners del proyecto informan el mismo *system ID* (host `cicd-alumnos`).

### 15. Pendientes

- Las tareas 2.2 y 3.2 siguen abiertas: sus criterios exigen los 7 servicios y los 6 endpoints (Etapa B).
- Próximo paso: Etapa B. Antes de ampliar la matriz, escanear localmente las otras 6 imágenes con los flags del gate (`db` parte de una línea base con CVEs `CRITICAL`/`HIGH` con parche).

## Sesión 2026-11-11 — Evidencia de la tarea 2.2 (Etapa B)

### 16. Pipelines de referencia

- Rama protegida `develop`, commit `8031485`: [pipeline 16570](https://labsys.frc.utn.edu.ar/gitlab/desarrollo-y-operaciones-devops/tps-2026/grupo-16/tp2026-grupo16/-/pipelines/16570), con `build-images` (x7) y `scan-images` (x7) en verde.
- Merge Request !32 (rama no protegida, commit `c69ffc0`): [pipeline 16568](https://labsys.frc.utn.edu.ar/gitlab/desarrollo-y-operaciones-devops/tps-2026/grupo-16/tp2026-grupo16/-/pipelines/16568), con `build-images` (x7) y `scan-images` (x7) en verde.

### 17. Comprobaciones del criterio de la tarea 2.2

| Comprobación | Evidencia (pipeline 16570) | Resultado |
|---|---|---|
| Imagen candidata publicada con el esquema plano | `build-images: [web]` publica `$CI_REGISTRY/web-grupo16:8031485c` con `digest: sha256:ffe7fe86bfc28f627938da4f8ba43c09528ed71d85aebebfd38a1567044bf63e` | Cumple |
| Reejecutar `build-images` sobre un SHA existente no cambia el digest | Retry de `build-images: [web]` (job `106890`): informa `already exists; reusing it without rebuilding`, no ejecuta `docker build` ni `docker push`, y el `docker rmi` del `after_script` muestra el mismo digest `sha256:ffe7fe86…bf63e` | Cumple |
| Etiquetas locales eliminadas en `after_script` | En ambas corridas: `docker logout` de `$CI_REGISTRY` y de Docker Hub, `Untagged: …/web-grupo16:8031485c`, `Deleted: sha256:16a6d6d4…` y `rm -rf "$DOCKER_CONFIG"` | Cumple |
| `scan-images` de `api-facturas` no descarga las bases por segunda vez | Job `106631`, Trivy `0.75.0` con `--image-src remote`. Paso A: descarga `trivy-db` (02:55:11Z a 02:56:37Z) y `trivy-java-db` (02:56:47Z a 02:58:43Z). Paso B (`--skip-db-update --skip-java-db-update`): empieza a las 02:58:49Z y termina a las 02:58:50Z sin ninguna línea `Downloading` | Cumple |
| Gate de `api-facturas` | Paso B: 0 vulnerabilidades `CRITICAL`/`HIGH` en `alpine 3.24.4` y en `app/api-facturas.jar` | Cumple |
| Artifacts descargables | `reports/: found 3 matching artifact files and directories`, subida `201 Created`; `reports/trivy-image-api-facturas.json` y `.txt` descargados desde la interfaz de GitLab | Cumple |

### 18. Hallazgo: `build-images` usa pull anónimo en la rama protegida

- **Síntoma:** en `develop` (pipeline 16570), `build-images: [web]` imprime `INFO: Pipeline en rama no protegida; usando pull anónimo de imágenes base`. Según `docs/ESPECIFICACION.md` (Parte V.3.A, tabla maestra de variables), en una rama protegida el job debe autenticarse en Docker Hub con `DOCKERHUB_TOKEN_RO`.
- **Causa:** `DOCKERHUB_USER` y `DOCKERHUB_TOKEN_RO` están cargadas en GitLab con alcance de entorno `staging`, no `*`. `build-images` no declara `environment:`, así que GitLab no le entrega variables con alcance de entorno y el login condicional toma la rama del pull anónimo. La especificación es correcta; la desviación está en la configuración de la interfaz de GitLab.
- **Impacto:** los jobs terminan en verde, pero las imágenes base se descargan con el cupo anónimo de Docker Hub y el camino autenticado nunca se ejecutó en CI. `promote-images` y `deploy-production` (Fase 4) necesitan estas mismas variables fuera del entorno `staging`.
- **Corrección (`[YO]`):** cambiar a `*` el alcance de entorno de `DOCKERHUB_USER` y `DOCKERHUB_TOKEN_RO`, y revisar el de `DOCKERHUB_TOKEN_RW`.
- **Verificación pendiente:** un Retry no sirve, porque con la imagen ya publicada el job termina antes del login. Hace falta un commit nuevo en `develop`: el log de `build-images` debe mostrar dos `Login Succeeded` (registry del laboratorio y Docker Hub) y no debe mostrar el mensaje de pull anónimo.

### 19. Verificación del punto 18 en `develop`

- **Corrección aplicada (`[YO]`, 2026-11-11):** alcance de entorno de `DOCKERHUB_USER` y `DOCKERHUB_TOKEN_RO` cambiado de `staging` a `*`.
- **Commit nuevo en `develop`:** `42efea2` (merge del MR de `fix/db-util-linux-cve`, pipeline 16601).
- **Evidencia:** `build-images: [web]` (job `106943`) muestra dos `Login Succeeded`, el del registry del laboratorio y el de Docker Hub dentro del bloque condicional, y ya no imprime el mensaje de pull anónimo. BuildKit pide los tokens autenticados (`[auth] library/node:pull token for registry-1.docker.io`, `[auth] library/nginx:pull token for registry-1.docker.io`). El `after_script` cierra las dos sesiones y borra el tag local.
- **Digest:** la imagen `web-grupo16:42efea26` tiene el mismo digest `sha256:ffe7fe86…bf63e` que `8031485c`, porque el contenido de `web/` no cambió.

Con esto se cumple el criterio completo de la tarea 2.2.

### 20. Gate de `db` en rojo sin cambios en el repositorio

El pipeline del MR !33 (commit `75c6dd7`, solo documentación) falló en `scan-images: [db]` por `CVE-2026-53613` (`util-linux`), publicado en la base de Trivy después del pipeline 16570. Se corrigió en `2a4a815` (merge `42efea2`). Detalle en [`docs/evidencia/etapa-b-prescan/README.md`](etapa-b-prescan/README.md#remediación-posterior-al-cierre-db-2026-11-11).

### 21. Pendientes

- `trivy convert` informa `No enabled scanners found. Summary table will not be displayed`: revisar el contenido de `reports/trivy-image-<servicio>.txt`.
- Tarea 3.2: push a `main` en verde y prueba de fallo forzado de `docker compose pull`. *(Resuelto el 2026-11-11, ver §22-25.)*

## Sesión 2026-11-11 — Evidencia de la tarea 3.2 (Etapa B en `main`)

### 22. Pipeline de referencia en `main`

- Rama protegida `main`, commit `7b8367d` (merge de `develop`): [pipeline 16616](https://labsys.frc.utn.edu.ar/gitlab/desarrollo-y-operaciones-devops/tps-2026/grupo-16/tp2026-grupo16/-/pipelines/16616), con `deploy-staging` y `verify-staging` en verde.
- El contenido de `main` en ese commit es idéntico al de `develop` (`3dbaed0`): ambos apuntan al mismo árbol de Git.
- El MR de `develop` a `main` se mergeó con squash (`f94755f`), por lo que los commits de `develop` no quedaron como ancestros de `main`. Para que el próximo MR a `main` no tenga conflictos, la rama `docs/cierre-tarea-3.2` incluye un merge de `main` en `develop` que no cambia contenido.

### 23. Comprobaciones del criterio de la tarea 3.2

| Comprobación | Evidencia | Resultado |
|---|---|---|
| `deploy-staging` en verde en `ssh-docker-alumnos01` | Pipeline 16616, job `107112`: `docker compose pull` descarga las 7 imágenes `…/<servicio>-grupo16:7b8367d0`; `docker compose up -d --remove-orphans --wait` termina con los 7 contenedores `Healthy`; `docker compose ps` muestra los 7 en `Up (healthy)` y solo `web` publica un puerto (`8416->443`); `cleanup-old-images.sh 3` informa `removed 0 ref(s), skipped 0` | Cumple |
| Sesión del registry cerrada en el camino normal | Mismo job: `docker logout "$CI_REGISTRY"` después del `pull` y otra vez en `after_script` (`Removing login credentials`) | Cumple |
| `verify-staging` en verde con los 6 endpoints | Pipeline 16616: `RESULT: / -> 200`, `/api/clientes -> 200`, `/api/pagos -> 200`, `/api/facturas -> 200`, `/api/transacciones -> 200`, `/api/tarjetas -> 200` contra `https://docker-alumnos01:8416` | Cumple |
| Entorno `staging` activo en GitLab Environments | Confirmado por `[YO]` en la interfaz de GitLab después del pipeline 16616 | Cumple |
| Fallo forzado de `docker compose pull`: no queda credencial en `$DOCKER_CONFIG` | Punto 24 | Cumple |
| Fallo forzado de `docker compose pull`: el job no deja credencial en la configuración de Docker del usuario de la VM | Punto 24; ver el hallazgo del punto 25 | Cumple para el job |

### 24. Prueba de fallo forzado de `docker compose pull`

- **Método:** rama descartable `test/diag-pull-failure` (commit `5488701`, MR !37, [pipeline 16619](https://labsys.frc.utn.edu.ar/gitlab/desarrollo-y-operaciones-devops/tps-2026/grupo-16/tp2026-grupo16/-/pipelines/16619), **no se mergea**) con un único job `diag-pull-failure` en `ssh-docker-alumnos01`. El job usa `DOCKER_CONFIG: /tmp/docker-config-$CI_JOB_ID`, hace login con `--password-stdin` y ejecuta `docker compose pull` con `IMAGE_TAG=no-existe-$CI_JOB_ID` en un directorio temporal con otro nombre de proyecto Compose, sin tocar el stack de staging. El `after_script` ejecuta las mismas dos líneas que `deploy-staging` (`docker logout "$CI_REGISTRY" || true` y `rm -rf "$DOCKER_CONFIG"`) y después informa el estado. Del archivo `~/.docker/config.json` solo se leen metadatos (fecha de modificación, tamaño y cantidad de entradas), nunca el contenido.
- **Resultado (job `107153`, en rojo como se esperaba):**
  - Antes del fallo: `Login Succeeded` y `CHECK: after login, the job-scoped config.json exists and is not empty (credential present)`.
  - Fallo: `manifest for …/api-clientes-grupo16:no-existe-107153 not found: manifest unknown`; el script termina ahí y no llega a ningún `docker logout` propio. <!-- gitleaks:allow -->
  - `after_script`: `Removing login credentials for …`, `AFTER: CI_JOB_STATUS=failed`, `RESULT: DOCKER_CONFIG dir -> removed`, `RESULT: user-level Docker config unchanged by this job (before = after = mtime=1794347074 size=119)`, `RESULT: containers of the scratch project -> 0`.
- **Conclusión:** cuando `docker compose pull` falla, el `after_script` de `deploy-staging` elimina la credencial del job y el job no escribe en la configuración de Docker del usuario de la VM.

### 25. Hallazgo: `~/.docker/config.json` preexistente en la cuenta compartida `deployer-dds`

- **Síntoma:** el job `107153` informa `RESULT: ~/.docker/config.json -> exists, mtime=1794347074 size=119, auth entries=1`. El archivo existía antes del login del job (`BEFORE: … mtime=1794347074 size=119`) y el job no lo modificó.
- **Fecha del archivo:** `mtime=1794347074` corresponde al 2026-11-10 18:44:34 (UTC-3).
- **Origen:** no determinado. Todas las versiones de nuestros jobs en `ssh-docker-alumnos01` (desde `6944a5c`, diagnóstico de Fase 0) definen un `DOCKER_CONFIG` propio del job, por lo que ninguno escribe en `~/.docker/`. La cuenta `deployer-dds` es compartida con otros grupos. No se leyó el contenido del archivo, así que no se sabe a qué registry ni a qué usuario pertenece la entrada.
- **Acción:** no se borra ni se modifica, porque no es un archivo del grupo. Se informa a la cátedra (`[YO]`).

Con esto se cumple el criterio de la tarea 3.2. El archivo preexistente del punto 25 queda registrado como hallazgo ajeno al pipeline del grupo.

## Sesión 2026-11-13 — Evidencia de la tarea 2.3 (Etapa C, 7 controles estáticos)

### 26. Pipeline de referencia en `develop`

- **Commit:** `c1ef7ed` (merge del MR !48), pipeline **16705**, en verde.
- **Gates:** `lint-yaml` (!40), `lint-dockerfiles` (!41), `lint-code` (!42), `secret-detection` (!43), `sast-semgrep` (!45), `sca-dependencies` con su job previo `resolve-maven-deps` (!47) e `iac-misconfig` (!48). Todos en el stage `static`, con `needs: []` (salvo `sca-dependencies`, que espera a `resolve-maven-deps` por `E-03`), sin `allow_failure`, y listados en los `needs:` de `build-images`.

### 27. Reports del pipeline 16705

Se descargaron los 4 artifacts y se revisó su contenido:

| Report | Resultado |
|---|---|
| `reports/gitleaks.json` | `[]`: 0 leaks. |
| `reports/semgrep-sast.json` | Semgrep `1.100.0`: 0 `ERROR`, 18 `WARNING`, 1 `INFO`; 2 errores de parseo parcial en scripts bash, que no bloquean. |
| `reports/trivy-sca.json` | 5 objetivos: `api-clientes/requirements.txt` (5 paquetes), `api-facturas/pom.xml` (74), `api-pagos/package-lock.json` (80), `api-tarjetas/packages.lock.json` (1) y `api-transacciones/go.mod` (3). Sin `CRITICAL` ni `HIGH`; quedan 2 `MEDIUM` y 1 `LOW`. `web` no aparece porque solo tiene `devDependencies`. |
| `reports/trivy-iac.json` | Los 7 Dockerfiles con 26 checks aprobados y 1 fallido: `DS-0026` (`LOW`, sin instrucción `HEALTHCHECK`; los healthchecks están en `docker-compose.yml`). |

Los 74 paquetes de `pom.xml` son la misma cifra que da el modo online. Sin el repositorio local de `resolve-maven-deps` serían 4, así que Trivy resolvió las dependencias desde los POM del artifact y, con `--offline-scan`, no consultó Maven Central (sin `429`, `E-03`).

### 28. Control en rojo

- **Cambio:** rama descartable `test/tarea-2.3-red-control` (`c222f6e`) que baja `Werkzeug` a `2.3.7` en `api-clientes/requirements.txt` (CVE-2024-34069, `HIGH`, corregido en `3.0.3`).
- **Resultado (pipeline 16709, MR descartable):** `sca-dependencies` en rojo y `build-images` en `skipped`: ninguna imagen se construyó desde ese commit. El MR se cierra sin mergear.

Con esto se cumple el criterio de la tarea 2.3.

## Sesión 2026-11-14 — Evidencia de la tarea 4.1 (`promote-images` y tags `v*`)

### 29. Pipeline del tag `v1.0.0`

- **Tag:** `v1.0.0` (anotado) sobre `5f4493b`, el merge de `develop` en `main` (MR !53), cuyo pipeline de `main` ya había construido y promovido las imágenes `:5f4493b0`. `CI_COMMIT_SHORT_SHA` tiene 8 caracteres en LabSys, así que los tags de imagen usan `5f4493b0`, no los 7 caracteres que muestra `git`.
- **Resultado:** [pipeline 16777](https://labsys.frc.utn.edu.ar/gitlab/desarrollo-y-operaciones-devops/tps-2026/grupo-16/tp2026-grupo16/-/pipelines/16777) en verde (36 jobs). En `build-images: [web]` (job `110111`): `…/web-grupo16:5f4493b0 already exists; reusing it without rebuilding.`

### 30. Comprobaciones del criterio de la tarea 4.1

Digests leídos de la API pública de Docker Hub (primeros 12 caracteres) a las 12:18 UTC, antes de que `promote-images` publicara `:v1.0.0`, y otra vez al terminar el pipeline 16777:

| Servicio | `:5f4493b0` antes | `:5f4493b0` después | `:v1.0.0` |
|---|---|---|---|
| `web` | `cb353c8f8276` | `cb353c8f8276` | `cb353c8f8276` |
| `db` | `9be44c237df1` | `9be44c237df1` | `9be44c237df1` |
| `api-clientes` | `24d4bc6e5ff7` | `24d4bc6e5ff7` | `24d4bc6e5ff7` |
| `api-pagos` | `5769f5399f4f` | `5769f5399f4f` | `5769f5399f4f` |
| `api-facturas` | `a807479adb08` | `a807479adb08` | `a807479adb08` |
| `api-transacciones` | `ebc6a8a7512b` | `ebc6a8a7512b` | `ebc6a8a7512b` |
| `api-tarjetas` | `b498fee335a4` | `b498fee335a4` | `b498fee335a4` |

| Comprobación | Evidencia | Resultado |
|---|---|---|
| `promote-images` (x7) en verde en `main` tras `verify-staging` | [Pipeline 16770](https://labsys.frc.utn.edu.ar/gitlab/desarrollo-y-operaciones-devops/tps-2026/grupo-16/tp2026-grupo16/-/pipelines/16770) de `main` sobre `5f4493b` (merge del MR !53) | Cumple |
| Las 7 imágenes existen como `docker.io/fededlv/<servicio>:$CI_COMMIT_SHORT_SHA` y `:$CI_COMMIT_TAG` | Tabla anterior | Cumple |
| No se publicó `:latest` | Ningún repositorio de los 7 tiene el tag `latest` | Cumple |
| `:parte1` intacto | Mismos digests que en [`parte1-digests.md`](parte1-digests.md) | Cumple |
| El digest de `:<sha>` no cambia con el pipeline del tag | Tabla anterior: antes = después = `:v1.0.0` | Cumple |
| Un tag sobre un commit sin imagen candidata hace fallar `build-images` | Punto 32 | Cumple |

### 31. Primer intento de la prueba negativa (inválido)

- **Tag:** `v0.0.0-no-candidate` sobre `cae41ea`, el merge de `develop` en la rama `feat/tarea-4.1-promote-images`. Se eligió suponiendo que ese commit nunca se había construido.
- **Resultado:** [pipeline 16781](https://labsys.frc.utn.edu.ar/gitlab/desarrollo-y-operaciones-devops/tps-2026/grupo-16/tp2026-grupo16/-/pipelines/16781) en verde. `build-images` informó `…/web-grupo16:cae41ea9 already exists; reusing it without rebuilding.`
- **Causa:** `build-images` y `scan-images` no tienen `rules`, así que corren también en los pipelines de MR. Solo `deploy-staging`, `verify-staging` (`.staging-rules`) y `promote-images` excluyen `merge_request_event`. El pipeline 16766 del MR !51 ya había construido las 7 imágenes candidatas de `cae41ea`.
- **Efectos colaterales:** el pipeline 16781 volvió a desplegar staging con `cae41ea` y publicó `:cae41ea9` y `:v0.0.0-no-candidate` en los 7 repositorios de Docker Hub. No hubo daño: `cae41ea` y `5f4493b` tienen el mismo árbol de Git (`3ff2bbd`), y esos tags apuntan a los mismos digests que `:v1.0.0`.
- **Pendiente (`[YO]`):** borrar los tags de Git `v0.0.0-no-candidate` y `v0.0.0-no-candidate-2` (están protegidos, así que se borran desde Code → Tags) y, si se decide, los tags `:cae41ea9` y `:v0.0.0-no-candidate` de Docker Hub.

### 32. Prueba negativa válida

- **Método:** commit vacío `4d6311a` creado en `HEAD` desacoplado sobre `5f4493b`, sin rama, y publicado solo a través del tag `v0.0.0-no-candidate-2`. Ningún pipeline de rama ni de MR lo construyó.
- **Resultado:** [pipeline 16787](https://labsys.frc.utn.edu.ar/gitlab/desarrollo-y-operaciones-devops/tps-2026/grupo-16/tp2026-grupo16/-/pipelines/16787) en rojo, como se esperaba. Los 7 `build-images` fallan; en `web` (job `110260`): `ERROR: …/web-grupo16:4d6311ab does not exist. A v* tag must point to a commit already built by a branch pipeline.` `deploy-staging`, `verify-staging` y los 7 `promote-images` quedan en `skipped`, y Docker Hub no tiene ningún tag `:v0.0.0-no-candidate-2`.

### 33. Hallazgo: un tag `v*` puede promover un commit de un MR sin mergear

- **Situación:** la condición de `build-images` para un tag `v*` es que exista la imagen candidata `$CI_REGISTRY/<servicio>-grupo16:<sha>`. Como los pipelines de MR también construyen candidatas (punto 31), basta con que un commit haya pasado por un MR, aunque nunca se haya mergeado ni aprobado. Un tag `v*` sobre ese commit lo despliega en staging y lo publica en Docker Hub como release; con la Fase 4, también dispararía `deploy-production`.
- **Lo que hoy lo mitiga:** los tags `v*` están protegidos (tarea 0.5), así que solo los integrantes con permiso pueden crearlos. Además, el commit sí pasó por los controles estáticos y por `scan-images` en el pipeline del MR. Lo que no está garantizado es que el commit esté en `main`.
- **Mejora posible (no implementada, decisión del equipo):** en los pipelines de tag, comprobar antes de promover que el commit es ancestro de `main` (por ejemplo, `git merge-base --is-ancestor "$CI_COMMIT_SHA" origin/main` después de un `git fetch origin main`) y fallar si no lo es.
- **Para el informe:** documentar este riesgo y su mitigación actual en la sección de seguridad del pipeline.

Con esto se cumple el criterio de la tarea 4.1.

## Sesión 2026-11-14 — Tarea 4.2 (`scripts/actualizar-variables-sesion.sh`)

### 34. Script y ejecución real

- **Script:** [`scripts/actualizar-variables-sesion.sh`](../../scripts/actualizar-variables-sesion.sh), commit `2307c76`, mergeado en `develop` en `d15bb07` (MR !55). Uso: `./scripts/actualizar-variables-sesion.sh <NUEVA_EC2_IP> <RUTA_VOCKEY_PEM>` con `GITLAB_API_TOKEN` exportada en la terminal (nunca en el repositorio).
- **Comportamiento:** `PUT /projects/24777/variables/:key` con `filter[environment_scope]=production`; si GitLab responde `404`, crea la variable con `POST`. Ambas variables quedan `Protected` y sin `Masked`; `SSH_PRIVATE_KEY` con `variable_type=file`. Al final relee `EC2_IP` y falla si no coincide con la IP recibida. El token se envía desde un archivo de cabecera temporal (no aparece en la línea de comandos) y la salida no muestra ni el token ni la clave. La API está bajo `https://labsys.frc.utn.edu.ar/gitlab/api/v4` (GitLab del LabSys publicado en `/gitlab`).
- **Prueba automatizada:** [`scripts/tests/actualizar-variables-sesion.test.sh`](../../scripts/tests/actualizar-variables-sesion.test.sh), 26 comprobaciones contra un mock local de la API: validación de argumentos y token (exit 2, sin requests), actualización (`200`), creación ante `404` (`201`), contenido exacto de la clave, alcance `staging` intacto, `401` (exit 1), relectura distinta (exit 1) y GitLab inaccesible (exit 1).
- **Ejecución real (2026-11-14, sesión del Sandbox con IP `23.22.182.103`):**

  ```text
  EC2_IP (production): HTTP 201 Created
  SSH_PRIVATE_KEY (production): HTTP 201 Created
  Verificado: EC2_IP (production) = 23.22.182.103
  ```

  Las dos variables no existían todavía con alcance `production`, por lo que se ejercitó el camino de creación (`POST`). En las sesiones siguientes se actualizan con `PUT` (`HTTP 200 OK`).

### 35. Falso positivo de `secret-detection` en el MR !55

- **Síntoma:** el primer pipeline del MR (commit `c63194f`) falló en `secret-detection`: regla `private-key` en `scripts/tests/actualizar-variables-sesion.test.sh`, línea 24.
- **Causa:** el test escribía una clave PEM falsa con el encabezado y el cierre literales (`-----BEGIN RSA PRIVATE KEY-----`). Gitleaks detecta la forma del bloque, no si la clave es real.
- **Corrección:** el encabezado se arma en tiempo de ejecución con `printf`, de modo que el código fuente nunca contiene el bloque completo. Como el job ejecuta `gitleaks git --log-opts=HEAD` (revisa todo el historial alcanzable), un commit correctivo encima no alcanzaba: se reescribió el commit (`c63194f` → `2307c76`) y se hizo force-push de la rama del MR, sin mergear. Verificado antes del push con gitleaks `v8.30.1` sobre un clon de una sola rama: `no leaks found`.

Con esto se cumple el criterio de la tarea 4.2.

## Sesión 2026-11-14 — Tarea 4.3 (`deploy-production` y `verify-production`)

### 36. Despliegue y verificación en producción

- **Implementación:** commit `4ff377a`, mergeado en `develop` en `8e72f0d` (MR !57) y en `main` en `ea674f4` (MR !58). Detalle en `docs/ESPECIFICACION.md`, Parte V.2.C (nota "Implementación (Tarea 4.3)").
- **Sesión del Sandbox:** EC2 Amazon Linux 2023 con IP `23.22.182.103`, variables cargadas con `scripts/actualizar-variables-sesion.sh` (§34).
- **Pipeline:** [pipeline 16829](https://labsys.frc.utn.edu.ar/gitlab/desarrollo-y-operaciones-devops/tps-2026/grupo-16/tp2026-grupo16/-/pipelines/16829) de `main` (`ea674f40`). Tras `promote-images` (x7) el pipeline quedó `blocked`, como se esperaba, hasta accionar `deploy-production`.
- **`deploy-production` (job 111070, verde):** preflight `SSH_OK`; aprovisionamiento `INFO: Docker 25.0.18, Docker Compose 2.40.3`; los 7 contenedores `grupo16-production-*` quedan `healthy` con `docker.io/fededlv/<servicio>:ea674f40`, y solo `web` publica `0.0.0.0:443->443/tcp`. Cierre del job: `INFO: registry credentials in /root/.docker/config.json on the EC2: 0; job config dir present: no`.
- **`verify-production` (job 111071, verde), artifact `reports/verify-production.log`:**

  ```text
  RESULT: / -> 200
  RESULT: /api/clientes -> 200
  RESULT: /api/pagos -> 200
  RESULT: /api/facturas -> 200
  RESULT: /api/transacciones -> 200
  RESULT: /api/tarjetas -> 200
  OK: Puerto 80 cerrado correctamente
  ```

### 37. Prueba negativa: fallo forzado de `docker compose pull`

- **Método:** se relanzó `deploy-production` desde la UI con la variable de job `CI_COMMIT_SHORT_SHA=deadbeef` (las variables de un job manual tienen precedencia sobre las predefinidas), sin cambiar el pipeline.
- **Resultado (job 111072, rojo como se esperaba):** `Login Succeeded` con la configuración propia del job (`/tmp/docker-config-111072/config.json`); `docker compose pull` falla con `manifest for fededlv/api-tarjetas:deadbeef not found: manifest unknown` y el job termina con `exit code 1`. El `after_script` informa `INFO: registry credentials in /root/.docker/config.json on the EC2: 0; job config dir present: no`: el token no queda en la EC2.
- **Disponibilidad:** como el `pull` va antes del `up`, el stack desplegado no se tocó. Comprobado después de la prueba: `https://23.22.182.103/` y `/api/clientes` responden `200`.

### 38. Hallazgo: un despliegue fallido deja el `.env` de la EC2 con el tag nuevo

- **Situación:** el job copia `.env` y `envs/` a `~/tp-grupo16/` antes del `pull`. En la prueba del punto 37, el `.env` de la EC2 quedó con `IMAGE_TAG=deadbeef` aunque los contenedores siguen con `ea674f40`.
- **Impacto:** ninguno mientras nadie ejecute `docker compose` a mano en la EC2 (los reinicios usan la política `restart` de cada contenedor, no el `.env`). Un `docker compose up` manual fallaría. El siguiente `deploy-production` correcto vuelve a escribir el `.env`.
- **Mejora posible (no implementada, decisión del equipo):** copiar el bundle a un directorio temporal y reemplazar `~/tp-grupo16/` recién cuando el `pull` termine bien.

Con esto se cumple el criterio de la tarea 4.3.

## Sesión 2026-11-16 — Tarea 4.4 (Rollback desde GitLab Environments)

### 39. Nueva sesión del Sandbox: IP vieja y token revocado

- **Primer intento (job 111306, pipeline 16838, rojo):** `deploy-production` sobre `5680fb14` (merge `develop` → `main` con el cierre de la tarea 4.3) falla en el preflight con `ssh: connect to host 23.22.182.103 port 22: Operation timed out`. La variable `EC2_IP` seguía con la IP de la sesión anterior: el job corta con el mensaje esperado y el `after_script` borra la clave igual.
- **Script de sesión:** `scripts/actualizar-variables-sesion.sh` devolvió `HTTP 401: {"error":"invalid_token","error_description":"Token was revoked. You have to re-authorize from the user."}`. El `GITLAB_API_TOKEN` guardado había sido revocado; se generó uno nuevo y el script actualizó `EC2_IP` (`54.198.162.112`) y `SSH_PRIVATE_KEY` con alcance `production`.
- **Lección para el informe:** antes de accionar `deploy-production` en cada sesión nueva hay que correr el script, y el token de la API de GitLab es una dependencia más de la sesión (si se revoca o vence, el script falla con `401` antes de tocar nada).

### 40. Despliegue de un segundo commit en producción

- **`deploy-production` (job 112705, pipeline 16838, verde):** reintento del job 111306 con las variables nuevas; los 7 servicios quedan `healthy` con `docker.io/fededlv/<servicio>:5680fb14`.
- **`verify-production` (job 111307, verde):** los 6 endpoints HTTPS responden `200` y el puerto `80` está cerrado.
- Con esto el entorno `production` tiene dos commits desplegados con éxito (`ea674f40` y `5680fb14`), condición necesaria para el Rollback.

### 41. Rollback a `ea674f40`

- **Método:** Operate → Environments → `production` → Rollback sobre el despliegue de `ea674f40`. GitLab vuelve a ejecutar el job `deploy-production` del pipeline 16829 con las variables actuales del proyecto (la IP nueva).
- **Resultado (job 112706, pipeline 16829, verde):** los 7 contenedores `grupo16-production-*` quedan `healthy` con `docker.io/fededlv/<servicio>:ea674f40`; `ea674f40` queda como despliegue actual del entorno.
- **Alcance de la verificación:** el Rollback vuelve a ejecutar solo el job de despliegue, no `verify-production`; la prueba funcional es el `healthcheck` de los 7 servicios dentro del job.
- **Capturas:** `capturas/parte2/production-environments-rollback.jpg` (historial del entorno) y `capturas/parte2/deploy-production-112706-passed.jpg` (job en verde). Las capturas de la EC2, la advertencia TLS y las imágenes de esa sesión se reemplazaron por el juego completo de la Tarea 5.4, tomado en una única sesión (§44).

Con esto se cumple el criterio de la tarea 4.4 y se completa la Fase 4.

### 42. Timeout de Trivy en `scan-images [api-facturas]`

- **Situación:** en la medición de la Tarea 5.2, el pipeline 16963 (rama `test/pipeline-dag`, `bfce1287`) terminó en rojo solo por `scan-images [api-facturas]` (job 112843, 470 s): `WARN Provide a higher timeout value` y `FATAL ... failed to analyze layer ... context deadline exceeded`. Los otros 6 scans pasaron en unos 345 s.
- **Causa:** los 7 jobs descargan la DB de Trivy a la vez (11:12:14 a 11:16:04 en el log). Después, Trivy descarga la Java DB dentro del escaneo de `api-facturas`, la única imagen con JAR (11:16:20 a 11:18:43), y ese tiempo cuenta contra el `--timeout` por defecto de 5 minutos.
- **Corrección:** `TRIVY_TIMEOUT: 15m` en `scan-images`, para el reporte y para el gate. No cambia qué se escanea ni la política del gate.

## Sesión 2026-11-16 — Prueba controlada de bloqueo (Tarea 5.3)

### 43. "Pipeline en rojo" ante una configuración insegura

- **Rama descartable:** `test/security-gate-block`, nunca mergeada. `05fb76d` agrega a `workflow:rules` solo esa rama (sin MR); `7c974f3` es la violación intencional: borra `USER nginx` de `web/Dockerfile`, así que el contenedor de NGINX, el único expuesto en `:443`, correría como `root`.
- **Prueba local previa:** `trivy config --misconfig-scanners dockerfile --severity CRITICAL,HIGH --ignorefile .trivyignore.yaml --exit-code 1 .` con `aquasec/trivy:0.75.0` informa `DS-0002 (HIGH)` en `web/Dockerfile` y sale con `exit 1`; sobre `develop` el `Dockerfile` tiene `USER nginx`.
- **Resultado ([pipeline 16984](https://labsys.frc.utn.edu.ar/gitlab/desarrollo-y-operaciones-devops/tps-2026/grupo-16/tp2026-grupo16/-/pipelines/16984), `7c974f3d`, rojo):** dos controles distintos detectan el mismo problema:
  - `iac-misconfig` (job 113197): `web/Dockerfile` con `Failures: 1 (HIGH: 1, CRITICAL: 0)`, `DS-0002 (HIGH): Specify at least 1 USER command in Dockerfile with non-root user as argument`. Los otros 6 `Dockerfile` dan 0.
  - `sast-semgrep` (job 113194): `dockerfile.security.missing-user.missing-user` en `web/Dockerfile` (`1 Code Finding`).
  - Los otros 11 jobs de la etapa `static` pasan. Los 7 `build-images` y los 7 `scan-images` quedan en `skipped`: ninguna imagen se construye desde ese commit, así que no hay nada que escanear, promover ni desplegar.

## Sesión 2026-11-16 — Capturas integrales de Producción (Tarea 5.4)

### 44. Una sola sesión del Sandbox para toda la evidencia de Producción

- **Motivo:** las capturas de las Tareas 4.3 y 4.4 venían de dos sesiones distintas del Sandbox (la de la Tarea 4.3 y la de la 4.4, IP `54.198.162.112`). Cada sesión crea una cuenta y una instancia nuevas, así que se rehicieron todas en una sola. Las capturas viejas de `capturas/parte2/` (EC2, Docker Hub, `$CI_REGISTRY`, pipeline 16829, TLS y ABM) se borraron; quedan solo las del Rollback (§41) y la del pipeline en rojo (§43).
- **Instancia:** `i-06122946b026b03ec` (`tp-devops-2026-ec2`, `t3.medium`, `us-east-1a`), IP pública `32.201.1.30`, lanzada a las 19:04:41 (UTC−3). Security Group `devops-tp-https` (`sg-0c5276b83df3262b2`): `22/TCP` solo desde `200.10.191.20/32` (IP de salida del laboratorio, ADR-007) y `443/TCP` público; el puerto `80` no tiene regla de entrada.
- **Pipeline ([16993](https://labsys.frc.utn.edu.ar/gitlab/desarrollo-y-operaciones-devops/tps-2026/grupo-16/tp2026-grupo16/-/pipelines/16993), `main`, `8c87f4ce`, verde, 38 jobs):** `deploy-staging` 113493 y `verify-staging` 113494; `promote-images` 113495 a 113501; `deploy-production` 113502 (accionado a mano, 22:09:44 a 22:13:10 UTC, después del arranque de la instancia) y `verify-production` 113503. La API de GitLab informa `status: success` y los 38 jobs en `success`.
- **Detalle:** las dos capturas del grafo (`5.4-pipeline-16993-passed-*.png`) muestran la insignia `Blocked` porque la página se abrió antes de accionar `deploy-production` y no se recargó; los jobs se ven en verde, y las capturas de artifacts y de `build-images` muestran el pipeline como `Passed`.
- **Capturas (28, todas con sufijo `-32-201-1-30`):**
  - EC2: `5.4-ec2-summary`, `5.4-ec2-networking`, `5.4-ec2-security`.
  - Pipeline: `5.4-pipeline-16993-passed-1` y `-2`; artifacts descargables: `5.4-pipeline-16993-artifacts-1` a `-3`.
  - `$CI_REGISTRY`: log de `build-images` de los 7 servicios (`5.4-ci-registry-build-<servicio>`).
  - Docker Hub: los 7 repositorios de `fededlv` con el tag `8c87f4ce` (`5.4-dockerhub-<servicio>`).
  - HTTPS: advertencia del certificado autofirmado (`5.4-tls-warning`) y los 5 ABM con la URL `https://32.201.1.30` visible (`5.4-web-<entidad>`).

Con esto se cumple el criterio de la tarea 5.4.

### 45. Cierre de la documentación entregable (Tarea 5.5)

- **Merges:** MR !67 (`docs/tarea-5.5-documentacion`) a `develop` en `3d086a0`; MR !69 (`develop` → `main`) en `c134979`. El pipeline del MR !69 ([17059](https://labsys.frc.utn.edu.ar/gitlab/desarrollo-y-operaciones-devops/tps-2026/grupo-16/tp2026-grupo16/-/pipelines/17059)) terminó en verde.
- **Pipeline de `main` ([17078](https://labsys.frc.utn.edu.ar/gitlab/desarrollo-y-operaciones-devops/tps-2026/grupo-16/tp2026-grupo16/-/pipelines/17078), `c134979e`):** los 7 `scan-images` (jobs 114887 a 114893) fallaron con `script_failure` porque Trivy no pudo escribir la DB en `/tmp`: el disco del runner compartido `runner-without-dind` estaba lleno (esa misma noche el pipeline 17090 del MR !70 falló por la misma causa, con `runner_system_failure`). Es un problema de infraestructura, no del repositorio. Reintentados con el runner libre (jobs 115096 a 115102), los 7 pasaron; `deploy-staging` (114894), `verify-staging` (114895) y `promote-images` (114896 a 114902) corrieron recién después, respetando los `needs:`. `deploy-production` (114903) queda manual y no se accionó: la Tarea 5.5 es solo documentación y no requiere una sesión del Sandbox.
- **Criterio:** en `main`, `SEGURIDAD.md`, `README.md`, `ERRORES.md`, `AWS_EC2.md` y `docs/adr/ADR-001.md` a `ADR-007.md` no contienen `[COMPLETAR EN FASE 5]` ni `[VERIFICAR]` (búsqueda con `git show origin/main:<archivo> | grep`, 0 coincidencias en los 11 archivos).
- **Mejora identificada:** las 7 descargas paralelas de la DB de Trivy contribuyen a llenar el disco del runner; descargarla una sola vez y compartirla entre los scans queda como mejora posible.

Con esto se cumple el criterio de la tarea 5.5 y se cierra la Fase 5.

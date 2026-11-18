# Seguridad en el Pipeline y en la Arquitectura — FinTech Nova (Grupo 16)

## 1. Herramientas de Seguridad Elegidas y Justificación

Cada control cubre un riesgo distinto y corre en el pipeline de GitLab antes de construir una imagen (etapa `static`) o antes de publicarla (etapa `scan`). Todas las imágenes de herramientas están fijadas a una versión exacta.

| Riesgo | Herramienta | Imagen en el pipeline | Job | Por qué esta herramienta |
|---|---|---|---|---|
| Credenciales en el código o en el historial | Gitleaks | `zricethezav/gitleaks:v8.30.1` | `secret-detection` | Revisa todos los commits (`GIT_DEPTH: 0`), no solo el árbol actual, y redacta los valores en el log (`--redact`). |
| Vulnerabilidades en el código propio | Semgrep | `semgrep/semgrep:1.100.0` | `sast-semgrep` | Un solo motor para las 6 tecnologías del stack (Python, JavaScript, Java, Go, C#, NGINX) con los paquetes `p/default` y `p/owasp-top-ten`, sin cuenta ni token. |
| Malas prácticas en los `Dockerfile` | Hadolint | `hadolint/hadolint:v2.15.1-alpine` | `lint-dockerfiles` | Reglas específicas de Dockerfile (`DL3002` usuario root, `DL3006` imagen sin tag) con umbral configurable en `.hadolint.yaml`. |
| Configuración insegura de contenedores | Trivy `config` + `scripts/validate-compose-policy.sh` | `aquasec/trivy:0.75.0` | `iac-misconfig`, `lint-yaml` | Trivy audita los 7 `Dockerfile` (por ejemplo, `DS-0002`); como no analiza `docker-compose.yml`, un script propio aplica las reglas del TP sobre el Compose. |
| Dependencias vulnerables | Trivy `fs` | `aquasec/trivy:0.75.0` | `sca-dependencies` | Misma herramienta y misma política que el escaneo de imágenes, para `requirements.txt`, `package-lock.json`, `pom.xml`, `go.mod` y `packages.lock.json`. |
| Vulnerabilidades en las imágenes | Trivy `image` | `aquasec/trivy:0.75.0` | `scan-images` | Distingue CVE con y sin parche (`--ignore-unfixed`) y permite excepciones con vencimiento (`.trivyignore.yaml`). Escanea desde el registry, no desde el daemon compartido. |
| Inventario de componentes de cada imagen (SBOM) | Trivy `image --format cyclonedx` | `aquasec/trivy:0.75.0` | `scan-images` | Genera el SBOM CycloneDX de la candidata en el mismo job que la escanea, sin otra herramienta ni otra descarga de la imagen (mejora M-01, ver §1.1). |
| Headers de seguridad ausentes en la aplicación desplegada | OWASP ZAP Baseline (DAST pasivo) | `zaproxy/zap-stable:2.17.0` | `dast-staging` | Prueba la aplicación ya desplegada en Staging, no el código: detecta lo que ningún control estático ve, como la falta de headers en las respuestas de NGINX (mejora M-02, ver §1.2). |
| Errores de sintaxis y estilo | Linters del stack y `yamllint` | `pipelinecomponents/yamllint:0.35.0` e imágenes oficiales de cada lenguaje | `lint-code`, `lint-yaml` | `flake8`, ESLint, `mvn test-compile`, `gofmt` + `go vet`, `dotnet format` + `dotnet build -warnaserror`. |

Usar Trivy en tres frentes (imágenes, dependencias y configuración) deja una sola base de vulnerabilidades, un solo formato de excepciones y una sola versión que mantener. La versión `0.75.0` y las demás se verificaron en la Fase 0 (`docs/ESPECIFICACION.md` §1.4 y §5.1).

### 1.1. Supply Chain: SBOM CycloneDX por Imagen (Mejora M-01)

Cada job `scan-images` publica `reports/sbom-<servicio>.cdx.json`, el inventario de componentes (paquetes del sistema operativo y de cada lenguaje) de la imagen candidata `$CI_REGISTRY/<servicio>-grupo16:<sha>`, en formato CycloneDX JSON. Sirve para responder ante un CVE nuevo qué imágenes contienen la librería afectada sin volver a escanear.

- **Solo inventario:** con `--format cyclonedx`, Trivy no busca vulnerabilidades; esas siguen en `reports/trivy-image-<servicio>.json` y en el gate.
- **Control:** si el archivo falta, está vacío o no declara `"bomFormat": "CycloneDX"`, el job falla. No hay `allow_failure`.
- **Alcance:** describe la candidata del registry del laboratorio. En `db` y `api-clientes` el digest del manifiesto publicado en Docker Hub difiere del de la candidata, pero el `ImageID` y las capas son idénticos (`docs/MEJORAS.md` §7.2), así que el inventario es el mismo.
- **Retención:** 30 días, como el resto de los artifacts de `scan-images`.

Diseño y criterios de aceptación en [`docs/MEJORAS.md`](docs/MEJORAS.md) §2.

### 1.2. DAST: Baseline de OWASP ZAP contra Staging (Mejora M-02)

El job `dast-staging` corre `zap-baseline.py` contra `https://docker-alumnos01:$WEB_HTTPS_PORT` después de `verify-staging`, en `main`, `develop` y tags `v*`. Es pasivo: un spider de 1 minuto (`-m 1`) y reglas que solo leen las respuestas, sin ataques activos sobre la VM compartida. Producción no se escanea.

- **Política versionada (`zap-rules.tsv`, decisión `D-01`):** `10020` (anti-clickjacking), `10021` (`X-Content-Type-Options`), `10035` (HSTS) y `10036` (header `Server` con versión) en `FAIL`; `10038` (CSP) y el resto en `WARN`. Con `-I`, los `WARN` no fallan el job y un `FAIL` sale con `exit 1`.
- **Remediación:** `web/nginx/nginx.conf` envía `X-Content-Type-Options: nosniff`, `X-Frame-Options: DENY` y `Strict-Transport-Security: max-age=86400` en todas las respuestas, incluidas las de las APIs; `server_tokens off;` ya cubría `10036`. HSTS usa 1 día y no 1 año porque el certificado es autofirmado: si alguien lo instala como confiable, el host queda forzado a HTTPS durante todo el `max-age` (`docs/MEJORAS.md` §3.3).
- **Bloqueo (decisión `D-02`):** `promote-images` tiene `needs: [verify-staging, dast-staging]`. Una regla `FAIL` deja la imagen en Staging y no llega a Docker Hub ni a Producción.
- **Reportes:** `reports/zap-report.html` y `reports/zap-report.json`, también cuando el job falla, con retención de 30 días.
- **Verificado en local (2026-11-17):** con los headers, `FAIL-NEW: 0, WARN-NEW: 6, PASS: 62` y `exit 0`; con la imagen `web:8c87f4ce` (sin headers), `FAIL-NEW: 3` (`10020`, `10021`, `10035`) y `exit 1`.
- **Verificado en CI (2026-11-18):** pipeline `17281` de `develop` en verde (`FAIL-NEW: 0`); control en rojo en `17286`, donde quitar `X-Content-Type-Options` dio `FAIL-NEW: 1` (`10021`) y dejó los 7 `promote-images` en `skipped`. Evidencia en [`docs/evidencia/mejoras/m02-dast/`](docs/evidencia/mejoras/m02-dast/README.md).
- **El job corre como root:** en `runner-without-dind`, los archivos de la imagen de ZAP figuran con dueño remapeado (`166536`) y ningún usuario del contenedor puede escribir en `/zap` (pipelines `17263` y `17269`). Root solo aplica al contenedor descartable del escáner, no a las imágenes del stack.
- **Limitación conocida, carrera sobre Staging:** `resource_group: staging` serializa solo `deploy-staging`. Si otro pipeline despliega Staging mientras `dast-staging` (o `verify-staging`) está corriendo, el escaneo pierde el destino y falla (`Connection refused`, pipeline `17284`). Falla cerrado: no se promueve nada, pero hay que relanzar. Mitigación: no mergear a `develop` mientras corre un pipeline que usa Staging.

Diseño y criterios de aceptación en [`docs/MEJORAS.md`](docs/MEJORAS.md) §3.

## 2. Matriz de Políticas del Pipeline ante Vulnerabilidades (Escalas Nativas)

La tabla resume lo que bloquea y lo que solo informa cada control. Cada herramienta usa su propia escala de severidad: no se traducen a una escala común.

| Control | Escala nativa | Bloquea (`exit 1`) | Solo informa (artifact) |
|---|---|---|---|
| Gitleaks | Hallazgo sí/no | Cualquier secreto en el árbol o en el historial | — |
| Semgrep | `ERROR`, `WARNING`, `INFO` | `ERROR` (`--severity ERROR --error`) | Todos los niveles en `reports/semgrep-sast.json` |
| Hadolint | `error`, `warning`, `info`, `style` | `error` y `warning` (`failure-threshold: warning`) | `info` y `style` |
| Trivy `image` | `CRITICAL` a `UNKNOWN` | `CRITICAL` y `HIGH` con parche, salvo excepción vigente en `.trivyignore.yaml` | Reporte completo en `reports/trivy-image-<servicio>.json` |
| Trivy `fs` | `CRITICAL` a `LOW` | `CRITICAL` y `HIGH` con parche | Reporte completo |
| Trivy `config` | `CRITICAL` a `LOW` | `CRITICAL` y `HIGH` | `reports/trivy-iac.json` |
| `validate-compose-policy.sh` | Regla cumplida o no | Puertos publicados fuera de `web`, puerto `80`, `privileged`, `network_mode: host`, `:latest`, falta de `restart`, límites o `healthcheck` | — |
| Linters y `yamllint` | Error o advertencia | Error de sintaxis, tipos o formato obligatorio | — |
| OWASP ZAP Baseline (`dast-staging`) | Acción por regla en `zap-rules.tsv` (`FAIL`, `WARN`, `INFO`, `IGNORE`) | Reglas `FAIL` (`10020`, `10021`, `10035`, `10036`): bloquea `promote-images` y Producción | `WARN` (incluida CSP `10038`) en `reports/zap-report.html` y `.json` |

Ningún job de seguridad tiene `allow_failure: true`. Un control en rojo deja en `skipped` a `build-images` y a todo lo que viene después, así que no se construye, publica ni despliega ninguna imagen de ese commit. Verificado en los pipelines 16709 (`sca-dependencies`) y 16984 (`iac-misconfig` y `sast-semgrep`), ver §4.3.

## 3. Relevamiento de Versiones de Runtime y Ciclo de Vida (EOL)

### 3.1. Tabla de Versiones de Runtime Verificadas

Versiones relevadas en la Fase 0 contra las fuentes oficiales. Regla: ninguna versión con fin de soporte anterior a la defensa (2026-11-20).

| Servicio | Parte 1 | Parte 2 (etapa final) | Fin de soporte | Fuente |
|---|---|---|---|---|
| `web` | `node:20-alpine` → `nginx:alpine` (sin tag) | `node:24-alpine` → `nginx:1.30-alpine` | Node 24: 2028-04-30; NGINX 1.30: ~abril 2027 | [Node.js](https://nodejs.org/en/about/previous-releases), [NGINX](https://nginx.org/en/download.html) |
| `api-pagos` | `node:20-alpine` | `node:24-alpine` | 2028-04-30 | [Node.js](https://nodejs.org/en/about/previous-releases) |
| `api-transacciones` | `golang:1.22` → `alpine` (sin tag) | `golang:1.27-alpine` → `alpine:3.24` | Go 1.27: hasta Go 1.29 (~agosto 2027); Alpine 3.24: 2028-06-01 | [Go](https://go.dev/doc/devel/release), [Alpine](https://alpinelinux.org/releases/) |
| `api-tarjetas` | `dotnet/sdk:8.0` → `aspnet:8.0` | `dotnet/sdk:10.0` → `aspnet:10.0` | 2028-11-14 | [.NET](https://dotnet.microsoft.com/en-us/platform/support/policy/dotnet-core) |
| `api-facturas` | `maven:3.9-eclipse-temurin-21` → `eclipse-temurin:21-jre` | `maven:3.9-eclipse-temurin-21` → `eclipse-temurin:21-jre-alpine` | Java 21 LTS: 2029 o más | [Adoptium](https://adoptium.net/support/) |
| `api-clientes` | `python:3.11-slim` | `python:3.12-slim` | Octubre 2028 | [Python](https://devguide.python.org/versions/) |
| `db` | `mariadb:11.8.9-ubi9` | `mariadb:11.8.9-ubi9` (sin cambio: último parche de la serie LTS 11.8) | 2030 | [MariaDB](https://mariadb.org/) |

En la Fase 1 (Tarea 1.4) los 7 `Dockerfile` pasaron a estas versiones, con usuario no root y `LABEL com.fintechnova.grupo=grupo16`. Efecto medido: §4.2.

### 3.2. Trade-off sobre `apk/apt upgrade` frente a Fijación por Digest

Decisión del 2026-11-12 (ver `docs/ESPECIFICACION.md` Parte I.4): la etapa final de los 7 `Dockerfile` aplica todas las actualizaciones de seguridad del SO, y `build-images` pasa `SECURITY_PATCH_DATE` para invalidar una vez por día la capa de actualización en el caché del daemon compartido. Se acepta perder determinismo entre builds de fechas distintas a cambio de que un CVE del SO con parche no bloquee el pipeline hasta que se publique un tag nuevo de la imagen base. La trazabilidad se mantiene porque cada SHA corresponde a una única imagen inmutable que pasa por `scan-images` antes de desplegarse.

Evidencia de que la decisión funciona: el 2026-11-13 `scan-images [db]` falló sin cambios en `db` por `perl-DBI`, y la actualización completa del SO lo resolvió en el build siguiente. El límite del enfoque aparece cuando el parche no llegó al repositorio de la base (caso `krb5-libs` de UBI, §5.1): ahí ninguna actualización lo instala y solo queda la excepción con vencimiento.

## 4. Evolución de Vulnerabilidades: Medición Oficial "Antes vs. Después"

### 4.1. Metodología y Línea Base (`:parte1` / `docs/evidencia/parte1-digests.md`)

La línea base "Antes" son las 7 imágenes `docker.io/fededlv/<servicio>:parte1`, resguardadas el 2026-11-06 y fijadas por digest en [`docs/evidencia/parte1-digests.md`](docs/evidencia/parte1-digests.md). La política de tags impide moverlas o sobrescribirlas, así que la medición se puede repetir.

La medición oficial (Tarea 5.1, 2026-11-16) escanea en una misma corrida las 7 `:parte1` y las 7 imágenes de la Parte 2 publicadas por el pipeline, con `aquasec/trivy:0.75.0` y la misma DB para las dos versiones (la segunda corrida reutiliza la DB descargada: `TRIVY_REUSE_DB=1`). Las imágenes se leen del registry por digest (`--image-src remote`). Comandos y condiciones: [`docs/evidencia/fase5-antes-despues/`](docs/evidencia/fase5-antes-despues/README.md).

Una medición de referencia anterior (2026-11-09, [`docs/evidencia/fase1-linea-base/`](docs/evidencia/fase1-linea-base/README.md)) no sirve para comparar: con la DB de una semana después, las mismas imágenes `:parte1` muestran más hallazgos (`db` pasa de 71 a 100 `C+H` con parche).

### 4.2. Tabla Comparativa de Hallazgos (Parte 1 vs. Parte 2 — Misma Fecha y Versión de DB)

Medición del 2026-11-16 con `aquasec/trivy:0.75.0` y la misma DB para las dos versiones (`UpdatedAt 2026-11-16 07:10:39 UTC`). Antes: `docker.io/fededlv/<servicio>:parte1`, fijadas por digest. Después: `docker.io/fededlv/<servicio>:5680fb14`, publicadas por el pipeline 16838 de `main` y desplegadas en producción. Condiciones, digests y comandos en [`docs/evidencia/fase5-antes-despues/`](docs/evidencia/fase5-antes-despues/README.md).

Vulnerabilidades únicas (`ID` + paquete + versión). "C+H con parche" es lo que evalúa el gate de `scan-images` antes de `.trivyignore.yaml`.

| Servicio | SO base (antes → después) | CRITICAL | HIGH | MEDIUM | LOW | Total | C+H con parche |
|---|---|---:|---:|---:|---:|---:|---:|
| `web` | alpine 3.24.2 → alpine 3.24.4 | 1 → 0 | 17 → 0 | 11 → 0 | 44 → 0 | 73 → 0 | **18 → 0** |
| `db` | redhat 9.8 → redhat 9.9 | 2 → 0 | 106 → 22 | 461 → 291 | 128 → 102 | 699 → 415 | **100 → 14** |
| `api-clientes` | debian 13.3 → debian 13.7 | 7 → 0 | 123 → 47 | 215 → 98 | 138 → 66 | 491 → 216 | **83 → 0** |
| `api-pagos` | alpine 3.23.4 → alpine 3.24.4 | 1 → 0 | 29 → 0 | 30 → 1 | 35 → 0 | 95 → 1 | **30 → 0** |
| `api-facturas` | ubuntu 26.04 → alpine 3.24.4 | 9 → 0 | 42 → 0 | 110 → 0 | 53 → 0 | 215 → 0 | **51 → 0** |
| `api-transacciones` | alpine 3.24.2 → alpine 3.24.4 | 1 → 0 | 28 → 0 | 38 → 0 | 4 → 1 | 72 → 1 | **29 → 0** |
| `api-tarjetas` | debian 12.15 → ubuntu 24.04 | 7 → 0 | 127 → 0 | 173 → 18 | 156 → 5 | 471 → 23 | **28 → 0** |
| **Total** | | 28 → 0 | 472 → 69 | 1038 → 408 | 558 → 174 | 2116 → 656 | **339 → 14** |

- Las 7 imágenes de la Parte 1 fallarían el gate. En la Parte 2 las 7 lo pasan: los 14 `HIGH` con parche restantes son `krb5-libs` en `db`, cubiertos por la excepción temporal de §5.1.
- Los demás `HIGH` (47 en `api-clientes`, 8 en `db`) no tienen parche publicado y quedan fuera del gate por `--ignore-unfixed` (§5.2).

### 4.3. Evidencia de Bloqueo del Pipeline ("Pipeline en Rojo")

Prueba controlada del 2026-11-16 en la rama descartable `test/security-gate-block` (nunca mergeada): el commit `7c974f3` borra `USER nginx` de `web/Dockerfile`, de modo que NGINX, el único servicio expuesto en `:443`, correría como `root`.

| Control | Job | Hallazgo | Resultado |
|---|---|---|---|
| `iac-misconfig` (Trivy `config`) | 113197 | `DS-0002 (HIGH)`: falta un `USER` no root en `web/Dockerfile` | Rojo (`exit 1`) |
| `sast-semgrep` (Semgrep) | 113194 | `dockerfile.security.missing-user.missing-user` en `web/Dockerfile` | Rojo |
| `build-images` (x7) y `scan-images` (x7) | — | — | `skipped`: no se construye ninguna imagen |

El [pipeline 16984](https://labsys.frc.utn.edu.ar/gitlab/desarrollo-y-operaciones-devops/tps-2026/grupo-16/tp2026-grupo16/-/pipelines/16984) termina en rojo y la configuración insegura no llega a ningún registry ni entorno. Dos controles independientes detectan el mismo problema. Captura: [`capturas/parte2/pipeline-16984-security-gate-block.png`](capturas/parte2/pipeline-16984-security-gate-block.png). Detalle en `docs/evidencia/fase0-bitacora.md` §43.

Antes, la Tarea 2.3 había verificado el bloqueo por una dependencia vulnerable: `Werkzeug 2.3.7` en `api-clientes` puso en rojo `sca-dependencies` (pipeline 16709, bitácora §28).

## 5. Gestión de Excepciones y Riesgos Aceptados

### 5.0. Falsos Positivos Auditados de Gitleaks (`.gitleaksignore`)

| Fingerprint | Regla | Justificación |
|---|---|---|
| `f1036a5745083e2b01c426b18bc913947dfaf0c6:docs/evidencia/fase0-bitacora.md:generic-api-key:270` | `generic-api-key` | Línea 270 de la bitácora de la Fase 0: la etiqueta de imagen citada allí no existe y se usó a propósito para provocar un fallo de pull (`manifest unknown`). No es una credencial: la regla se activó por la entropía del sufijo numérico de la etiqueta. Esa etiqueta no se repite aquí para no generar un falso positivo nuevo. Auditado el 2026-11-12. |

El fingerprint incluye el SHA del commit, así que solo cubre el commit original. Para que el falso positivo no reaparezca si ese contenido se reescribe (squash o rebase), la línea lleva además el marcador inline `gitleaks:allow`, que Gitleaks respeta en cualquier commit.

Una credencial real nunca se agrega a `.gitleaksignore`: se revoca, se rota y se corrige el historial según el protocolo de la Parte IV.1.

### 5.1. Excepciones Temporales con Vencimiento (`.trivyignore.yaml`)

Los gates `scan-images`, `sca-dependencies` e `iac-misconfig` leen `.trivyignore.yaml`. Una vulnerabilidad `CRITICAL` o `HIGH` con parche solo puede exceptuarse por uno de estos motivos:

1. **Cambio mayor incompatible:** aplicar el parche exige una migración mayor que no entra en el corto plazo.
2. **Falso positivo demostrado.**
3. **Parche publicado upstream pero ausente del repositorio de la base, con componente ausente** *(agregado el 2026-11-13)*: el arreglo existe en la distribución de origen (por ejemplo, RHEL) pero todavía no en los repositorios de los que actualiza la imagen (por ejemplo, UBI), de modo que la actualización diaria del SO no lo puede instalar, **y** el componente vulnerable no está instalado en la imagen. La entrada se ata al paquete exacto con `purls` (si la versión del paquete cambia, la excepción deja de aplicar) y vence en dos semanas como máximo.

Toda entrada lleva `id`, `statement` y `expired_at`. Al vencer, Trivy vuelve a bloquear. Las vulnerabilidades sin parche no van en este archivo: `--ignore-unfixed` ya las filtra en el gate.

**Excepciones vigentes:**

| Imagen | Paquete | CVE | Motivo | Vence |
|---|---|---|---|---|
| `db` (`mariadb:11.8.9-ubi9`) | `krb5-libs 1.21.1-10.el9_8.1` | 14 `HIGH`: CVE-2026-71199, CVE-2026-71200, CVE-2026-107364, CVE-2026-112315 a CVE-2026-112323, CVE-2026-118380, CVE-2026-119079 | 3 | `2026-11-27` |

Detalle de `krb5-libs` (pipeline 16761, job `scan-images [db]`, 2026-11-13): el arreglo es `1.21.1-10.el9_9.2` de RHEL, pero `ubi-9-baseos-rpms` solo ofrece `el9_8.1`, y un build sin caché con `--pull` y `microdnf upgrade` no encuentra nada que actualizar. Los 14 CVE afectan al KDC y a `kadmind` (DoS y alteración de solicitudes de administración). Ni `krb5-server` ni `krb5-workstation` están instalados: solo está la librería cliente, y MariaDB no corre ningún servicio Kerberos. Verificado en local: el gate pasa con la excepción y vuelve a bloquear si el `purl` no coincide o si la fecha está vencida. Si al vencer la excepción UBI sigue sin publicar el paquete, se vuelve a evaluar con una nueva fecha y nueva evidencia.

**Revisión al vencer:** el día del vencimiento Trivy vuelve a bloquear sin intervención. Antes de esa fecha, el equipo comprueba si el repositorio de la base ya publica el paquete corregido. Si lo publica, se borra la entrada y el build siguiente lo instala. Si no, se renueva con fecha nueva (dos semanas como máximo) y la evidencia actualizada en esta tabla.

### 5.2. Vulnerabilidades sin Parche (`unfixed`) y Controles Compensatorios Verificables

En la medición del 2026-11-16 (§4.2) quedan 55 `HIGH` sin parche publicado y ningún `CRITICAL`:

| Imagen | Paquetes | `HIGH` sin parche |
|---|---|---:|
| `api-clientes` (Debian 13.7) | `util-linux` y sus librerías (`libblkid1`, `libmount1`, `libsmartcols1`, `libuuid1`, `mount`, `login`, `bsdutils`, `liblastlog2-2`) | 47 |
| `db` (UBI 9.9) | `sqlite-libs`, `expat`, `json-glib`, `rsync` | 8 |

`--ignore-unfixed` las deja fuera del gate: bloquearlas pararía todas las entregas sin que exista un parche para aplicar. No van a `.trivyignore.yaml`. Quedan en el reporte completo de cada pipeline (`reports/trivy-image-<servicio>.json`, `when: always`) y, cuando el fabricante publique el arreglo, el gate las bloquea solo hasta que un build nuevo lo instale.

Controles compensatorios, todos verificables en el repositorio:

1. **Red interna aislada:** solo `web` publica un puerto (`"${WEB_HTTPS_PORT:-443}:443"` en `docker-compose.yml`). Las 5 APIs y `db` solo reciben tráfico desde NGINX por la red interna. `scripts/validate-compose-policy.sh` bloquea el pipeline si otro servicio publica puertos.
2. **Usuario no root en los 7 contenedores:** `web` (`USER nginx`), `api-clientes`, `api-facturas` y `api-transacciones` (`USER appuser`), `api-pagos` (`USER node`), `api-tarjetas` (`USER $APP_UID`) y `db` (`USER mysql`). `iac-misconfig` y Semgrep bloquean un `Dockerfile` sin `USER` (pipeline 16984).
3. **Límites de CPU y memoria** en los 7 servicios (`deploy.resources.limits`: `cpus` de `0.25` a `0.5`, `memory` de `128m` a `512m`) y `-Xmx256m` en la JVM de `api-facturas`. Un consumo descontrolado queda dentro del contenedor.
4. **Imágenes runtime sin compiladores:** builds multietapa; la imagen final no lleva `gcc`, `go`, el SDK de .NET, `javac` ni el código fuente.

Ninguno de estos controles depende del TLS del borde: cifrar el canal no impide que una petición válida llegue a una librería vulnerable.

### 5.3. Procedimiento Operativo ante "Pipeline en Rojo sin Cambios de Código"

Un commit que ayer pasó puede fallar hoy en `scan-images` porque la DB de Trivy incorporó un CVE nuevo con parche. Pasó dos veces: `util-linux` en `db` (CVE-2026-53613) y `perl-DBI` en `db` (2026-11-13).

1. Descargar el artifact `reports/trivy-image-<servicio>.json` del job en rojo e identificar el paquete y su `FixedVersion`.
2. **Paquete del SO:** alcanza con un commit nuevo en un día posterior al build anterior. `SECURITY_PATCH_DATE` invalida la capa de actualización una vez por día y el build instala el parche. Si el parche salió el mismo día de un build anterior, esa capa está en caché: esperar al día siguiente.
3. **Dependencia de lenguaje (npm, Maven, pip, NuGet) o imagen base:** el commit nuevo actualiza la versión en el manifiesto o en el `FROM`.
4. En todos los casos hace falta un commit nuevo: `build-images` nunca reconstruye un `$CI_COMMIT_SHORT_SHA` que ya existe (una imagen por SHA).
5. **Solo** si el parche exige una migración mayor, o si no llegó al repositorio de la base y el componente no está instalado, se registra una excepción en `.trivyignore.yaml` con `statement`, `expired_at` cercano y, si corresponde, `purls` (§5.1).

### 5.4. Riesgos Aceptados del Entorno Académico (Repositorios Públicos, Cuenta Personal `fededlV` y Host Key TOFU en Sandbox)

| Riesgo | Por qué se acepta | Cómo se acota |
|---|---|---|
| **Los 7 repositorios de Docker Hub son públicos** (`docker.io/fededlv/<servicio>`, verificado el 2026-11-16) | El plan gratuito de Docker Hub no alcanza para 7 repositorios privados. | Cero secretos en las capas: nada pasa por `--build-arg`, el certificado TLS se genera al arrancar `web` (`web/entrypoint.sh`) y los `.env` se generan en el job de deploy. Gitleaks bloquea credenciales en el código. El repositorio de GitLab es privado. |
| **Docker Hub en una cuenta personal (`fededlV`)** | La cátedra no provee una organización de Docker Hub. | Dos tokens de acceso separados: `DOCKERHUB_TOKEN_RW` solo en `promote-images` y `DOCKERHUB_TOKEN_RO` para los pulls (`build-images` y la EC2). Ambos `Protected` y `Masked`. Al terminar la materia se revocan. |
| **Host key de la EC2 aceptada en el primer contacto (TOFU)** | Cada sesión del Sandbox puede cambiar la IP y la clave del host, y AWS Academy no da otra vía para obtenerla antes de conectarse (`ADR-006`). | `deploy-production` hace `ssh-keyscan` una sola vez por job y después conecta con `StrictHostKeyChecking=yes`: si la clave cambia a mitad del job, la conexión falla. El `after_script` borra `known_hosts` y la clave privada. |
| **Un tag `v*` puede publicar un commit que no está en `main`** (bitácora §33) | `build-images` acepta en un pipeline de tag cualquier commit con imagen candidata, y los MR también construyen candidatas. | Los tags `v*` están protegidos: solo los integrantes con permiso los crean. El commit igual pasó por todos los controles y por `scan-images` en el pipeline del MR. Mejora no implementada: comprobar con `git merge-base --is-ancestor` que el commit pertenece a `main`. |
| **Certificado TLS autofirmado** | No hay dominio propio ni DNS para emitir un certificado público en un Sandbox efímero. | El canal va cifrado; el navegador muestra la advertencia. `verify-production` usa `curl -k` solo para comprobar disponibilidad. |
| **Sin `Content-Security-Policy` en la SPA** (regla ZAP `10038` en `WARN`, mejora M-02) | Una CSP mal ajustada bloquea scripts o estilos de la SPA y exige pruebas funcionales que no entran en esta entrega. | `dast-staging` informa la regla en cada reporte de ZAP; `X-Frame-Options: DENY` cubre el clickjacking y `X-Content-Type-Options: nosniff` el MIME sniffing. Se revisa como trabajo futuro (`docs/MEJORAS.md` §3.3). |

### 5.5. Aislamiento de Credenciales en la VM Compartida `docker-alumnos01`

`docker-alumnos01` es una VM compartida con los demás grupos y `deploy-staging` corre ahí con un runner SSH:

- **Login aislado por job:** `DOCKER_CONFIG=/tmp/docker-config-$CI_JOB_ID`. El login al registry usa `--password-stdin` y el `after_script` hace `docker logout` y borra ese directorio aunque el job falle. Las credenciales nunca quedan en el `~/.docker/config.json` compartido.
- **Archivos de configuración privados:** el job genera `.env` y `envs/*.env` con `umask 077` y `chmod 600`.
- **Nombres propios:** `COMPOSE_PROJECT_NAME=grupo16-staging`, red y volumen con prefijo `grupo16-`, sin `container_name` fijos y puerto propio (`WEB_HTTPS_PORT`, alcance `staging`).
- **Cuenta del sistema compartida:** el runner entra a la VM como `deployer-dds`, usuario que comparten otros grupos. Por eso el aislamiento depende del `DOCKER_CONFIG` por job y no de permisos de archivo. En esa cuenta hay un `~/.docker/config.json` con una credencial ajena al grupo (bitácora §25): no se lee ni se modifica, y se informó a la cátedra. La prueba de fallo forzado de `docker compose pull` (job 107153, bitácora §24) comprobó que el job no escribe en ese archivo y que el `after_script` borra su propia credencial.
- **Limpieza acotada al grupo:** `scripts/cleanup-old-images.sh` solo borra imágenes con `LABEL com.fintechnova.grupo=grupo16` y conserva las 3 últimas por servicio.

## 6. Detección de Secretos y Protocolo de Rotación (Gitleaks)

`secret-detection` corre en todos los pipelines con `gitleaks git --redact --exit-code 1 --log-opts=HEAD` y `GIT_DEPTH: 0`, así que revisa el historial completo además del árbol actual. Un secreto que entró en cualquier commit pone el pipeline en rojo aunque después se haya borrado del archivo. Los falsos positivos auditados están en §5.0.

**Protocolo si aparece una credencial real:**

1. **Revocar primero:** la credencial ya está en el historial de Git, así que se considera expuesta. Se revoca en el proveedor (token de Docker Hub, token de GitLab, contraseña de base de datos) antes de cualquier otra acción.
2. **Rotar:** generar la credencial nueva y cargarla en la variable de GitLab correspondiente (§7.1), con las mismas marcas `Protected` y `Masked`. Un integrante lo hace desde la UI; las contraseñas de base de datos se rotan también en los contenedores redesplegando el entorno.
3. **Sacarla del código:** commit que elimina el valor y lo reemplaza por la variable.
4. **Corregir el historial:** reescribir los commits afectados (`git filter-repo`) y forzar el push con autorización explícita del equipo, porque `main` y `develop` están protegidas. Cada integrante vuelve a clonar.
5. **Registrar el incidente** en la bitácora con fecha, alcance y credencial rotada, sin el valor.

Una credencial real nunca se agrega a `.gitleaksignore`.

## 7. Gestión de Secretos en GitLab CI/CD y Autenticación contra Registries

### 7.1. Tabla de Variables Protegidas, Enmascaradas y por Alcance de Entorno

Variables del proyecto en GitLab (Settings → CI/CD → Variables), relevadas por API el 2026-11-16 (solo metadatos, sin valores):

| Variable | Tipo | `Protected` | `Masked` | Alcance | Jobs que la usan |
|---|---|:---:|:---:|---|---|
| `DOCKERHUB_USER` | Variable | Sí | No | `*` | `build-images`, `promote-images`, `deploy-production` |
| `DOCKERHUB_TOKEN_RW` | Variable | Sí | Sí | `*` | Solo `promote-images` |
| `DOCKERHUB_TOKEN_RO` | Variable | Sí | Sí | `*` | `build-images` (login opcional), `deploy-production` (pull en la EC2) |
| `MYSQL_ROOT_PASSWORD` | Variable | Sí | Sí | `staging` y `production` (valores distintos) | `deploy-staging`, `deploy-production` |
| `DB_USER` | Variable | Sí | Sí | `staging` y `production` | `deploy-staging`, `deploy-production` |
| `DB_PASSWORD` | Variable | Sí | Sí | `staging` y `production` (valores distintos) | `deploy-staging`, `deploy-production` |
| `WEB_HTTPS_PORT` | Variable | Sí | No | `staging` | `deploy-staging`, `verify-staging`, `dast-staging` |
| `EC2_IP` | Variable | Sí | No | `production` | `deploy-production`, `verify-production` |
| `SSH_PRIVATE_KEY` | File | Sí | No (multilínea) | `production` | `deploy-production` |

- **`Protected`:** todas. Solo llegan a pipelines de `main`, `develop` y tags `v*` (protegidos). Un MR desde una rama sin proteger no las recibe: `build-images` hace entonces pull anónimo y lo informa en el log.
- **Alcance por entorno:** las credenciales de base de datos tienen valores distintos para `staging` y `production`, con el mismo nombre. Un job de staging nunca ve las de producción.
- **`EC2_IP` y `SSH_PRIVATE_KEY`** cambian en cada sesión del Sandbox. `scripts/actualizar-variables-sesion.sh` las actualiza por API con alcance `production`; el token de GitLab que usa ese script vive solo en la máquina del integrante, nunca en el repositorio ni en CI.

### 7.2. Variables Heredadas del Grupo de la Cátedra y Esquema de Nombres Planos

El registry del laboratorio es externo (`registry-alumnos.labsis.frc.utn.edu.ar:8443`) y el proyecto no tiene el Container Registry integrado de GitLab. Por eso `CI_REGISTRY`, `CI_REGISTRY_USER`, `CI_REGISTRY_PASSWORD` y `CA_CERTIFICATE` vienen definidas por la cátedra a nivel grupo; el proyecto no las crea ni las modifica. `CI_REGISTRY_IMAGE` no existe en este entorno y no se usa.

Como el registry es compartido por todos los grupos, las imágenes usan nombres planos con sufijo de grupo: `$CI_REGISTRY/<servicio>-grupo16:$CI_COMMIT_SHORT_SHA` (`ALUMNO: grupo16` en `.gitlab-ci.yml`). Todo job que arma un nombre de imagen empieza con `: "${CI_REGISTRY:?...}"` y `: "${ALUMNO:?...}"`, así que una variable faltante corta el job con un mensaje claro en lugar de publicar con un nombre incompleto.

### 7.3. Autenticación con Mínimo Privilegio en Staging y en AWS EC2 (`--password-stdin` y `docker logout`)

- Todos los `docker login` usan `--password-stdin`; ningún token aparece en la línea de comandos ni en el log.
- `build-images`, `scan-images`, `deploy-staging` y `promote-images` usan un `DOCKER_CONFIG` propio del job (`/tmp/docker-config-$CI_JOB_ID`) y lo borran en el `after_script`, junto con `docker logout`, aunque el job falle.
- Cada job recibe el token mínimo: solo `promote-images` tiene el token de escritura de Docker Hub; `build-images` y la EC2 usan el de solo lectura.

En la EC2 (`deploy-production`):

- El token de solo lectura viaja por el `stdin` de una única sesión SSH que hace login, `pull` y `up` con un `DOCKER_CONFIG` temporal (`/tmp/docker-config-$CI_JOB_ID`, modo `700`). Un `trap` hace `logout` y borra ese directorio aunque falle cualquier paso.
- El `after_script` informa cuántas credenciales quedan en `/root/.docker/config.json` de la EC2, sin mostrar el contenido. Resultado en el despliegue real y en la prueba de fallo forzado: `0` (bitácora §36 y §37).
- La clave privada SSH se escribe con `chmod 600` y se borra en el `after_script`, junto con `known_hosts`.

## 8. Seguridad en Runners y Mitigación del Socket Docker Compartido

| Runner | Jobs | Riesgo |
|---|---|---|
| `runner-without-dind` | Controles estáticos, `build-images`, `scan-images`, `promote-images`, `deploy-production` y los `verify-*` | Monta el socket `/var/run/docker.sock` del host del laboratorio, compartido por todos los grupos. |
| `ssh-docker-alumnos01` | Solo `deploy-staging` | Ejecuta comandos en la VM compartida `docker-alumnos01`. |

Mitigaciones del socket compartido:

1. **Las imágenes viajan por el registry, no por el daemon:** `build-images` construye, publica y borra el tag local en el `after_script` (`docker rmi`). `scan-images` y `promote-images` leen la imagen del registry por su nombre completo, así que no dependen de lo que haya en el daemon ni de en qué runner caen.
2. **Ningún secreto en el build:** ni `--build-arg` con credenciales ni secretos copiados a capas. El único `--build-arg` es `SECURITY_PATCH_DATE`, una fecha.
3. **Credenciales del registry aisladas por job** (§7.3): otro job del mismo host no encuentra un `config.json` con sesión iniciada.
4. **Logs sin secretos:** no se usa `CI_DEBUG_TRACE` ni `set -x` en bloques con credenciales.
5. **Contexto de build propio por servicio** (`docker build -f <servicio>/Dockerfile <servicio>/`) y `.dockerignore` en los 7 servicios: al daemon solo llega el directorio del servicio.

## 9. Documentación de Seguridad por Microservicio

| Servicio | Usuario | Imagen final | Notas |
|---|---|---|---|
| `web` | `nginx` | `nginx:1.30-alpine` | Único punto de entrada (`:443`). Certificado autofirmado generado al arrancar; la clave privada no está en la imagen. |
| `api-clientes` | `appuser` | `python:3.12-slim` | SQL parametrizado. Concentra 47 de los 55 `HIGH` sin parche (`util-linux`, §5.2). |
| `api-pagos` | `node` | `node:24-alpine` | Solo dependencias de producción (`npm ci --omit=dev`). |
| `api-facturas` | `appuser` | `eclipse-temurin:21-jre-alpine` | JVM limitada con `-Xmx256m`. Dependencias auditadas sin consultar Maven Central en el gate (`resolve-maven-deps`, `E-03`). |
| `api-transacciones` | `appuser` | `alpine:3.24` | Binario de Go compilado con 1.27; la imagen final no tiene el compilador. |
| `api-tarjetas` | `$APP_UID` | `mcr.microsoft.com/dotnet/aspnet:10.0` | `packages.lock.json` versionado para que la SCA lo audite (`E-02`). |
| `db` | `mysql` | `mariadb:11.8.9-ubi9` | Sin puertos publicados. Excepción temporal de `krb5-libs` hasta el 2026-11-27 (§5.1). |

Los documentos de seguridad por servicio de la Parte 1 están en [`docs/parte1/servicios/`](docs/parte1/servicios/). Para la Parte 2, este archivo es la referencia.

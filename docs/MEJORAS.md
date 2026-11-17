# Especificación de Mejoras Opcionales (Fuera del Camino Mínimo) — TP Parte 2 (Grupo 16 — FinTech Nova)

> [!IMPORTANT]
> **Estado:** `Borrador` — pendiente de revisión y aprobación del equipo. Ninguna mejora se implementa hasta que su sección figure como `Aprobada`.
> **Relación con el camino mínimo:** este documento es el destino de las referencias `Fuera del camino mínimo: ver docs/MEJORAS.md` de [`docs/ESPECIFICACION.md`](ESPECIFICACION.md) (Parte I.2, Parte IV.1, Parte IV.5 y Parte V.2.B). No modifica ninguna regla del camino mínimo: todas las reglas no negociables de [`CLAUDE.md`](../CLAUDE.md) §2 siguen vigentes (en particular, ningún job nuevo usa `allow_failure: true`).
> **Plan operativo:** [`docs/PLAN-MEJORAS.md`](PLAN-MEJORAS.md).
> **Restricción de calendario:** la entrega es el **jueves 2026-11-19**. La Fase 6 (Sprint Demo) de [`docs/PLAN.md`](PLAN.md) tiene prioridad sobre cualquier mejora.

---

## 1. Resumen y Priorización

| ID | Mejora | Valor para FinTech Nova | Riesgo sobre lo entregado | Alcance para esta entrega |
|---|---|---|---|---|
| **M-01** | SBOM CycloneDX por imagen (`C-21`) | Inventario auditable de componentes por release; respuesta inmediata ante un CVE nuevo ("¿qué imagen usa la librería X?") | Bajo: agrega un artifact en `scan-images`, no cambia el gate | **Implementar** |
| **M-02** | DAST con OWASP ZAP (baseline) contra Staging | Cubre la capa que falta: la aplicación **en ejecución** (headers, cookies, exposición de información), complementando SAST, SCA, IaC y escaneo de imágenes | Medio: es un gate nuevo que puede bloquear `promote-images` | **Implementar** si se cumple la puerta de decisión de [`PLAN-MEJORAS.md`](PLAN-MEJORAS.md) |
| **M-03** | Firma de imágenes con Cosign y verificación antes de producción | Garantiza que lo que corre en AWS es exactamente lo que pasó los gates (integridad de la cadena de suministro) | Alto: modifica `promote-images` y `deploy-production` y requiere claves nuevas | **Solo diseño** (ADR-008); implementación posterior a la entrega |

Las mejoras registradas sin plan de implementación figuran en la Sección 5.

### 1.1. Cobertura de Seguridad Resultante

| Capa | Camino mínimo (implementado) | Con M-01 / M-02 / M-03 |
|---|---|---|
| Código fuente | `lint-code`, `sast-semgrep`, `secret-detection` | Sin cambios |
| Dependencias | `sca-dependencies` (`trivy fs`) | + SBOM de la imagen final (M-01) |
| Infraestructura | `iac-misconfig`, `validate-compose-policy.sh` | Sin cambios |
| Imagen | `scan-images` (`trivy image`) | + SBOM (M-01), + firma (M-03) |
| Aplicación en ejecución | `verify-staging`, `verify-production` (solo disponibilidad HTTP) | + DAST (M-02) |
| Despliegue | Tag inmutable `:$CI_COMMIT_SHORT_SHA` (`ADR-005`) | + verificación criptográfica de la imagen (M-03) |

---

## 2. M-01 — SBOM CycloneDX por Imagen

### 2.1. Objetivo

Generar, en cada pipeline que construye candidatas, un SBOM en formato **CycloneDX JSON** por cada una de las 7 imágenes, conservado como artifact del pipeline.

### 2.2. Diseño

- **Dónde:** en el job existente `scan-images` (matriz de 7 servicios), después del reporte JSON y antes del gate. No se crea un job nuevo: la imagen ya está descargada y autenticada en ese job, y se evita otro pull contra `$CI_REGISTRY`.
- **Herramienta:** Trivy `$TRIVY_IMAGE_TAG` (`0.75.0`), ya fijada por la tabla de Fase 0. No se agrega Syft ni otra herramienta (`C-35`).
- **Comando propuesto:**
  ```sh
  trivy image --image-src remote --skip-db-update --skip-java-db-update \
    --format cyclonedx --output "reports/sbom-${SERVICE}.cdx.json" "$IMAGE"
  ```
- **Contenido:** solo inventario de componentes (paquetes del SO y de cada lenguaje). Las vulnerabilidades ya quedan en `reports/trivy-image-<svc>.json`; no se duplican en el SBOM. `[VERIFICAR en M0.1]`: confirmar que en Trivy `0.75.0` `--format cyclonedx` sobre `trivy image` no incluye vulnerabilidades por defecto y no requiere la DB.
- **Comprobación mínima en el job:** el archivo existe, no está vacío y contiene `"bomFormat": "CycloneDX"`; si no, el job falla (`exit 1`). No hay `allow_failure`.
- **Retención:** la misma de `scan-images` (`expire_in: 30 days`, `when: always`).
- **Trazabilidad con Docker Hub:** el SBOM describe la candidata `$CI_REGISTRY/<svc>-grupo16:<sha>`. Para que valga también para `docker.io/fededlv/<svc>:<sha>`, ambos digests deben coincidir. `[VERIFICAR en M0.2]`: comparar el digest de la candidata y el de la imagen promovida (el `pull`/`tag`/`push` de `promote-images` por el daemon puede o no preservar el digest del manifiesto).

### 2.3. Criterios de Aceptación

| ID | Criterio verificable |
|---|---|
| M-01.1 | En un pipeline de `develop` o `main`, los 7 jobs `scan-images` terminan en verde y cada uno publica `reports/sbom-<svc>.cdx.json`. |
| M-01.2 | Cada SBOM es JSON válido con `bomFormat = "CycloneDX"` y una lista `components` no vacía (`jq '.components \| length'` > 0, verificado en local sobre los artifacts descargados). |
| M-01.3 | El SBOM de `api-facturas` incluye componentes Maven (`purl` que empieza con `pkg:maven/`) y el de `db` incluye paquetes `pkg:rpm/`. |
| M-01.4 | La duración de `scan-images` no aumenta más de 60 s por servicio respecto del pipeline 16993 `[VERIFICAR la duración base en M0.1]`. |
| M-01.5 | El gate de `scan-images` no cambia: el control en rojo de la tarea 5.3 sigue bloqueando igual. |

### 2.4. Documentación a Actualizar en el Mismo Commit

- [`docs/ESPECIFICACION.md`](ESPECIFICACION.md) Parte IV.5: reemplazar `Fuera del camino mínimo` por la descripción de M-01.
- [`SEGURIDAD.md`](../SEGURIDAD.md) §1 (herramientas) y una subsección nueva de supply chain.
- [`README.md`](../README.md): lista de artifacts del pipeline.

---

## 3. M-02 — DAST con OWASP ZAP (Baseline) contra Staging

### 3.1. Objetivo

Ejecutar un análisis dinámico **pasivo** (ZAP Baseline Scan) contra el stack desplegado en Staging (`https://docker-alumnos01:$WEB_HTTPS_PORT`) después de `verify-staging`, publicar el reporte y bloquear la promoción a producción si aparece un hallazgo clasificado como `FAIL`.

### 3.2. Diseño

- **Job nuevo:** `dast-staging`, stage `verify`, `needs: [verify-staging]`, mismas reglas que Staging (`*staging-rules`: `main`, `develop` y tags `v*`; nunca en MR).
- **Runner:** `runner-without-dind` (el mismo de `verify-staging`, que ya resuelve y alcanza `docker-alumnos01:$WEB_HTTPS_PORT`).
- **Imagen:** `zaproxy/zap-stable:<versión>` desde Docker Hub (registry ya alcanzable desde el laboratorio). La versión exacta se fija en M0.1 `[VERIFICAR versión vigente y tamaño de la imagen]`. No se usa `:latest` ni `:stable` sin versión (`C-35`).
- **Solo Staging, nunca Producción:** la EC2 del Sandbox de AWS no se escanea (evita tráfico de ataque simulado en AWS y el riesgo de la sesión de 2 h).
- **Modo:** `zap-baseline.py` (spider + reglas pasivas, sin ataques activos), con un tiempo de spider acotado (`-m 1`, 1 minuto) para no cargar la VM compartida.
- **Comando propuesto:**
  ```sh
  mkdir -p /zap/wrk
  zap-baseline.py -t "https://docker-alumnos01:$WEB_HTTPS_PORT" \
    -c zap-rules.tsv -I -m 1 \
    -r zap-report.html -J zap-report.json
  cp /zap/wrk/zap-report.* "$CI_PROJECT_DIR/reports/"
  ```
  - `-c zap-rules.tsv`: archivo versionado en la raíz del repositorio con la acción por regla (`IGNORE`, `INFO`, `WARN`, `FAIL`).
  - `-I`: los `WARN` no fallan el job; **solo los `FAIL` bloquean**. Esto no es una falla blanda: la política de qué bloquea queda explícita y versionada en `zap-rules.tsv`.
  - `[VERIFICAR en M0.3]`: códigos de salida de `zap-baseline.py` (esperado: `0` sin hallazgos bloqueantes, `1` con algún `FAIL`, `3` error de ejecución), permisos de escritura en `/zap/wrk` dentro del job de GitLab y tolerancia al certificado autofirmado de Staging.
- **Bloqueo de la promoción:** `promote-images` agrega `dast-staging` a sus `needs:`. Si DAST falla, no se publica en Docker Hub ni se despliega en producción (decisión **D-02**).
- **Artifacts:** `reports/zap-report.html` y `reports/zap-report.json`, `when: always`, `expire_in: 30 days`.

### 3.3. Política de Reglas (Decisión D-01)

Situación actual verificada: [`web/nginx/nginx.conf`](../web/nginx/nginx.conf) solo define `server_tokens off;` y **no envía headers de seguridad**. Un baseline sobre el estado actual va a reportar, como mínimo, la ausencia de `X-Content-Type-Options`, de protección anti-clickjacking, de `Content-Security-Policy` y de `Strict-Transport-Security` `[VERIFICAR la lista exacta en M0.3]`.

Propuesta (pendiente de aprobación):

| Regla ZAP (ID) | Acción | Remediación en `nginx.conf` |
|---|---|---|
| `10021` X-Content-Type-Options Header Missing | `FAIL` | `add_header X-Content-Type-Options "nosniff" always;` |
| `10020` Anti-clickjacking Header | `FAIL` | `add_header X-Frame-Options "DENY" always;` |
| `10035` Strict-Transport-Security Header Not Set | `FAIL` | `add_header Strict-Transport-Security "max-age=31536000" always;` |
| `10036` Server Leaks Version Information | `FAIL` | Ya cubierto por `server_tokens off;` |
| `10038` Content Security Policy Header Not Set | `WARN` | Fuera de esta entrega: una CSP mal ajustada rompe la SPA y requiere pruebas funcionales. Se documenta como riesgo aceptado temporal. |
| Resto de reglas | `WARN` (por defecto) | Se revisan en el reporte; no bloquean. |

Los IDs de regla se confirman en M0.3 generando el archivo base con `zap-baseline.py -g zap-rules.tsv` `[VERIFICAR]`.

**Por qué agregar headers y no solo marcar reglas como `FAIL`:** un gate que nunca puede fallar no controla nada, y uno que falla siempre bloquea la entrega. Marcar como `FAIL` reglas que hoy se incumplen, y corregirlas en el mismo cambio, deja un gate real y en verde.

**Impacto de la remediación:** modificar `nginx.conf` reconstruye la imagen `web` (nuevo `:<sha>`), que vuelve a pasar todos los gates. El cambio aplica también a producción en el siguiente despliegue.

### 3.4. Criterios de Aceptación

| ID | Criterio verificable |
|---|---|
| M-02.1 | En un pipeline de `develop`, `dast-staging` corre después de `verify-staging`, termina en verde y publica `zap-report.html` y `zap-report.json`. |
| M-02.2 | El reporte JSON no contiene alertas de las reglas marcadas `FAIL` en `zap-rules.tsv`. |
| M-02.3 | **Control en rojo:** una rama descartable (`test/dast-gate-block`, sin mergear) quita `X-Content-Type-Options` de `nginx.conf` y, solo en esa rama, extiende las reglas de Staging y de `promote-images` a sí misma (mismo recurso que las ramas de prueba de la tarea 5.2). Resultado esperado: `dast-staging` en rojo y `promote-images` en `skipped`; como `promote-images` nunca arranca, el token protegido de Docker Hub no se usa. Después se relanza el pipeline de `develop` para restaurar Staging. `[VERIFICAR en M0.4]`: que `deploy-staging` pueda correr desde una rama no protegida (variables de Staging sin `Protected` y runner `ssh-docker-alumnos01` disponible para ramas no protegidas). |
| M-02.4 | Los headers agregados se observan con `curl -kI https://docker-alumnos01:$WEB_HTTPS_PORT/` y `verify-staging` / `verify-production` siguen en verde (la SPA y las 5 APIs responden `200`). |
| M-02.5 | Duración de `dast-staging` menor a 5 minutos `[VERIFICAR en M0.3]`. |

### 3.5. Documentación a Actualizar en el Mismo Commit

- [`docs/ESPECIFICACION.md`](ESPECIFICACION.md) Parte III.2 (DAG), Parte IV.1 (matriz de políticas: fila nueva DAST).
- [`SEGURIDAD.md`](../SEGURIDAD.md) §1 y §2, más la política de `zap-rules.tsv` y el riesgo aceptado de CSP en §5.
- [`README.md`](../README.md): diagrama del pipeline.

---

## 4. M-03 — Firma de Imágenes con Cosign (Solo Diseño en Esta Entrega)

### 4.1. Objetivo

Firmar en `promote-images` cada imagen publicada en Docker Hub y verificar la firma en `deploy-production` **antes** de conectarse a la EC2. Una imagen sin firma válida no se despliega.

### 4.2. Diseño Propuesto (a formalizar en `docs/adr/ADR-008.md`)

- **Modo de firma:** con par de claves (`cosign generate-key-pair`), no *keyless*: el modo keyless requiere un proveedor OIDC confiable por Sigstore, y LabSys es una instancia de GitLab propia `[VERIFICAR]`.
- **Gestión de claves (`[YO]`, `CLAUDE.md` §4):**
  - Un integrante genera el par en su máquina. La clave privada nunca pasa por el repositorio, por imágenes ni por el agente.
  - `COSIGN_PRIVATE_KEY`: variable de GitLab tipo `File`, `Protected`, alcance `*`.
  - `COSIGN_PASSWORD`: variable `Masked` y `Protected`.
  - `cosign.pub`: clave pública versionada en la raíz del repositorio (no es secreto).
- **Firma (en `promote-images`):** después de publicar `:<sha>`, obtener su digest y firmar por digest: `cosign sign --yes --key "$COSIGN_PRIVATE_KEY" docker.io/fededlv/<svc>@sha256:<digest>`. Como el tag `:v*` se crea del lado del servidor con el mismo digest, hereda la firma.
- **Verificación (en `deploy-production`):** antes del primer `ssh`, `cosign verify --key cosign.pub docker.io/fededlv/<svc>:$CI_COMMIT_SHORT_SHA` para los 7 servicios; si alguna falla, `exit 1` sin tocar la EC2.
- **Imagen del job:** `gcr.io/projectsigstore/cosign` es *distroless* (sin shell), por lo que no sirve como imagen de un job con `script:`. Alternativa: instalar el binario fijado por versión y verificado por `sha256` en `alpine:3.24` `[VERIFICAR versión vigente (v2 o v3) y alcance de github.com desde el runner en M0.1]`.

### 4.3. Decisiones y Riesgos Abiertos

| ID | Tema | Detalle |
|---|---|---|
| D-03 | Transparency log (Rekor público) | Subir la firma a Rekor es la práctica estándar, pero publica una entrada pública con el nombre de la imagen y agrega una dependencia externa al pipeline. La alternativa (`--tlog-upload=false` y verificación con `--insecure-ignore-tlog=true`) es autocontenida pero menos auditable. |
| R-01 | Rollback a releases sin firma | El Rollback de GitLab Environments relanza el `deploy-production` **del pipeline viejo, con su `.gitlab-ci.yml` de ese commit** (`ESPECIFICACION.md` Parte V.2.D). Un rollback a un commit anterior a M-03 no verifica firmas. Un rollback a un commit posterior sí. Se documenta como limitación conocida. |
| R-02 | Tag frente a digest | `docker-compose.yml` despliega por tag (`:<sha>`). Entre `cosign verify` y `docker compose pull` el tag podría cambiar. El riesgo queda acotado por la regla "un SHA, una imagen" (`CLAUDE.md` §2.7) y `promote-images` nunca sobrescribe un `:<sha>` existente. La mitigación completa (desplegar por digest) cambia el contrato de `docker-compose.yml` y queda fuera de alcance. |
| R-03 | Tags de firma en Docker Hub | Cosign v2 guarda la firma como tag `sha256-<digest>.sig` en el mismo repositorio. Eso aparece en la lista de tags de `docker.io/fededlv/<svc>`, y la evidencia de "sin `:latest`" debe aclararlo `[VERIFICAR comportamiento de la versión elegida: tag .sig u OCI referrers]`. |
| R-04 | Reejecución de `promote-images` | Firmar dos veces el mismo digest agrega una segunda firma. Se debe verificar antes de firmar o aceptar firmas duplicadas. |

### 4.4. Criterios de Aceptación (para la implementación posterior)

| ID | Criterio verificable |
|---|---|
| M-03.1 | En un pipeline de `main`, `promote-images` firma las 7 imágenes y `cosign verify --key cosign.pub` las valida desde una máquina del equipo. |
| M-03.2 | `deploy-production` registra la verificación de las 7 firmas antes de `SSH_OK`. |
| M-03.3 | **Control en rojo:** relanzar `deploy-production` con `CI_COMMIT_SHORT_SHA` de una imagen promovida sin firma termina en rojo **antes** de conectarse a la EC2 (mismo mecanismo que la prueba negativa de la tarea 4.3). |
| M-03.4 | Ningún log del pipeline muestra `COSIGN_PASSWORD` ni la clave privada. |

---

## 5. Mejoras Registradas sin Plan para Esta Entrega

| ID | Mejora | Origen | Motivo para diferirla |
|---|---|---|---|
| M-04 | Un usuario de MariaDB por servicio, con privilegios solo sobre su base | `ESPECIFICACION.md` Parte I.2 (`db`) | Cambia `init-scripts/`, variables de CI/CD y el `.env` generado en los dos entornos. |
| M-05 | Cruce automático de hallazgos `unfixed` contra el catálogo CISA KEV | `ESPECIFICACION.md` Parte IV.1 | Requiere descarga del catálogo y script propio. |
| M-06 | KICS como segundo motor de IaC sobre `docker-compose.yml` | `ESPECIFICACION.md` Parte IV.1 | Ya cubierto por `scripts/validate-compose-policy.sh`. |
| M-07 | Job `provision-ec2` con AWS CLI (Security Group e instancia) | `ESPECIFICACION.md` Parte V.2.B | Las credenciales del Sandbox cambian en cada sesión de 2 h. |
| M-08 | Un despliegue fallido deja el `.env` de la EC2 con el tag nuevo | Bitácora §38 | Requiere escritura atómica del `.env` en `scripts/production/deploy-remote.sh`. |
| M-09 | Un tag `v*` puede promover un commit de un MR sin mergear | Bitácora §33 | Requiere validar que el commit del tag pertenezca a `main`. |
| M-10 | Alta disponibilidad: 2 EC2 en distintas AZ con ALB, RDS Multi-AZ, backups y despliegue Blue/Green | `ESPECIFICACION.md` Parte VI.1, Pregunta 4 | Fuera del alcance del Sandbox de AWS Academy. |

---

## 6. Decisiones Pendientes

| ID | Pregunta | Recomendación | Estado |
|---|---|---|---|
| D-01 | ¿Qué reglas de ZAP bloquean (`FAIL`)? | Tabla de la Sección 3.3: 4 headers en `FAIL` corregidos en `nginx.conf`, CSP en `WARN` | Abierta |
| D-02 | ¿DAST bloquea la promoción a producción? | Sí: `promote-images` con `needs: [dast-staging]`, coherente con "sin fallas blandas" | Abierta |
| D-03 | ¿Cosign sube la firma a Rekor público? | A decidir en `ADR-008` | Abierta |
| D-04 | ¿Se presenta M-03 en la demo? | Sí, como "próximo paso" con su diseño, sin implementación | Abierta |

---

## 7. Verificaciones de M0

Sección a completar con la evidencia de las tareas M0.1 a M0.4 de [`docs/PLAN-MEJORAS.md`](PLAN-MEJORAS.md). Cada marcador `[VERIFICAR en M0.x]` de este documento se resuelve acá y se elimina de su sección de origen.

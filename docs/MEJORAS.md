# Especificación de Mejoras Opcionales (Fuera del Camino Mínimo) — TP Parte 2 (Grupo 16 — FinTech Nova)

> [!IMPORTANT]
> **Estado:** `Aprobado` — verificado empíricamente en Fase M0 (§7) y aprobado por el equipo en `M0.5`.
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
- **Contenido:** solo inventario de componentes (paquetes del SO y de cada lenguaje). Las vulnerabilidades ya quedan en `reports/trivy-image-<svc>.json`; no se duplican en el SBOM. Verificado en M0.1 (§7.1): en Trivy `0.75.0`, `--format cyclonedx` deshabilita el escaneo de vulnerabilidades por defecto (`.vulnerabilities = []`, `specVersion = "1.7"`) y reutiliza `TRIVY_CACHE_DIR` (incluyendo `trivy-java-db` para `api-facturas`) descargado en el paso previo del mismo job `scan-images`, sumando entre `2.25 s` y `7.42 s` por servicio.
- **Comprobación mínima en el job:** el archivo existe, no está vacío y contiene `"bomFormat": "CycloneDX"`; si no, el job falla (`exit 1`). No hay `allow_failure`.
- **Retención:** la misma de `scan-images` (`expire_in: 30 days`, `when: always`).
- **Trazabilidad con Docker Hub:** el SBOM se documenta como **SBOM de la imagen candidata (`$CI_REGISTRY/<svc>-grupo16:<sha>`)**. Según la verificación de M0.2 (§7.2) sobre `:8c87f4ce`, el digest del manifiesto coincide en 5 de los 7 servicios y difiere en `db` y `api-clientes` porque el `docker pull`/`tag`/`push` a través del daemon re-serializa el manifiesto v2; sin embargo, el `ImageID` (`ConfigDigest`), los `DiffIDs` de todas las capas y el inventario de paquetes son idénticos en los 7 servicios.

### 2.3. Criterios de Aceptación

| ID | Criterio verificable |
|---|---|
| M-01.1 | En un pipeline de `develop` o `main`, los 7 jobs `scan-images` terminan en verde y cada uno publica `reports/sbom-<svc>.cdx.json`. |
| M-01.2 | Cada SBOM es JSON válido con `bomFormat = "CycloneDX"` y una lista `components` no vacía (`jq '.components \| length'` > 0, verificado en local sobre los artifacts descargados). |
| M-01.3 | El SBOM de `api-facturas` incluye componentes Maven (`purl` que empieza con `pkg:maven/`) y el de `db` incluye paquetes `pkg:rpm/`. |
| M-01.4 | La duración de `scan-images` no aumenta más de 60 s por servicio respecto del pipeline 16993 (base verificada en M0.1: `300.56 s` a `378.27 s`, ver §7.1). |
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
- **Imagen:** `zaproxy/zap-stable:2.17.0` desde Docker Hub (publicada el `2026-11-03`, tamaño comprimido `1146.77 MB` en `linux/amd64`; ver §7.1). No se usa `:latest` ni `:stable` sin versión (`C-35`).
- **Solo Staging, nunca Producción:** la EC2 del Sandbox de AWS no se escanea (evita tráfico de ataque simulado en AWS y el riesgo de la sesión de 2 h).
- **Modo:** `zap-baseline.py` (spider + reglas pasivas, sin ataques activos), con un tiempo de spider acotado (`-m 1`, 1 minuto) para no cargar la VM compartida.
- **Comando propuesto:**
  ```sh
  mkdir -p /zap/wrk "$CI_PROJECT_DIR/reports"
  cp "$CI_PROJECT_DIR/zap-rules.tsv" /zap/wrk/zap-rules.tsv
  zap-baseline.py -t "https://docker-alumnos01:$WEB_HTTPS_PORT" \
    -c zap-rules.tsv -I -m 1 \
    -r zap-report.html -J zap-report.json
  # after_script (corre también si el escaneo falla):
  cp /zap/wrk/zap-report.html /zap/wrk/zap-report.json "$CI_PROJECT_DIR/reports/"
  ```
  *(Hallazgo del pipeline `17263` de `develop`, 2026-11-18: en `runner-without-dind` el contenedor no corrió como el usuario de la imagen y `mkdir -p /zap/wrk` falló con `Permission denied` (`/zap` pertenece a `zap`, modo `755`). M0.3 no lo detectó porque corrió en local con `docker run`, que respeta el `USER` de la imagen. El job fija `image: docker: user: "1000"` (`docker run --user`, GitLab `16.8`+) e imprime `id` y los permisos de `/zap` como diagnóstico.)*
  *(Corrección del 2026-11-18: con `user: "1000"` (pipeline `17269`) el job corrió como `uid=1000(zap)` y volvió a fallar. El diagnóstico mostró `/zap` y `/home/zap` con dueño `166536` (`165536 + 1000`): el daemon de `runner-without-dind` guarda las capas con los uids remapeados por *userns-remap* y el contenedor no usa ese mapeo, así que ningún uid del contenedor es dueño de los archivos de la imagen. El job corre como root (`user: "0"`), que ignora el dueño igual que en `verify-staging` (`apk add`). Verificado en local con `--user 0`: `FAIL-NEW: 3` y `exit 1` contra `web:8c87f4ce`, `FAIL-NEW: 0` y `exit 0` contra la `web` remediada. Afecta solo al contenedor descartable del escáner, no a las imágenes del stack.)*
  *(Ajuste de M2.2, 2026-11-17: la copia de los reportes va en `after_script`, que corre en el mismo contenedor, para que `when: always` publique el reporte también cuando una regla `FAIL` corta el `script`.)*
  - `-c zap-rules.tsv`: archivo versionado en la raíz del repositorio con la acción por regla (`IGNORE`, `INFO`, `WARN`, `FAIL`). En Docker, `zap-baseline.py` resuelve `-c`, `-r` y `-J` dentro de `/zap/wrk/`, por lo que se copia `zap-rules.tsv` a `/zap/wrk/` antes de ejecutar el escaneo y luego se copian los reportes a `$CI_PROJECT_DIR/reports/`.
  - `-I`: los `WARN` no fallan el job; **solo los `FAIL` bloquean**. Esto no es una falla blanda: la política de qué bloquea queda explícita y versionada en `zap-rules.tsv`.
  - Verificado en M0.3 (§7.3): `zap-baseline.py` devuelve `0` sin hallazgos `FAIL` (con `-I`), `1` con al menos un `FAIL`, `2` con `WARN` sin `-I` y `3` ante error de uso; el usuario del contenedor (`uid=1000(zap)`) tiene permisos de escritura sobre `/zap/wrk` y acepta certificados TLS autofirmados sin flags adicionales.
- **Bloqueo de la promoción:** `promote-images` agrega `dast-staging` a sus `needs:`. Si DAST falla, no se publica en Docker Hub ni se despliega en producción (decisión **D-02**).
- **Artifacts:** `reports/zap-report.html` y `reports/zap-report.json`, `when: always`, `expire_in: 30 days`.

### 3.3. Política de Reglas (Decisión D-01)

Situación actual verificada en M0.3 (§7.3): [`web/nginx/nginx.conf`](../web/nginx/nginx.conf) solo define `server_tokens off;` y **no envía headers de seguridad**. El baseline sobre `:8c87f4ce` evaluó 68 reglas: 59 en `PASS` (incluida `10036`) y 9 en `WARN-NEW` (`10020`, `10021`, `10035`, `10038`, `10063`, `90004`, `10015`, `10049` y `10109`).

Política aprobada (`D-01`):

| Regla ZAP (ID) | Acción | Remediación en `nginx.conf` |
|---|---|---|
| `10021` X-Content-Type-Options Header Missing | `FAIL` | `add_header X-Content-Type-Options "nosniff" always;` |
| `10020` Missing Anti-clickjacking Header | `FAIL` | `add_header X-Frame-Options "DENY" always;` |
| `10035` Strict-Transport-Security Header Not Set | `FAIL` | `add_header Strict-Transport-Security "max-age=86400" always;` (1 día; ver nota sobre HSTS) |
| `10036` HTTP Server Response Header | `FAIL` | Ya cubierto por `server_tokens off;` (da `PASS` en `:8c87f4ce`) |
| `10038` Content Security Policy (CSP) Header Not Set | `WARN` | Fuera de esta entrega: una CSP mal ajustada rompe la SPA y requiere pruebas funcionales. Se documenta como riesgo aceptado temporal. |
| Resto de reglas | `WARN` (por defecto) | Se revisan en el reporte; no bloquean. |

**Nota sobre HSTS y certificado autofirmado:** los navegadores ignoran `Strict-Transport-Security` recibido sobre una conexión con error de certificado (RFC 6797 §8.1), por lo que hoy no tiene efecto en Staging ni en Producción. Pero si un integrante instala el certificado de Staging como confiable, el host `docker-alumnos01` queda forzado a HTTPS durante todo el `max-age`. Por eso se usa `max-age=86400` (1 día) en lugar de 1 año. La prueba de M0.3 usó `max-age=31536000`; M2.1 repite el baseline con `86400` y confirma que `10035` sigue en `PASS`. Producción se accede por IP, y los navegadores no aplican HSTS a IPs (RFC 6797 §8.1.1).

Los IDs de regla fueron confirmados en M0.3 generando el archivo base con `zap-baseline.py -t <target> -g zap-rules.tsv` (71 reglas pasivas; ver §7.3).

**Por qué agregar headers y no solo marcar reglas como `FAIL`:** un gate que nunca puede fallar no controla nada, y uno que falla siempre bloquea la entrega. Marcar como `FAIL` reglas que hoy se incumplen, y corregirlas en el mismo cambio, deja un gate real y en verde.

**Impacto de la remediación:** modificar `nginx.conf` reconstruye la imagen `web` (nuevo `:<sha>`), que vuelve a pasar todos los gates. El cambio aplica también a producción en el siguiente despliegue.

### 3.4. Criterios de Aceptación

| ID | Criterio verificable |
|---|---|
| M-02.1 | En un pipeline de `develop`, `dast-staging` corre después de `verify-staging`, termina en verde y publica `zap-report.html` y `zap-report.json`. |
| M-02.2 | El reporte JSON no contiene alertas de las reglas marcadas `FAIL` en `zap-rules.tsv`. |
| M-02.3 | **Control en rojo:** una rama descartable (`test/dast-gate-block`, sin mergear) quita `X-Content-Type-Options` de `nginx.conf` y, solo en esa rama: (a) extiende las reglas de Staging a sí misma (mismo recurso que las ramas de prueba de la tarea 5.2) y (b) reemplaza `promote-images` por una **simulación** con los mismos `needs:` y la misma matriz, cuyo `script:` es solo `echo "DRY-RUN: promote-images no publica desde ramas de prueba"`, sin `docker login` ni referencias a `DOCKERHUB_*`. Resultado esperado: `dast-staging` en rojo y `promote-images` (simulado) en `skipped`. Después se relanza el pipeline de `develop` para restaurar Staging. Verificado en M0.4 (§7.4): las 4 variables con `scope=staging` tienen `protected: true`, por lo que `test/dast-gate-block` debe marcarse temporalmente como rama protegida. **Por qué la simulación es obligatoria:** una rama protegida recibe todas las variables protegidas, incluida `DOCKERHUB_TOKEN_RW`; si `dast-staging` pasara por error (por ejemplo, una regla mal configurada), un `promote-images` real publicaría en `docker.io/fededlv` la imagen de un commit sin mergear. |
| M-02.4 | Los headers agregados se observan con `curl -kI https://docker-alumnos01:$WEB_HTTPS_PORT/` y `verify-staging` / `verify-production` siguen en verde (la SPA y las 5 APIs responden `200`). |
| M-02.5 | Duración de `dast-staging` menor a 5 minutos **sin contar la descarga de la imagen** (verificado en local en M0.3 con la imagen ya descargada: `40.44 s` a `45.41 s`, ver §7.3). La primera descarga de `zaproxy/zap-stable:2.17.0` (`1146.77 MB` comprimido) en `runner-without-dind` no se midió en M0: se mide en M2.2 y se registra por separado (tiempo de `Pulling docker image` del log del job). |

### 3.5. Documentación a Actualizar en el Mismo Commit

- [`docs/ESPECIFICACION.md`](ESPECIFICACION.md) Parte III.2 (DAG), Parte IV.1 (matriz de políticas: fila nueva DAST).
- [`SEGURIDAD.md`](../SEGURIDAD.md) §1 y §2, más la política de `zap-rules.tsv` y el riesgo aceptado de CSP en §5.
- [`README.md`](../README.md): diagrama del pipeline.

---

## 4. M-03 — Firma de Imágenes con Cosign (Solo Diseño en Esta Entrega)

### 4.1. Objetivo

Firmar en `promote-images` cada imagen publicada en Docker Hub y verificar la firma en `deploy-production` **antes** de conectarse a la EC2. Una imagen sin firma válida no se despliega.

### 4.2. Diseño Propuesto (a formalizar en `docs/adr/ADR-008.md`)

- **Modo de firma:** con par de claves (`cosign generate-key-pair`), no *keyless*: el modo keyless requiere un proveedor OIDC público confiable para Fulcio (`https://oauth2.sigstore.dev/auth`), y `labsys.frc.utn.edu.ar/gitlab` es una instancia privada de la cátedra (verificado en M0.1, §7.1).
- **Gestión de claves (`[YO]`, `CLAUDE.md` §4):**
  - Un integrante genera el par en su máquina. La clave privada nunca pasa por el repositorio, por imágenes ni por el agente.
  - `COSIGN_PRIVATE_KEY`: variable de GitLab tipo `File`, `Protected`, alcance `*`.
  - `COSIGN_PASSWORD`: variable `Masked` y `Protected`.
  - `cosign.pub`: clave pública versionada en la raíz del repositorio (no es secreto).
- **Firma (en `promote-images`):** después de publicar `:<sha>` en Docker Hub, obtener el digest publicado y firmar por digest: `cosign sign --yes --key "$COSIGN_PRIVATE_KEY" docker.io/fededlv/<svc>@sha256:<digest>` (necesario porque el digest de manifiesto difiere del de `$CI_REGISTRY` en 2 de los 7 servicios; ver §7.2). Como el tag `:v*` se crea del lado del servidor con el mismo digest, hereda la firma.
- **Verificación (en `deploy-production`):** antes del primer `ssh`, `cosign verify --key cosign.pub docker.io/fededlv/<svc>:$CI_COMMIT_SHORT_SHA` para los 7 servicios; si alguna falla, `exit 1` sin tocar la EC2.
- **Imagen del job:** `gcr.io/projectsigstore/cosign` es *distroless* (sin shell), por lo que no sirve como imagen de un job con `script:`. Alternativa: instalar el binario `cosign-linux-amd64` fijado por versión (`v2.6.5`, `sha256:c3b4f5410e608af03a5eb0aaac84a4313d8da131248e08ff1759ac70c79d1644`; o `v3.1.4`, `sha256:424e2c97d0b45fd7a6b608a87f090f35633f4c23ece5f092d48bba11aaf4bbfa`; ver §7.1) en `alpine:3.24`.

### 4.3. Decisiones y Riesgos Abiertos

| ID | Tema | Detalle |
|---|---|---|
| D-03 | Transparency log (Rekor público) | Subir la firma a Rekor es la práctica estándar, pero publica una entrada pública con el nombre de la imagen y agrega una dependencia externa al pipeline. La alternativa (`--tlog-upload=false` y verificación con `--insecure-ignore-tlog=true`) es autocontenida pero menos auditable. |
| R-01 | Rollback a releases sin firma | El Rollback de GitLab Environments relanza el `deploy-production` **del pipeline viejo, con su `.gitlab-ci.yml` de ese commit** (`ESPECIFICACION.md` Parte V.2.D). Un rollback a un commit anterior a M-03 no verifica firmas. Un rollback a un commit posterior sí. Se documenta como limitación conocida. |
| R-02 | Tag frente a digest | `docker-compose.yml` despliega por tag (`:<sha>`). Entre `cosign verify` y `docker compose pull` el tag podría cambiar. El riesgo queda acotado por la regla "un SHA, una imagen" (`CLAUDE.md` §2.7) y `promote-images` nunca sobrescribe un `:<sha>` existente. La mitigación completa (desplegar por digest) cambia el contrato de `docker-compose.yml` y queda fuera de alcance. |
| R-03 | Tags de firma en Docker Hub | Verificado en M0.1 (§7.1): Cosign `v2.6.5` guarda la firma por defecto como tag `sha256-<digest>.sig` (`--registry-referrers-mode=legacy`), mientras que Cosign `v3.1.4` empaqueta en Sigstore Bundle usando OCI 1.1 referrers o fallback `sha256-<digest>`. En ambos casos aparece un artefacto asociado en `docker.io/fededlv/<svc>`, y la evidencia de "sin `:latest`" debe aclararlo en `ADR-008`. |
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

## 6. Decisiones de Diseño (Cerradas en M0.5)

| ID | Pregunta | Resolución Aprobada | Estado |
|---|---|---|---|
| D-01 | ¿Qué reglas de ZAP bloquean (`FAIL`)? | Tabla de la Sección 3.3: `10020`, `10021`, `10035` y `10036` en `FAIL` (3 headers agregados en `nginx.conf` + `server_tokens off;`), `10038` (CSP) y resto en `WARN` | `Cerrada` |
| D-02 | ¿DAST bloquea la promoción a producción? | Sí: `promote-images` con `needs: [verify-staging, dast-staging]`, coherente con "sin fallas blandas" | `Cerrada` |
| D-03 | ¿Cosign sube la firma a Rekor público? | No en el diseño inicial (`--tlog-upload=false` y verificación con `--insecure-ignore-tlog=true` para no publicar metadatos en el log público ni sumar otra dependencia externa); queda formalizado en `docs/adr/ADR-008.md` | `Cerrada` |
| D-04 | ¿Se presenta M-03 en la demo? | Sí, como "próximo paso" con su diseño en `ADR-008` y riesgos `R-01` a `R-04`, sin implementación en el pipeline de esta entrega | `Cerrada` |

---

## 7. Verificaciones de M0

Evidencia empírica ejecutada el `2026-11-16` sobre las imágenes `:8c87f4ce` (pipeline `16993` en `main`) y la API de GitLab LabSys (`projects/24777`), correspondiente a las tareas M0.1 a M0.4 de [`docs/PLAN-MEJORAS.md`](PLAN-MEJORAS.md).

### 7.1. M0.1 — Versiones, Trivy CycloneDX y Duración Base de `scan-images`

#### Versiones Fijadas de Herramientas

| Herramienta | Imagen / Artefacto Fijado | Fecha de Publicación | Digest / Checksum (`linux/amd64`) | Tamaño / Observaciones |
|---|---|---|---|---|
| **Trivy (SBOM)** | `aquasec/trivy:0.75.0` | Ya fijada en `$TRIVY_IMAGE_TAG` | Fijado en Fase 0 | `--format cyclonedx` genera CycloneDX `1.7` con `.vulnerabilities = []` |
| **OWASP ZAP** | `zaproxy/zap-stable:2.17.0` | `2026-11-03T12:34:20Z` | Índice: `sha256:9624669db72f54d86c4b46a7064518bd9bf79d8c61a4c31befa9923489f328af`<br>`amd64`: `sha256:c2d63bbb2d907a5c5257914fb20e26e969c92b25f265def7f89f08203f912882` | `1146.77 MB` comprimido (`1,202,475,445` bytes) |
| **Cosign (v2)** | `cosign-linux-amd64` `v2.6.5` | `2026-08-06T00:49:03Z` | `sha256:c3b4f5410e608af03a5eb0aaac84a4313d8da131248e08ff1759ac70c79d1644` | Por defecto `--registry-referrers-mode=legacy` (tag `sha256-<digest>.sig`) |
| **Cosign (v3)** | `cosign-linux-amd64` `v3.1.4` | `2026-10-20T18:27:42Z` | `sha256:424e2c97d0b45fd7a6b608a87f090f35633f4c23ece5f092d48bba11aaf4bbfa` | Formato Sigstore Bundle (OCI 1.1 referrers / fallback `sha256-<digest>`) |

#### Comportamiento de `aquasec/trivy:0.75.0` (`--format cyclonedx`) y Duración Base en Pipeline `16993`

- `--format cyclonedx` desactiva por defecto el escaneo de vulnerabilidades (`INFO "--format cyclonedx" disables security scanning`).
- Las 6 imágenes sin JARs no requieren ninguna base de datos; `api-facturas` requiere `trivy-java-db` en `TRIVY_CACHE_DIR` para resolver los GAV `pkg:maven/` dentro del fat JAR de Spring Boot. Como el comando SBOM corre en `scan-images` inmediatamente después del paso de escaneo de vulnerabilidades, `TRIVY_CACHE_DIR=/tmp/trivy-cache` ya contiene `trivy-java-db` y el SBOM se genera en `2.25 s` a `7.42 s` sin acceso adicional a bases de datos.

| Servicio | Job ID (`16993`) | Duración Base `16993` | Límite M-01.4 (`+60 s`) | `.components \| length` | `.vulnerabilities \| length` | Prefijos `purl` verificados (`:8c87f4ce`) | Tiempo SBOM (con `TRIVY_CACHE_DIR`) |
|---|---:|---:|---:|---:|---:|---|---:|
| `web` | `113486` | `332.50 s` | `392.50 s` | 73 | 0 | `pkg:apk` (72) + 1 OS | `3.50 s` |
| `db` | `113487` | `300.56 s` | `360.56 s` | 233 | 0 | `pkg:rpm` (232) + 1 OS (Red Hat UBI 9) | `7.42 s` |
| `api-clientes` | `113488` | `335.84 s` | `395.84 s` | 100 | 0 | `pkg:deb` (87), `pkg:pypi` (12) + 1 OS | `3.71 s` |
| `api-pagos` | `113489` | `337.27 s` | `397.27 s` | 101 | 0 | `pkg:apk` (19), `pkg:npm` (81) + 1 OS | `5.31 s` |
| `api-facturas` | `113490` | `378.27 s` | `438.27 s` | 141 | 0 | `pkg:apk` (73), `pkg:maven` (67) + 1 OS | `2.43 s` |
| `api-transacciones` | `113491` | `334.67 s` | `394.67 s` | 23 | 0 | `pkg:apk` (17), `pkg:golang` (4) + 1 OS + 1 app | `2.25 s` |
| `api-tarjetas` | `113492` | `334.84 s` | `394.84 s` | 105 | 0 | `pkg:deb` (97), `pkg:nuget` (4) + 1 OS + 3 app | `5.09 s` |

### 7.2. M0.2 — Igualdad de Digests entre Candidata (`$CI_REGISTRY`) y Promovida (`docker.io/fededlv`)

Comparación sobre `:8c87f4ce` entre `$CI_REGISTRY` (`registry-alumnos.labsis.frc.utn.edu.ar:8443/devops-2026-01/alumnos/tp2026-grupo16`) y `docker.io/fededlv`:

| Servicio | Digest Candidata (`$CI_REGISTRY/<svc>-grupo16:8c87f4ce`) | Digest Promovida (`docker.io/fededlv/<svc>:8c87f4ce`) | `ImageID` / `ConfigDigest` (ambos registries) | ¿Manifiesto igual? |
|---|---|---|---|---|
| `web` | `sha256:2aa5d320e9d646a45787a55c042c8fdaa78b0a43b3d1a7164a08166f5a088883` | `sha256:2aa5d320e9d646a45787a55c042c8fdaa78b0a43b3d1a7164a08166f5a088883` | `sha256:48c28c4d3b77...` | **Igual** |
| `db` | `sha256:47a724aafe9c95fe74cc84ddbf7e4a29a360849c768eb00549f610edd3dee659` | `sha256:01487d4fb64622a52aec2f86a04f86ccc08a670b3d8836003e13a2c8f1fb786a` | `sha256:38515e05df5e...` | **Distinto** |
| `api-clientes` | `sha256:f4cd67c2d1c192e955da61b9e1f756f558a9788a98417a6e61d5b70a2206a5a4` | `sha256:6ca28886124310c42b9ee86d070659ab70e3a596e660f78a3669d7e6176d2aad` | `sha256:35783138749e...` | **Distinto** |
| `api-pagos` | `sha256:d24907d711b8c13a14be2a6a287af227e877792e04d817eb26a9ebfd0b39f316` | `sha256:d24907d711b8c13a14be2a6a287af227e877792e04d817eb26a9ebfd0b39f316` | `sha256:3fb81982402d...` | **Igual** |
| `api-facturas` | `sha256:4905ec0958a0eda82964e8ff7dca65817bcbb5d3e5c37e27917e33cc9d2a91ab` | `sha256:4905ec0958a0eda82964e8ff7dca65817bcbb5d3e5c37e27917e33cc9d2a91ab` | `sha256:be7caf0e49f5...` | **Igual** |
| `api-transacciones` | `sha256:3dc564a6278a3a8915547830b7734637c1b51f471757d3a9566871eeb2859f5e` | `sha256:3dc564a6278a3a8915547830b7734637c1b51f471757d3a9566871eeb2859f5e` | `sha256:6a7d61fa9fea...` | **Igual** |
| `api-tarjetas` | `sha256:9a4411e2e16555254a2b88789d2c46474bdededd145dca8809708ef8168013d0` | `sha256:9a4411e2e16555254a2b88789d2c46474bdededd145dca8809708ef8168013d0` | `sha256:7ccf0e93b06c...` | **Igual** |

- **Resolución según criterio de M0.2:** dado que en `db` y `api-clientes` el `docker pull`/`tag`/`push` por el daemon re-serializa el manifiesto v2 (aunque el `ImageID` y los `DiffIDs` de capas coinciden en los 7 servicios), el SBOM de M-01 se documenta como **"SBOM de la imagen candidata"** (con `ImageID` idéntico al de la promovida) y M-03 firma el digest de Docker Hub obtenido en `promote-images`.

### 7.3. M0.3 — Baseline Local de ZAP (`zaproxy/zap-stable:2.17.0`) contra el Stack `:8c87f4ce`

- **Parámetros operativos:**
  - Certificado TLS autofirmado aceptado sin flags adicionales (`Total of 6 URLs`).
  - En contenedor Docker, `zap-baseline.py` fija `base_dir = '/zap/wrk/'`; por ello, el comando del job debe ejecutar `cp "$CI_PROJECT_DIR/zap-rules.tsv" /zap/wrk/zap-rules.tsv` antes de `zap-baseline.py` y luego copiar `/zap/wrk/zap-report.*` a `$CI_PROJECT_DIR/reports/`.
  - Códigos de salida confirmados: `0` (con `-I` y `FAIL-NEW: 0`), `1` (`FAIL-NEW > 0`), `2` (`WARN-NEW > 0` sin `-I`), `3` (error de uso/archivo faltante).
  - Duración medida: `44.15 s` sin reglas personalizadas, `40.44 s` en falla (`FAIL-NEW: 3`, `exit 1`) y `45.41 s` con `nginx.conf` remediado (`FAIL-NEW: 0, WARN-NEW: 6, PASS: 62`, `exit 0`).

| ID Regla (`alertRef`) | Nombre en ZAP `2.17.0` | Riesgo (Confianza) | Instancias en `:8c87f4ce` | Acción en `zap-rules.tsv` | Estado sin Remediar | Estado con `nginx.conf` Remediado |
|---|---|---|---|---|---|---|
| `10020` (`10020-1`) | Missing Anti-clickjacking Header | Medium (Medium) | 3 (`/`, `/robots.txt`, `/sitemap.xml`) | **`FAIL`** | `FAIL-NEW` | **`PASS`** (`X-Frame-Options: DENY`) |
| `10021` (`10021`) | X-Content-Type-Options Header Missing | Low (Medium) | 5 (`/`, JS, CSS, `/robots.txt`, `/sitemap.xml`) | **`FAIL`** | `FAIL-NEW` | **`PASS`** (`X-Content-Type-Options: nosniff`) |
| `10035` (`10035-1`) | Strict-Transport-Security Header Not Set | Low (High) | 5 (`/`, JS, CSS, `/robots.txt`, `/sitemap.xml`) | **`FAIL`** | `FAIL-NEW` | **`PASS`** (`max-age=31536000`) |
| `10036` (`10036`) | HTTP Server Response Header | — | 0 (cubierto por `server_tokens off;`) | **`FAIL`** | **`PASS`** | **`PASS`** |
| `10038` (`10038-1`) | Content Security Policy (CSP) Header Not Set | Medium (High) | 3 (`/`, `/robots.txt`, `/sitemap.xml`) | `WARN` | `WARN-NEW` | `WARN-NEW` |
| `10063` (`10063-1`) | Permissions Policy Header Not Set | Low (Medium) | 4 (`/`, JS, `/robots.txt`, `/sitemap.xml`) | `WARN` | `WARN-NEW` | `WARN-NEW` |
| `90004` (`90004-1/2/3`) | Cross-Origin-Resource/Embedder/Opener-Policy Header Missing or Invalid | Low (Medium) | 9 (3 × `/`, `/robots.txt`, `/sitemap.xml`) | `WARN` | `WARN-NEW` | `WARN-NEW` |
| `10015` (`10015`) | Re-examine Cache-control Directives | Informational (Low) | 3 (`/`, `/robots.txt`, `/sitemap.xml`) | `WARN` | `WARN-NEW` | `WARN-NEW` |
| `10049` (`10049-3`) | Storable and Cacheable Content | Informational (Medium) | 2 (`/`, CSS; 3 tras HSTS) | `WARN` | `WARN-NEW` | `WARN-NEW` |
| `10109` (`10109`) | Modern Web Application | Informational (Medium) | 3 (`/`, `/robots.txt`, `/sitemap.xml`) | `WARN` | `WARN-NEW` | `WARN-NEW` |

### 7.4. M0.4 — Viabilidad del Control en Rojo (`M-02.3`) en GitLab LabSys

Verificado mediante la API de GitLab LabSys (`GET /api/v4/projects/24777/variables` y `GET /api/v4/runners/24`):
- **Runner `ssh-docker-alumnos01` (ID `24`):** tiene `access_level: "not_protected"` y acepta jobs de ramas no protegidas.
- **Variables de entorno de Staging (`scope=staging`):** las 4 variables (`WEB_HTTPS_PORT`, `DB_USER`, `DB_PASSWORD`, `MYSQL_ROOT_PASSWORD`) tienen **`protected: true`**, por lo que no se inyectan en ramas no protegidas.
- **Procedimiento para `M-02.3`:** para ejecutar el control en rojo en la rama descartable `test/dast-gate-block` sin fallar en `deploy-staging`, `[YO]` marca temporalmente `test/dast-gate-block` como *Protected branch* en GitLab (Settings → Repository → Protected branches) durante la corrida de prueba y luego elimina la protección y la rama. Mientras la rama está protegida, `promote-images` debe ser la simulación descrita en M-02.3, porque la rama recibe `DOCKERHUB_TOKEN_RW` (o, como alternativa prevista en `PLAN-MEJORAS.md`, lo valida en `develop` con MR de reversión inmediata).

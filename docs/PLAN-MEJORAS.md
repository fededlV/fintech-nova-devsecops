# Plan Operativo de Mejoras Opcionales — TP Parte 2 (Grupo 16 — FinTech Nova)

> [!IMPORTANT]
> **Estado:** `Aprobado` — Fase M0 (`M0.1` a `M0.5`) completada y decisiones `D-01` a `D-04` cerradas.
> **Fuente normativa:** [`docs/MEJORAS.md`](MEJORAS.md). Las convenciones de responsables (`[CC]`, `[YO]`, `[CC→YO]`) y las reglas de avance son las de [`docs/PLAN.md`](PLAN.md).
>
> **Reglas de avance propias de las mejoras:**
> 1. **Prioridad:** la tarea 5.5 cerrada en `main` y la Fase 6 (Sprint Demo) de [`docs/PLAN.md`](PLAN.md) van antes que cualquier tarea de este plan.
> 2. **Una mejora por vez:** M-02 no empieza hasta que M-01 esté mergeada en `develop` con su pipeline en verde.
> 3. **Puertas de decisión con horario:** si una mejora no está en verde en `develop` a la hora límite de su puerta, se descarta para esta entrega y queda documentada como trabajo futuro. No se negocian extensiones.
> 4. **Congelamiento:** desde el **miércoles 2026-11-18 a las 20:00** no se mergea ningún cambio a `.gitlab-ci.yml`, `Dockerfile` ni `nginx.conf`. Después de esa hora solo se permite documentación.
> 5. **Sincronía con la especificación:** cada tarea de implementación actualiza `docs/ESPECIFICACION.md` y `SEGURIDAD.md` en el mismo commit (`CLAUDE.md` §3).

---

## Cronograma

| Día | Bloque | Tareas |
|---|---|---|
| Lunes 2026-11-16 | Cierre del camino mínimo y planificación | Merge `develop` → `main` (MR !69), cierre de la tarea 5.5; revisión y aprobación de `MEJORAS.md` y de este plan |
| Martes 2026-11-17 (mañana) | Verificaciones previas | Fase M0 completa |
| Martes 2026-11-17 (tarde) | SBOM | Fase M1 → **Puerta P1: martes 2026-11-17, 20:00** |
| Miércoles 2026-11-18 (hasta 12:00) | DAST | Fase M2 → **Puerta P2: miércoles 2026-11-18, 12:00** |
| Miércoles 2026-11-18 (tarde) | Sprint Demo | Tareas 6.1 y 6.2 de [`docs/PLAN.md`](PLAN.md); Fase M3 (solo documentación) |
| Miércoles 2026-11-18, 20:00 | Congelamiento | Regla de avance 4 |
| Jueves 2026-11-19 | Entrega | Merge final `develop` → `main` solo si hubo cambios de documentación; ensayo final |

---

## Fase M0: Verificaciones Previas (Sin Cambios en el Pipeline)

- [x] **Tarea M0.1 — Versiones y comportamiento de herramientas**
  - **Responsable:** `[CC]`
  - **Referencia:** `docs/MEJORAS.md` §2.2, §3.2 y §4.2
  - **Pasos:**
    1. Confirmar en local, con `aquasec/trivy:0.75.0`, que `trivy image --format cyclonedx` genera un SBOM sin vulnerabilidades y sin descargar la DB, sobre `docker.io/fededlv/api-facturas:8c87f4ce` y `docker.io/fededlv/db:8c87f4ce`.
    2. Elegir y registrar la versión fija de `zaproxy/zap-stable` (versión vigente, fecha de publicación y tamaño comprimido).
    3. Registrar la versión vigente de Cosign (v2 o v3) y si guarda la firma como tag `.sig` o como OCI referrer (solo para `ADR-008`).
    4. Registrar la duración de los 7 `scan-images` del pipeline 16993 como base de M-01.4.
  - **Criterio de cumplimiento verificable:** tabla de versiones y duraciones agregada a `docs/MEJORAS.md` §7.1, sin marcadores `[VERIFICAR]` en §2.2.

- [x] **Tarea M0.2 — Igualdad de digests entre la candidata y la imagen promovida**
  - **Responsable:** `[CC]`
  - **Referencia:** `docs/MEJORAS.md` §2.2 (Trazabilidad con Docker Hub)
  - **Pasos:** comparar con `docker buildx imagetools inspect` el digest de `$CI_REGISTRY/<svc>-grupo16:8c87f4ce` y el de `docker.io/fededlv/<svc>:8c87f4ce` para los 7 servicios.
  - **Criterio de cumplimiento verificable:** resultado (iguales en 5/7 servicios; distintos en `db` y `api-clientes` con `ImageID` idéntico) registrado en `docs/MEJORAS.md` §7.2. El SBOM se documenta como "SBOM de la imagen candidata" y M-03 firma el digest de Docker Hub.

- [x] **Tarea M0.3 — Baseline local de ZAP contra el stack levantado en local**
  - **Responsable:** `[CC]`
  - **Referencia:** `docs/MEJORAS.md` §3.2 y §3.3
  - **Pasos:**
    1. Levantar el stack en local con `docker compose` y las imágenes `:8c87f4ce` de Docker Hub.
    2. Correr `zap-baseline.py` con la versión elegida en M0.1 (`zaproxy/zap-stable:2.17.0`), generar `zap-rules.tsv` con `-g` y guardar el reporte del estado actual.
    3. Confirmar los códigos de salida, el manejo del certificado autofirmado, la escritura en `/zap/wrk` y la duración.
  - **Criterio de cumplimiento verificable:** lista exacta de alertas del estado actual e IDs de regla registrados en `docs/MEJORAS.md` §7.3; comando de §3.2 ajustado con `cp "$CI_PROJECT_DIR/zap-rules.tsv" /zap/wrk/zap-rules.tsv` y tabla de §3.3 confirmada.

- [x] **Tarea M0.4 — Viabilidad del control en rojo de DAST desde una rama no protegida**
  - **Responsable:** `[YO]`
  - **Referencia:** `docs/MEJORAS.md` §3.4 (M-02.3)
  - **Pasos:** revisar en GitLab LabSys (Settings → CI/CD → Variables y Runners) si las variables que usa `deploy-staging` están marcadas como `Protected` y si el runner `ssh-docker-alumnos01` acepta ramas no protegidas.
  - **Criterio de cumplimiento verificable:** respuesta registrada en `docs/MEJORAS.md` §7.4 (runner `ssh-docker-alumnos01` con `access_level: not_protected`, pero las 4 variables con `scope=staging` tienen `protected: true`; `test/dast-gate-block` se protege temporalmente durante M2.3 o se valida en `develop` con MR de reversión inmediata).

- [x] **Tarea M0.5 — Aprobación de las decisiones D-01 a D-04**
  - **Responsable:** `[YO]`
  - **Referencia:** `docs/MEJORAS.md` §6
  - **Criterio de cumplimiento verificable:** las 4 decisiones figuran como `Cerrada` con su resolución, y el estado de `docs/MEJORAS.md` y de este plan pasa a `Aprobado`.

---

## Fase M1: SBOM CycloneDX (M-01)

- [x] **Tarea M1.1 — Generación del SBOM en `scan-images`**
  - **Responsable:** `[CC]`
  - **Rama:** `feat/mejora-m01-sbom` desde `develop`
  - **Referencia:** `docs/MEJORAS.md` §2.2 y §2.4
  - **Pasos:**
    1. Agregar el paso de generación y la comprobación mínima al `script:` de `scan-images`, antes del gate.
    2. Validar en local con `yamllint` y `./scripts/validate-compose-policy.sh`, y correr el comando en local contra las 7 imágenes.
    3. Actualizar `ESPECIFICACION.md` Parte IV.5, `SEGURIDAD.md` y `README.md` en el mismo commit.
  - **Criterio de cumplimiento verificable:** pipeline del MR con los 7 `scan-images` en verde y los 7 SBOM en los artifacts (M-01.1).

- [x] **Tarea M1.2 — Validación de los SBOM en `develop` y evidencia**
  - **Responsable:** `[CC→YO]`
  - **Referencia:** `docs/MEJORAS.md` §2.3
  - **Pasos:** `[YO]` mergea el MR y descarga los artifacts del pipeline de `develop`; `[CC]` verifica M-01.2 a M-01.5 y registra la evidencia en `docs/evidencia/mejoras/m01-sbom/README.md`.
  - **Criterio de cumplimiento verificable:** M-01.1 a M-01.5 cumplidos con número de pipeline y de job registrados.

**Puerta P1 (martes 2026-11-17, 20:00):** si M1.2 no está cumplida, se revierte el MR de M-01 en `develop`, se descarta M-02 para esta entrega y el tiempo restante se dedica a la Fase 6.

---

## Fase M2: DAST con OWASP ZAP (M-02)

- [x] **Tarea M2.1 — Política de reglas y headers de seguridad en NGINX**
  - **Responsable:** `[CC]`
  - **Rama:** `feat/mejora-m02-dast` desde `develop`
  - **Referencia:** `docs/MEJORAS.md` §3.3 (con D-01 cerrada)
  - **Pasos:**
    1. Versionar `zap-rules.tsv` con las acciones aprobadas en D-01.
    2. Agregar los headers a `web/nginx/nginx.conf`.
    3. Reconstruir `web` en local, levantar el stack y repetir el baseline de M0.3 (con `Strict-Transport-Security "max-age=86400"`, ver `docs/MEJORAS.md` §3.3): no debe haber alertas de reglas `FAIL`, y la SPA y las 5 APIs deben seguir respondiendo `200`.
  - **Criterio de cumplimiento verificable:** baseline local sin hallazgos `FAIL`; `hadolint`, `trivy config` y `sast-semgrep` en local sin hallazgos nuevos sobre `web`.
  - **Cumplido el 2026-11-17 (local):** stack con `web` reconstruida en el puerto `18443`; headers observados con `curl -kI`, SPA y 5 APIs en `200`; baseline con `zap-rules.tsv` → `FAIL-NEW: 0, WARN-NEW: 6, PASS: 62`, `exit 0` (66 s). Control negativo contra `web:8c87f4ce` → `FAIL-NEW: 3` (`10020`, `10021`, `10035`), `exit 1`. `hadolint` (solo `info` previos), `trivy config` y Semgrep `ERROR` sobre `web/` en `0`.

- [x] **Tarea M2.2 — Job `dast-staging` y dependencia de `promote-images`**
  - **Responsable:** `[CC]`
  - **Rama:** la misma de M2.1 (un único MR: los headers y el gate se validan juntos)
  - **Referencia:** `docs/MEJORAS.md` §3.2 y §3.5
  - **Pasos:** agregar `dast-staging` y, según D-02, `dast-staging` en los `needs:` de `promote-images`; actualizar `ESPECIFICACION.md` Parte III.2 y IV.1, `SEGURIDAD.md` y `README.md` en el mismo commit.
  - **Criterio de cumplimiento verificable:** `yamllint` en verde; tras el merge, M-02.1, M-02.2, M-02.4 y M-02.5 cumplidos en el pipeline de `develop`, con el tiempo de descarga de `zaproxy/zap-stable:2.17.0` en el runner registrado aparte.
  - **Cumplido el 2026-11-18 en el pipeline [`17281`](https://labsys.frc.utn.edu.ar/gitlab/desarrollo-y-operaciones-devops/tps-2026/grupo-16/tp2026-grupo16/-/pipelines/17281) de `develop` (`b5bb1153`), job `117558`:**
    - **M-02.1:** `dast-staging` corre después de `verify-staging` (`success`) y publica `reports/zap-report.html` (68 KB) y `reports/zap-report.json` (23 KB).
    - **M-02.2:** `FAIL-NEW: 0, WARN-NEW: 6, PASS: 62` contra `https://docker-alumnos01:8416`; el JSON solo trae `10015`, `10038`, `10049`, `10063`, `10109` y `90004`, ninguna regla `FAIL`.
    - **M-02.4:** las reglas `10020`, `10021` y `10035` dan `PASS` contra Staging, es decir, los 3 headers llegan en las respuestas; `verify-staging` en verde. Quedan el `curl -kI` manual desde la red del laboratorio y `verify-production`, que solo corre en `main`.
    - **M-02.5:** `step_script` de 58 s (escaneo completo); preparación del executor con la imagen de 182 s, registrada aparte; job total de 261 s.
    - **Dos correcciones antes del verde:** pipeline `17263` (`Permission denied` en `/zap/wrk`) y pipeline `17269` (con `uid=1000` los archivos de la imagen figuran con dueño `166536` por *userns-remap* del runner). El job corre como root; detalle en `docs/MEJORAS.md` §3.2.

- [x] **Tarea M2.3 — Control en rojo de DAST**
  - **Responsable:** `[CC→YO]`
  - **Referencia:** `docs/MEJORAS.md` §3.4 (M-02.3), según el resultado de M0.4
  - **Pasos:**
    1. `[CC]` crea `test/dast-gate-block` desde `develop`: quita `X-Content-Type-Options` de `nginx.conf`, extiende las reglas de Staging a la rama y reemplaza `promote-images` por la simulación (`echo "DRY-RUN ..."`, sin `docker login` ni `DOCKERHUB_*`). Antes del push, `[CC]` verifica con `grep` que el `.gitlab-ci.yml` de la rama no contiene `DOCKERHUB_TOKEN_RW` en ningún job que pueda correr.
    2. `[YO]` protege la rama en GitLab, `[CC]` hace el push y `[YO]` captura el pipeline.
    3. `[YO]` quita la protección, borra la rama y relanza el pipeline de `develop`.
  - **Criterio de cumplimiento verificable:** pipeline con `dast-staging` en rojo y `promote-images` en `skipped`, captura en `capturas/parte2/` y Staging restaurado con un pipeline de `develop` en verde. La rama descartable se cierra sin mergear.
  - **Cumplido el 2026-11-18:** pipeline `17286` (`dast-staging` `117682` en rojo con `FAIL-NEW: 1`, regla `10021`; 7 `promote-images` en `skipped`), captura [`capturas/parte2/pipeline-17286-dast-gate-block.png`](../capturas/parte2/pipeline-17286-dast-gate-block.png), rama desprotegida y borrada, Staging restaurado con el pipeline `17287` de `develop` en verde. El intento `17284` se descartó por una carrera con el deploy de `develop` (ver evidencia).

- [x] **Tarea M2.4 — Evidencia de M-02**
  - **Responsable:** `[CC]`
  - **Criterio de cumplimiento verificable:** `docs/evidencia/mejoras/m02-dast/README.md` con los números de pipeline y de job, el resumen del reporte de ZAP antes y después de los headers, y el control en rojo.
  - **Cumplido el 2026-11-18:** [`docs/evidencia/mejoras/m02-dast/README.md`](evidencia/mejoras/m02-dast/README.md). La parte de `verify-production` de M-02.4 se cerró en el pipeline `17295` de `main` (`deploy-production` y `verify-production` en verde).

**Puerta P2 (miércoles 2026-11-18, 12:00):** si M2.2 no está en verde en `develop`, se revierte el MR de M-02 y la mejora queda documentada como trabajo futuro. El control en rojo (M2.3) puede quedar sin hacer si no hay tiempo; en ese caso se aclara en la evidencia.

---

## Fase M3: Firma de Imágenes con Cosign (M-03, Solo Diseño)

- [x] **Tarea M3.1 — `ADR-008` de firma y verificación de imágenes**
  - **Responsable:** `[CC]`
  - **Referencia:** `docs/MEJORAS.md` §4
  - **Criterio de cumplimiento verificable:** `docs/adr/ADR-008.md` con contexto, decisión (incluida D-03), alternativas (keyless, Notation, Docker Content Trust), consecuencias y los riesgos R-01 a R-04, en estado `Propuesto`.

- [x] **Tarea M3.2 — Material para la demo**
  - **Responsable:** `[CC→YO]`
  - **Referencia:** `docs/MEJORAS.md` §6 (D-04)
  - **Criterio de cumplimiento verificable:** el material de la tarea 6.1 de [`docs/PLAN.md`](PLAN.md) incluye M-03 como próximo paso, con el diagrama de dónde se firma y dónde se verifica.
  - **Cumplido el 2026-11-18:** [`DEMO_CTO.md`](presentacion/DEMO_CTO.md) Bloque 4 presenta la firma de imágenes como próximo paso, con el diagrama de dónde se firma (publicación en Docker Hub) y dónde se verifica (antes de conectarse a producción), y los riesgos `R-01` a `R-04` de `ADR-008`.

La implementación de M-03 (claves, cambios en `promote-images` y `deploy-production`, criterios M-03.1 a M-03.4) queda para después de la entrega.

---

## Estado de Avance

| Fase | Estado | Última Tarea Cerrada | Pipeline / Commit de Evidencia | Observaciones |
|---|---|---|---|---|
| **M0 — Verificaciones previas** | `Completada` | `M0.5` | Pipeline `16993` (`:8c87f4ce`) | `M0.1` a `M0.5` cerradas; `D-01`–`D-04` cerradas y documentos en `Aprobado` |
| **M1 — SBOM** | `Completada` | `M1.2` | MR `17094`; `develop` `17113` (`:281645a8`) | M-01.1 a M-01.5 cumplidos; Puerta P1 superada. Evidencia en [`docs/evidencia/mejoras/m01-sbom/`](evidencia/mejoras/m01-sbom/README.md) |
| **M2 — DAST** | `Completada` | `M2.4` | `develop` `17281` (`:b5bb1153`); rojo `17286`; `main` `17295` (`:97ea8498`) | Puerta P2 superada. M-02.1 a M-02.5 cumplidos, incluida `verify-production` en `main`. Evidencia en [`docs/evidencia/mejoras/m02-dast/`](evidencia/mejoras/m02-dast/README.md) |
| **M3 — Cosign (diseño)** | `Completada` | `M3.2` | [`docs/adr/ADR-008.md`](adr/ADR-008.md), [`DEMO_CTO.md`](presentacion/DEMO_CTO.md) | Solo diseño en esta entrega: `ADR-008` en estado `Propuesto` y presentado como próximo paso en la demo. La implementación queda para después de la entrega. |

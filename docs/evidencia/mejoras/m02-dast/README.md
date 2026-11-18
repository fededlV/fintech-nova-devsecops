# Evidencia M-02 — DAST con OWASP ZAP (Baseline) contra Staging

- **Commits de implementación:**
  - `88d1ff8` (`feat(ci): add ZAP baseline DAST gate against staging (M-02)`), MR !75: headers en `web/nginx/nginx.conf`, `zap-rules.tsv`, job `dast-staging` y `dast-staging` en los `needs:` de `promote-images`.
  - `54eb639` (`fix(ci): run dast-staging as the zap user (M-02)`), MR !76: primera corrección (no alcanzó, ver "Hallazgos").
  - `1e8904e` (`fix(ci): run dast-staging as root on the remapped runner (M-02)`), MR !77: corrección definitiva.
- **Pipeline de `develop` en verde (merge `b5bb1153`):** `17281`, job `dast-staging` `117558`.
- **Control en rojo:** pipeline `17286` en la rama descartable `test/dast-gate-block` (commit `e6c5a5b8`, sin mergear y ya borrada), job `dast-staging` `117682`.
- **Staging restaurado:** pipeline `17287` de `develop` (`ce563e92`), job `dast-staging` `117719` en verde (`FAIL-NEW: 0`).
- **Fecha de verificación:** 2026-11-18.
- **Criterios:** [`docs/MEJORAS.md`](../../../MEJORAS.md) §3.4.

## Resumen del reporte de ZAP antes y después de los headers

Las tres corridas usan el mismo `zap-rules.tsv` y el mismo destino (`https://docker-alumnos01:8416` en CI). El estado "antes" en CI es el del control en rojo, que quita solo `X-Content-Type-Options`; el estado sin ningún header se midió en local contra `web:8c87f4ce`.

| Corrida | `web` | `FAIL-NEW` | `WARN-NEW` | `PASS` | Salida |
|---|---|---|---|---|---|
| Local, 2026-11-17 | `8c87f4ce` (sin headers) | 3 (`10020`, `10021`, `10035`) | 6 | 59 | `exit 1` |
| CI `17286` (control en rojo) | sin `X-Content-Type-Options` | 1 (`10021` x 5) | 6 | 61 | `exit 1` |
| CI `17281` (`develop`) | con los 3 headers | 0 | 6 | 62 | `exit 0` |
| CI `17287` (`develop`, restauración) | con los 3 headers | 0 | 6 | 62 | `exit 0` |

Los 6 `WARN-NEW` son los mismos en todas las corridas y no bloquean: `10015` (Cache-control), `10038` (CSP, riesgo aceptado en `SEGURIDAD.md` §5.4), `10049` (contenido cacheable), `10063` (Permissions Policy), `10109` (Modern Web Application) y `90004` (Cross-Origin-*-Policy).

## M-02.1 — `dast-staging` en verde con reportes (pipeline `17281`)

| Job | Estado | Inicio tras | Artifacts |
|---|---|---|---|
| `verify-staging` (`117557`) | `success` | `deploy-staging` | — |
| `dast-staging` (`117558`) | `success` | `verify-staging` | `reports/zap-report.html` (68 KB), `reports/zap-report.json` (23 KB) |

`promote-images` no corre en `develop` (solo en `main` y tags `v*`), como corresponde. Cumplido.

## M-02.2 — Sin alertas de reglas `FAIL`

El JSON de `117558` solo contiene alertas de `10015`, `10038`, `10049`, `10063`, `10109` y `90004`. Ninguna de las reglas en `FAIL` de `zap-rules.tsv` (`10020`, `10021`, `10035`, `10036`). Cumplido.

## M-02.3 — Control en rojo (pipeline `17286`)

![Pipeline 17286: dast-staging en rojo y promote-images en skipped](../../../../capturas/parte2/pipeline-17286-dast-gate-block.png)

| Job | Estado |
|---|---|
| `deploy-staging` (`117680`) | `success` |
| `verify-staging` (`117681`) | `success`: sin `nosniff`, la SPA y las 5 APIs siguen en `200` |
| `dast-staging` (`117682`) | **`failed`**: `FAIL-NEW: X-Content-Type-Options Header Missing [10021] x 5`, `exit 1`; publica ambos reportes |
| `promote-images` x7 (`117683` a `117689`) | **`skipped`** |

Procedimiento según `docs/MEJORAS.md` §3.4 y §7.4:

1. La rama quita `add_header X-Content-Type-Options` de `nginx.conf`, extiende las reglas de Staging a sí misma y reemplaza `promote-images` por una simulación con los mismos `needs:` y la misma matriz (`echo "DRY-RUN: ..."`, sin `docker login`). Antes del push se comprobó que `DOCKERHUB_TOKEN_RW` no aparece en el `.gitlab-ci.yml` de la rama; `build-images` solo usa el token de solo lectura, que no puede publicar.
2. La rama se protegió en GitLab antes del push (las variables de Staging son `protected`).
3. Después de la captura se quitó la protección, se borró la rama y se relanzó `develop` (pipeline `17287`, verde).

Cumplido.

## M-02.4 — Headers en Staging

- En `17281` y `17287`, las reglas `10020`, `10021` y `10035` dan `PASS` contra Staging: las respuestas incluyen `X-Frame-Options`, `X-Content-Type-Options` y `Strict-Transport-Security`. En `17286`, la regla `10021` falla en cuanto falta su header, así que ZAP sí lee las respuestas reales de Staging.
- `verify-staging` en verde en `17281`, `17286` y `17287`.
- En local (2026-11-17), `curl -kI` mostró los 3 headers en `/` y `X-Content-Type-Options` también en `/api/clientes` (respuesta del proxy hacia la API).
- **Producción (pipeline `17295` de `main`, merge `97ea8498`):** `dast-staging` (`117918`) en verde con `FAIL-NEW: 0`; `promote-images` corrió por primera vez detrás de `dast-staging` y publicó las 7 imágenes (por ejemplo, `docker.io/fededlv/web:97ea8498`); `deploy-production` (`117926`) y `verify-production` (`117927`) en verde: `/` y las 5 APIs en `200` y el puerto `80` cerrado. La `web` desplegada en producción es la misma imagen con los 3 headers que pasó DAST en Staging.

Cumplido.

## M-02.5 — Duración

| Pipeline | Job | Preparación del executor (s) | `step_script` (s) | Total (s) |
|---|---|---|---|---|
| `17281` | `117558` | 182 | 58 | 261 |
| `17287` | `117719` | — | — | 241 |

El escaneo (`step_script`) dura 58 s, muy por debajo del límite de 5 minutos. La preparación del executor incluye resolver la imagen `zaproxy/zap-stable:2.17.0` (`1146.77 MB` comprimido) en `runner-without-dind` y se registra aparte, como pide el criterio. Cumplido.

## Hallazgos durante la implementación

1. **Dueños remapeados en `runner-without-dind` (pipelines `17263` y `17269`).** En el primer intento, `mkdir -p /zap/wrk` falló con `Permission denied`. Con `image: docker: user: "1000"`, el job corrió como `uid=1000(zap)` y volvió a fallar: `/zap` y `/home/zap` figuraban con dueño `166536` (`165536 + 1000`). El daemon del runner guarda las capas con los uids remapeados por *userns-remap* y el contenedor no usa ese mapeo, así que ningún uid del contenedor es dueño de los archivos de la imagen. El job corre como root (`user: "0"`), igual que `verify-staging` hace `apk add`. M0.3 no lo detectó porque corrió en local con `docker run`. Afecta solo al contenedor descartable del escáner.
2. **Error de configuración en la rama de prueba (pipeline `17283`).** `echo "DRY-RUN: ..."` sin bloque `|` se interpreta como un mapeo YAML por el `": "`. `yamllint` no lo detecta; el lint del servidor (`POST /projects/24777/ci/lint`) sí. Se corrigió en `e6c5a5b`.
3. **Carrera entre pipelines sobre Staging (pipeline `17284`, descartado).** El merge del MR !78 disparó el pipeline `17285` de `develop`, cuyo `deploy-staging` recreó el stack a las 11:40:31 mientras `dast-staging` escaneaba (11:40:00 a 11:41:11). ZAP recibió `Connection refused` y el job falló sin evaluar reglas. `resource_group: staging` solo serializa `deploy-staging`, no `verify-staging` ni `dast-staging`, que también quedaban expuestos antes de M-02. El gate falla cerrado (sin destino, no se promueve nada), pero el resultado no es evidencia de una regla. El control se repitió en `17286` cuando no había otro pipeline sobre Staging. Mitigación operativa: no mergear a `develop` mientras corre un pipeline que usa Staging.

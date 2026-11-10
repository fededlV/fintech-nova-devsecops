# Medición de referencia de la Parte 1 (Tarea 1.1)

> **Propósito:** referencia de trabajo tomada **antes de modificar los `Dockerfile`** en la Fase 1. No reemplaza la medición oficial "Antes vs. Después" de la Tarea 5.1, que se repite el mismo día para ambas versiones con la misma base de Trivy.

## Condiciones de la corrida

| Dato | Valor |
|---|---|
| Fecha | 2026-11-09 (local, UTC-3) |
| Commit del código fuente | `fc37467` (rama `docs/fase1-medicion-base`, igual a `develop`) |
| Script | [`scripts/scan-baseline.sh`](../../../scripts/scan-baseline.sh), con `TRIVY_FS_OFFLINE=1` |
| Trivy | `aquasec/trivy:0.75.0` |
| Trivy DB | v2, `UpdatedAt 2026-11-09 19:03:15 UTC` (espejo `public.ecr.aws/aquasecurity/trivy-db`) |
| Trivy Java DB | v1, `UpdatedAt 2026-11-09 00:59:24 UTC` (espejo `public.ecr.aws/aquasecurity/trivy-java-db`) |
| Hadolint | `hadolint/hadolint:v2.15.1`, reglas por defecto (todavía no existe `.hadolint.yaml`) |
| Imágenes | Las 7 `docker.io/fededlv/<servicio>:parte1`, fijadas por digest según [`parte1-digests.md`](../parte1-digests.md) y leídas del registry (`--image-src remote`) |

Los reportes completos (JSON y tabla de cada imagen, 14 MB) quedan en `reports/baseline-parte1/`, que Git ignora. Se versionan acá los reportes chicos: [`hadolint.txt`](hadolint.txt), [`trivy-config.txt`](trivy-config.txt), [`trivy-fs.txt`](trivy-fs.txt) y las versiones de las herramientas.

## 1. `trivy image` (vulnerabilidades por imagen)

Conteo de vulnerabilidades únicas (`ID` + paquete + versión). La última columna es lo que hoy cortaría el gate de `scan-images`: `CRITICAL` + `HIGH` con versión corregida.

| Servicio | SO base detectado | CRITICAL | HIGH | MEDIUM | LOW | UNKNOWN | C+H con parche |
|---|---|---:|---:|---:|---:|---:|---:|
| `web` | Alpine 3.24.2 | 1 | 14 | 10 | 44 | 0 | **15** |
| `db` | Red Hat UBI 9.8 | 2 | 93 | 458 | 128 | 1 | **71** |
| `api-clientes` | Debian 13.3 | 7 | 123 | 197 | 138 | 3 | **83** |
| `api-pagos` | Alpine 3.23.4 | 1 | 29 | 30 | 35 | 0 | **30** |
| `api-facturas` | Ubuntu 26.04 | 9 | 42 | 100 | 53 | 0 | **51** |
| `api-transacciones` | Alpine 3.24.2 | 1 | 28 | 38 | 4 | 0 | **29** |
| `api-tarjetas` | Debian 12.15 | 7 | 64 | 145 | 154 | 3 | **25** |

Las 7 imágenes de la Parte 1 fallarían el gate de `scan-images`.

## 2. `trivy fs` (dependencias del código fuente)

| Objetivo | Tipo | Paquetes | CRITICAL | HIGH | MEDIUM | LOW | C+H con parche |
|---|---|---:|---:|---:|---:|---:|---:|
| `api-clientes/requirements.txt` | pip | 5 | 1 | 1 | 8 | 1 | 2 |
| `api-facturas/pom.xml` | pom | 4 | 0 | 0 | 0 | 0 | 0 |
| `api-pagos/package-lock.json` | npm | 80 | 0 | 1 | 1 | 0 | 1 |
| `api-transacciones/go.mod` | gomod | 3 | 0 | 0 | 0 | 1 | 0 |

- **`api-tarjetas` no aparece:** no tiene `packages.lock.json` y Trivy no analiza `.csproj` (`E-02`). Se resuelve en la Tarea 1.4.
- **`api-facturas` está incompleto:** la primera corrida sin `--offline-scan` terminó con `FATAL ... remote Maven repository returned 429 Too Many Requests ... Retry-After: 1800` al resolver `spring-data-bom-2024.0.4.pom`. Es el error `E-03` de la especificación, reproducido desde una IP doméstica. En modo offline Trivy no resuelve el POM padre ni los BOM, así que solo reporta 4 paquetes. El job `resolve-maven-deps` de la Fase 2 tiene que resolver esto.
- Las 3 alertas `C+H` con parche de `trivy fs` cortarían hoy el gate `sca-dependencies`.

## 3. `trivy config` (Dockerfiles)

| Servicio | Hallazgos |
|---|---|
| `web` | `DS-0002` (HIGH, ejecuta como root), `DS-0026` (LOW, sin `HEALTHCHECK`) |
| `db` | `DS-0026` (LOW) |
| `api-clientes` | `DS-0026` (LOW) |
| `api-pagos` | `DS-0026` (LOW) |
| `api-facturas` | `DS-0002` (HIGH), `DS-0026` (LOW) |
| `api-transacciones` | `DS-0001` (MEDIUM, `FROM alpine` sin tag), `DS-0002` (HIGH), `DS-0026` (LOW) |
| `api-tarjetas` | `DS-0026` (LOW) |

`web`, `api-facturas` y `api-transacciones` cortarían el gate `iac-misconfig` por `DS-0002`, como anticipa `docs/ESPECIFICACION.md` Parte I.2.

## 4. `hadolint` (Dockerfiles)

| Servicio | Hallazgos (`código:nivel`) | Cortaría con `--failure-threshold warning` |
|---|---|---|
| `web` | `DL3018` (warning, `apk add` sin versión) | Sí, salvo que `.hadolint.yaml` lo baje a `info` como prevé la Parte IV.1 |
| `db` | `DL3066` (info) | No |
| `api-clientes` | `DL3066` (info) | No |
| `api-pagos` | `DL3066` (info) | No |
| `api-facturas` | — | No |
| `api-transacciones` | `DL3006` (warning, `FROM alpine` sin tag) | Sí |
| `api-tarjetas` | `DL3066` (info) | No |

**Diferencia con la especificación:** la Parte I.2 decía que `FROM nginx:alpine` en `web` disparaba `DL3007`. Hadolint 2.15.1 no lo marca, porque `DL3007` solo aplica a `:latest`. Se corrigió la especificación en el mismo commit. Fijar la versión de NGINX sigue siendo obligatorio por la política de versiones (`C-35`), no por Hadolint.

## Cómo repetir la medición

```bash
TRIVY_FS_OFFLINE=1 ./scripts/scan-baseline.sh reports/baseline-parte1
```

Sin `TRIVY_FS_OFFLINE=1`, `trivy fs` consulta Maven Central y puede volver a bloquearse por `429`.

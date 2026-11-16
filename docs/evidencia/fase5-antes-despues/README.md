# Medición oficial "Antes vs. Después" (Tarea 5.1)

> **Propósito:** comparar las 7 imágenes de la Parte 1 (`docker.io/fededlv/<servicio>:parte1`) con las 7 de la Parte 2 publicadas por el pipeline, en la misma corrida, con la misma versión de Trivy y la misma base de vulnerabilidades (`C-30`, `C-36`).

## Condiciones de la corrida

| Dato | Valor |
|---|---|
| Fecha | 2026-11-16 (10:22 UTC) |
| Script | [`scripts/scan-baseline.sh`](../../../scripts/scan-baseline.sh) con `IMAGES_ONLY=1`; la segunda corrida agrega `TRIVY_REUSE_DB=1` para no volver a descargar la DB |
| Trivy | `aquasec/trivy:0.75.0` |
| Trivy DB | v2, `UpdatedAt 2026-11-16 07:10:39 UTC` (espejo `public.ecr.aws/aquasecurity/trivy-db`) |
| Trivy Java DB | v1, `UpdatedAt 2026-11-16 00:57:00 UTC` (espejo `public.ecr.aws/aquasecurity/trivy-java-db`) |
| Antes | Las 7 `:parte1`, fijadas por digest según [`parte1-digests.md`](../parte1-digests.md). Los 7 tags siguen apuntando a esos digests en Docker Hub (comprobado el 2026-11-16) |
| Después | Las 7 `docker.io/fededlv/<servicio>:5680fb14`, publicadas por `promote-images` en el pipeline 16838 de `main` y desplegadas en producción por el job 112705. Digests en [`parte2-images.txt`](parte2-images.txt) |
| Lectura | `--image-src remote`: Trivy lee las imágenes del registry, no del daemon local |

Las dos corridas imprimen el mismo [`trivy-version.txt`](trivy-version.txt) (mismas fechas `UpdatedAt` y `DownloadedAt`), así que escanearon con la misma DB.

Comandos:

```bash
IMAGES_ONLY=1 scripts/scan-baseline.sh reports/tarea-5.1/parte1
TRIVY_REUSE_DB=1 IMAGES_ONLY=1 scripts/scan-baseline.sh reports/tarea-5.1/parte2 \
  docs/evidencia/fase5-antes-despues/parte2-images.txt
scripts/compare-scans.py reports/tarea-5.1/parte1 reports/tarea-5.1/parte2
```

Los reportes JSON y de tabla de cada imagen (20 MB) quedan en `reports/tarea-5.1/`, que Git ignora.

## Resultados

Vulnerabilidades únicas (`ID` + paquete + versión instalada). "C+H con parche" es lo que evalúa el gate de `scan-images` antes de aplicar `.trivyignore.yaml`: `CRITICAL` + `HIGH` con versión corregida. La columna "Total" incluye las de severidad `UNKNOWN`.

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

## Lectura

- **`CRITICAL`: de 28 a 0** en las 7 imágenes. **Total de hallazgos: de 2116 a 656 (−69 %).**
- **Gate de `scan-images`:** las 7 imágenes de la Parte 1 lo fallarían. En la Parte 2 quedan 14 `HIGH` con parche, todos en `krb5-libs 1.21.1-10.el9_8.1` de `db`: son las 14 excepciones vigentes de `.trivyignore.yaml` (motivo 3, vencen el 2026-11-27, ver `SEGURIDAD.md` §5.1). Con esa excepción, las 7 imágenes pasan el gate, como ya mostró el pipeline 16838.
- **Los 69 `HIGH` que quedan no tienen parche publicado**, salvo los 14 anteriores. `--ignore-unfixed` los deja fuera del gate y quedan en el reporte completo de `scan-images`:
  - `api-clientes` (47): `util-linux` y paquetes derivados (`libblkid1`, `libmount1`, `mount`, `login`, entre otros) de Debian 13.
  - `db` (8 sin parche): `sqlite-libs`, `expat`, `json-glib` y `rsync` de UBI 9.
- **Cambios que explican la diferencia** (Tarea 1.4 y Tarea 2.4): `api-facturas` pasó de una imagen basada en Ubuntu 26.04 a `eclipse-temurin:21-jre-alpine` (solo runtime); `api-tarjetas` pasó de Debian 12 a `mcr.microsoft.com/dotnet/aspnet:10.0` (Ubuntu 24.04); `web` (`nginx:1.30-alpine`), `api-pagos` (`node:24-alpine`) y `api-transacciones` (`alpine:3.24`) quedaron en Alpine 3.24; y la etapa final de los 7 `Dockerfile` aplica las actualizaciones de seguridad del SO en cada build (`SEGURIDAD.md` §3.2).
- **Diferencia con la medición de referencia del 2026-11-09** ([`fase1-linea-base`](../fase1-linea-base/README.md)): las mismas imágenes `:parte1` muestran ahora más hallazgos (por ejemplo, `db` pasa de 71 a 100 `C+H` con parche) porque la DB de Trivy del 2026-11-16 conoce CVE publicados después. Por eso la comparación oficial es la de este documento, con las dos versiones escaneadas con la misma DB.

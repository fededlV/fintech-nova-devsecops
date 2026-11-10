# Pre-scan de la Etapa B (2026-11-10)

Antes de ampliar `build-images` y `scan-images` a los 7 servicios, se construyeron localmente las 6 imágenes que faltaban y se les aplicó el mismo gate de `scan-images` (`docs/ESPECIFICACION.md` Parte IV.1, fila 4).

- **Commit escaneado:** `6427ee7` (mismos Dockerfiles y fuentes que `develop` en `80d7d1a`).
- **Build:** `docker build -f <servicio>/Dockerfile <servicio>/` (contexto por servicio).
- **Herramienta:** `aquasec/trivy:0.75.0`, bases desde `public.ecr.aws/aquasecurity/trivy-db` y `trivy-java-db`.
- **Gate:** `--severity CRITICAL,HIGH --ignore-unfixed --ignorefile .trivyignore.yaml --exit-code 1`. La única diferencia con el pipeline es `--image-src docker` (imagen local en lugar del registry).
- **Reproducir:** `scripts/prescan-gate.sh <directorio_de_salida>`.

## Resultado

5 de las 6 imágenes no pasan el gate.

| Imagen | Gate | CRITICAL | HIGH | Origen principal | Reporte |
|---|---|---|---|---|---|
| `api-transacciones` | ✅ pasa | 0 | 0 | — | [`gate-api-transacciones.txt`](gate-api-transacciones.txt) |
| `api-tarjetas` | ❌ falla | 0 | 2 | Paquetes del SO base (`apt`) | [`gate-api-tarjetas.txt`](gate-api-tarjetas.txt) |
| `api-clientes` | ❌ falla | 1 | 3 | PyMySQL 1.1.0 (CVE-2024-36039), Werkzeug 2.3.7 (CVE-2024-34069), `zlib1g` del SO base | [`gate-api-clientes.txt`](gate-api-clientes.txt) |
| `api-pagos` | ❌ falla | 0 | 7 | Dependencias npm (entre ellas `body-parser` 1.20.8) | [`gate-api-pagos.txt`](gate-api-pagos.txt) |
| `api-facturas` | ❌ falla | 9 | 32 | Spring Boot desactualizado: `tomcat-embed-core` 10.1.30 (CVE-2025-24813), `spring-webmvc`, `jackson-core` 2.17.2 | [`gate-api-facturas.txt`](gate-api-facturas.txt) |
| `db` | ❌ falla | 2 | 69 | Base `mariadb:11.8.9-ubi9`: paquetes UBI9 (`ca-certificates`, `curl-minimal`) y binarios Go con `stdlib` 1.24.6 | [`gate-db.txt`](gate-db.txt) |

Los conteos suman las secciones de cada reporte (SO base y dependencias de la aplicación). Como el gate usa `--ignore-unfixed`, todas las vulnerabilidades listadas tienen versión corregida.

## Consecuencia

No conviene ampliar la matriz de la Etapa B tal como está, porque `scan-images` fallaría en 5 servicios. Antes hace falta una tarea de remediación, que se registra en `docs/PLAN.md`.

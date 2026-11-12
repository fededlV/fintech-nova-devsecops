# Pre-scan de la Etapa B (2026-11-10)

Antes de ampliar `build-images` y `scan-images` a los 7 servicios, se construyeron localmente las 6 imágenes que faltaban y se les aplicó el mismo gate de `scan-images` (`docs/ESPECIFICACION.md` Parte IV.1, fila 4).

- **Commit escaneado:** `6427ee7` (mismos Dockerfiles y fuentes que `develop` en `80d7d1a`).
- **Build:** `docker build -f <servicio>/Dockerfile <servicio>/` (contexto por servicio).
- **Herramienta:** `aquasec/trivy:0.75.0`, bases desde `public.ecr.aws/aquasecurity/trivy-db` y `trivy-java-db`.
- **Gate:** `--severity CRITICAL,HIGH --ignore-unfixed --ignorefile .trivyignore.yaml --exit-code 1`. La única diferencia con el pipeline es `--image-src docker` (imagen local en lugar del registry).
- **Reproducir:** `scripts/prescan-gate.sh <directorio_de_salida>`. Desde la Tarea 2.4.5 el script construye con `docker build --pull`, igual que `build-images`, para no escanear una base vieja que haya quedado en la caché local.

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

## Remediaciones (Tarea 2.4)

| Subtarea | Imagen | Cambio | Gate después | Reporte |
|---|---|---|---|---|
| 2.4.1 | `api-tarjetas` | La base `mcr.microsoft.com/dotnet/aspnet:10.0` publicada (digest `sha256:1a48394b…`, del 2026-11-05) todavía traía `apt` 2.8.3, aunque el parche `2.8.4ubuntu0.1` ya estaba en `noble-security`. La etapa runtime ahora aplica `apt-get upgrade` antes de pasar a `USER $APP_UID`. Se descartó la variante *chiseled* (sin `apt`) porque no trae `bash` y el healthcheck usa `/dev/tcp`. | ✅ `exit=0` (0 CRITICAL/HIGH con parche) | [`gate-api-tarjetas-remediado.txt`](gate-api-tarjetas-remediado.txt) |
| 2.4.2 | `api-clientes` | PyMySQL `1.1.0` → `1.1.3` (CVE-2024-36039, patch dentro de 1.1). Werkzeug `2.3.7` → `3.1.9` (CVE-2024-34069, el arreglo recién está en 3.x), lo que obliga a pasar Flask `2.3.3` → `3.1.3` y Flask-MySQL `1.5.2` → `1.6.0` (la 1.5.2 importa `_app_ctx_stack`, que Flask 3 eliminó, y la app no arrancaba). La etapa runtime aplica `apt-get upgrade` para `zlib1g` (`deb13u1`, en `stable-security`). | ✅ `exit=0` | [`gate-api-clientes-remediado.txt`](gate-api-clientes-remediado.txt) |
| 2.4.3 | `api-pagos` | Solo 1 de los 7 HIGH era de la app: `body-parser` `1.20.8` → `1.20.9` (CVE-2026-111181), actualizado en `package-lock.json` dentro del rango `~1.20.5` que fija `express` `4.22.3`. Los otros 6 (`undici` 6.28.0 y `brace-expansion` 5.0.9) venían del `npm` global que trae `node:24-alpine`. El Dockerfile pasa a multi-stage: `npm ci --omit=dev` corre en una etapa `deps` y la etapa runtime borra `npm`, `npx`, `corepack` y `yarn`, que la app no usa. `CMD` pasa de `npm start` a `node src/server.js`. | ✅ `exit=0` | [`gate-api-pagos-remediado.txt`](gate-api-pagos-remediado.txt) |
| 2.4.4 | `api-facturas` | Spring Boot `3.3.4` → `4.1.2`. Primero se probó `3.5.16` (último `3.x`): el gate seguía en `exit=1` con 13 hallazgos (7 CRITICAL), porque `spring-webmvc` CVE-2026-47884 y CVE-2026-47890 solo tienen arreglo en Spring Framework `7.0.9`. Boot `4.1.2` trae Spring Framework `7.0.10`, Tomcat `11.0.27`, Jackson `3.1.7` y Hibernate `7.4.13`. En el `pom.xml`, `spring-boot-starter-web` pasa a `spring-boot-starter-webmvc` (nombre en Boot 4). Sin cambios en el código Java ni en el Dockerfile. Decisión del equipo registrada en `docs/ESPECIFICACION.md`, Preguntas abiertas §2.6. | ✅ `exit=0` | [`gate-api-facturas-remediado.txt`](gate-api-facturas-remediado.txt) |
| 2.4.5 | `db` | Se mantiene `mariadb:11.8.9-ubi9` (último parche de 11.8 LTS). Los 45 hallazgos RPM venían de un digest viejo en la caché local: el digest actual (creado el 2026-11-05) ya no los trae. Los 26 de `gosu` 1.19 (Go `1.24.6`) también estaban en `11.8.9-noble`. `db/Dockerfile` borra `/usr/local/bin/gosu`, que el entrypoint solo usa al arrancar como root. Decisión del equipo registrada en `docs/ESPECIFICACION.md`, Preguntas abiertas §2.6. | ✅ `exit=0` | [`gate-db-remediado.txt`](gate-db-remediado.txt) |

Comprobaciones de 2.4.1: `apt` 2.8.4ubuntu0.1 instalado, usuario `1654` (no root), `LABEL com.fintechnova.grupo=grupo16` presente, puerto `8080` abierto a los 2 s con el mismo chequeo del healthcheck. hadolint informa `DL3066` (info) en `USER $APP_UID`, igual que en `develop`; queda para `.hadolint.yaml` en la Tarea 2.1.

Comprobaciones de 2.4.2: `flake8` 7.1.1 sin hallazgos, usuario `1000` (no root), `zlib1g` `1:1.3.dfsg+really1.3.1-1+deb13u1`. Prueba de integración contra la imagen `db` local con credenciales descartables: `GET /` → 200, `GET /clientes` → 200 con los datos de `01-clientes.sql`, `GET /clientes/1` → 200, `GET /clientes/99999` → 404. Esa prueba detectó la incompatibilidad de Flask-MySQL 1.5.2 con Flask 3, que el gate por sí solo no muestra.

Comprobaciones de 2.4.3: ESLint y `node --check` sin hallazgos, hadolint `v2.15.1` con `--failure-threshold warning` en `exit=0` (solo `DL3066` info, como en 2.4.1), usuario `1000` (`node`), `LABEL com.fintechnova.grupo=grupo16` presente, sin `npm`/`npx`/`corepack`/`yarn` en la imagen. Prueba de integración contra la imagen `db` local con credenciales descartables: healthcheck de Compose (`wget` a `/`) OK, `GET /` → 200, `GET /pagos` → 200 con los datos de `02-pagos.sql`, `GET /pagos/1` → 200, `GET /pagos/99999` → 404, `POST /pagos` con JSON → 201 (pasa por `body-parser` y por la API externa de cotización). Al quitar `npm`, `node` queda como PID 1 y el kernel ignora `SIGTERM` si no hay handler: `docker stop` tardaba 11 s y terminaba con `SIGKILL` (`exit=137`). Se agregó un handler de `SIGTERM` en `src/server.js` que cierra el servidor HTTP; ahora `docker stop` termina en 1 s con `exit=0`.

Comprobaciones de 2.4.4: `mvn -B verify` y `mvn -B test-compile` sin errores (`maven:3.9-eclipse-temurin-21`), hadolint `v2.15.1` en `exit=0` (solo `DL3066` info), usuario `appuser` (no root), `LABEL com.fintechnova.grupo=grupo16` presente. Prueba de integración contra la imagen `db` local con credenciales descartables: healthcheck de Compose (`wget` a `/facturas`) OK, `GET /facturas` → 200 con los datos de `03-facturas.sql`, `GET /facturas/1` → 200, `GET /facturas/99999` → 404, `POST /facturas` → 201, `PUT` → 200, `DELETE` → 204 y `GET` posterior → 404. `LocalDate` y `BigDecimal` se serializan igual que antes; con Jackson 3 las claves del JSON salen en orden alfabético, lo que no cambia el contrato. `docker stop` termina en 1 s (`exit=143`, la JVM maneja `SIGTERM`). Hibernate 7 informa `HHH100045` (`Unknown column 'RESERVED'`) al arrancar: `mysql-connector-j` 9.x consulta una columna de `INFORMATION_SCHEMA.KEYWORDS` que MariaDB no tiene. Es solo un warning mientras el dialecto quede explícito en `application.properties`: al quitarlo, la app no arranca (`Unable to determine Dialect without JDBC metadata`).

Comprobaciones de 2.4.5: se probaron tres variantes con el gate. `11.8.9-ubi9` recién descargada: `exit=1`, solo `gosu`. `11.8.9-ubi9` con `microdnf -y update`: el mismo resultado. `11.8.9-noble`: `exit=1`, `gosu` más 2 HIGH del SO. Con `gosu` borrado, el gate da `exit=0` y hadolint `v2.15.1` también `exit=0`. El contenedor corre como `mysql` (uid `999`) y tiene el `LABEL com.fintechnova.grupo=grupo16`. El healthcheck de Compose (`healthcheck.sh --connect --innodb_initialized`) queda `healthy` a los ~18 s. Los 5 init scripts cargan sus datos: 3 clientes, 2 pagos, 2 facturas, 2 transacciones y 2 tarjetas, leídos con el usuario de aplicación. `docker stop` termina en 1 s con `exit=0`. Arrancar con `--user 0` falla con `gosu: not found`; es la consecuencia aceptada de la decisión.

## Cierre de la Tarea 2.4

Corrida completa de `scripts/prescan-gate.sh` (con `--pull`) el 2026-11-10 sobre la rama de la 2.4.5: las 6 imágenes informan `GATE <servicio> exit=0` (`db`, `api-clientes`, `api-pagos`, `api-facturas`, `api-transacciones`, `api-tarjetas`). `.trivyignore.yaml` sigue vacío: ninguna remediación necesitó excepciones.

Linters de la Sección 6 de `CLAUDE.md` sobre los servicios remediados: `flake8` 7.1.1 en `api-clientes` (excluyendo el `venv/` local, que está en `.gitignore`), ESLint y `node --check` en `api-pagos`, `mvn -B verify` en `api-facturas`, `dotnet format --verify-no-changes` y `dotnet build -warnaserror` en `api-tarjetas`, y `gofmt -l` y `go vet` en `api-transacciones`: todos sin hallazgos. Hadolint con `--failure-threshold warning` da `exit=0` en los 5 Dockerfiles remediados. En `api-transacciones` y `web`, que la Tarea 2.4 no tocó, informa `DL3018` (warning), que ya estaba antes; la spec lo pasa a nivel informativo con `.hadolint.yaml` en la Tarea 2.1.

## Remediación posterior al cierre: `db` (2026-11-11)

El 2026-11-11, `scan-images: [db]` falló en el pipeline del MR !33 (commit `75c6dd7`, un cambio solo de documentación) con 7 hallazgos `HIGH`: `CVE-2026-53613` en `util-linux` `2.37.4-25.el9` y sus bibliotecas (`util-linux-core`, `libblkid`, `libfdisk`, `libmount`, `libsmartcols`, `libuuid`). La misma imagen había pasado el gate el día anterior (`develop`, `8031485`): el aviso entró a la base de Trivy después, y la base `mariadb:11.8.9-ubi9` todavía no trae el parche.

- **Cambio:** `db/Dockerfile` ejecuta `microdnf -y upgrade` solo sobre esos 7 paquetes y luego `microdnf clean all`. `.trivyignore.yaml` sigue sin excepciones.
- **Antes (local, mismos flags del gate):** `Total: 7 (HIGH: 7, CRITICAL: 0)`, `exit=1`.
- **Después:** `util-linux` `2.37.4-28.el9_9.1`, 0 hallazgos, `exit=0`.
- **Sin regresiones:** hadolint `v2.15.1` con `--failure-threshold warning` en `exit=0` (solo `DL3066` info), usuario `999` (`mysql`), `gosu` sigue ausente, el bucle de espera del entrypoint sigue en `{180..0}`. Prueba de integración con credenciales descartables: el contenedor llega a `healthy`, existen las 5 bases `db_*` y `db_clientes.clientes` devuelve los datos de `01-clientes.sql`.

Este caso muestra que el gate puede pasar a rojo sin cambios en el repositorio, cuando se publica un CVE nuevo con parche disponible.

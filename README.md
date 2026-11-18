# TP 2026 — DevOps — Grupo 16
### CI/CD, DevSecOps y despliegue de microservicios en AWS EC2 — *FinTech Nova*

| Integrante | Legajo |
|---|---|
| de la Vega, Federico Agustín | 95680 |
| Escobar, Máximo | 93052 |
| López Mora, Francisco | 96274 |
| Alfonso, Francisco | 96742 |

---

# Parte 2 — CI/CD y DevSecOps

Un pipeline de GitLab reemplaza al `deploy.sh` manual de la Parte 1: cada commit pasa por controles de seguridad, se construye y escanea una sola vez, se despliega en **Staging** (`docker-alumnos01`) y la misma imagen se promueve a Docker Hub y a **Producción** (AWS EC2).

### Pipeline

```
static (13 jobs) ──► build-images (x7) ──► scan-images (x7) ──► deploy-staging ──► verify-staging ──► dast-staging ──► promote-images (x7) ──► deploy-production ──► verify-production
```

| Etapa | Jobs | Qué hace |
|---|---|---|
| `static` | `lint-yaml`, `lint-dockerfiles`, `lint-code` (x6), `secret-detection`, `sast-semgrep`, `resolve-maven-deps`, `sca-dependencies`, `iac-misconfig` | Linters del stack, Gitleaks, Semgrep, Hadolint y Trivy sobre dependencias y `Dockerfile`. Si uno falla, no se construye nada. |
| `build` | `build-images` (x7) | Construye cada servicio con su propio contexto y lo publica en el registry del laboratorio como `<servicio>-grupo16:<sha>`. Si la imagen de ese SHA ya existe, la reutiliza. |
| `scan` | `scan-images` (x7) | Trivy sobre la imagen publicada: reporte completo, SBOM CycloneDX (`reports/sbom-<servicio>.cdx.json`) y gate `CRITICAL`/`HIGH` con parche. |
| `deploy` / `verify` | `deploy-staging`, `verify-staging`, `dast-staging` | Despliega el stack en `docker-alumnos01`, comprueba `/` y las 5 APIs por HTTPS y corre el baseline pasivo de OWASP ZAP (`reports/zap-report.html`). Una regla `FAIL` de `zap-rules.tsv` bloquea la promoción. |
| `promote` | `promote-images` (x7) | Copia la misma imagen a `docker.io/fededlv/<servicio>:<sha>` (y `:<tag>` en un `v*`). Nunca `:latest`. |
| `production` / `verify-production` | `deploy-production`, `verify-production` | Despliega por SSH en la EC2 y comprueba las 5 APIs por HTTPS y que el puerto `80` esté cerrado. |

Los jobs usan `needs:`, así que el pipeline es un DAG: cada servicio avanza en cuanto termina lo que necesita. Diagramas completos en [`docs/ESPECIFICACION.md`](docs/ESPECIFICACION.md), Parte III.

### Qué corre en cada caso

| Evento | Etapas |
|---|---|
| Merge request | `static`, `build`, `scan` |
| Push a `develop` | Lo anterior + `deploy-staging`, `verify-staging` y `dast-staging` |
| Push a `main` | Lo anterior + `promote-images`; `deploy-production` queda **manual** (botón *Play*) |
| Tag `v*` (protegido) | Igual que `main`, con `deploy-production` automático |

### Entornos

| | Staging | Producción |
|---|---|---|
| Host | VM del laboratorio `docker-alumnos01` (compartida) | EC2 `t3.medium` del Sandbox de AWS Academy |
| Registry | `$CI_REGISTRY` (laboratorio), `<servicio>-grupo16:<sha>` | Docker Hub, `docker.io/fededlv/<servicio>:<sha>` |
| Acceso | `https://docker-alumnos01:8416` (red del laboratorio) | `https://<IP pública de la sesión>` (`:443`) |
| Variables | Alcance `staging` en GitLab | Alcance `production`; `EC2_IP` y `SSH_PRIVATE_KEY` cambian en cada sesión |

### Desplegar en producción

1. Iniciar la sesión del Sandbox y la EC2.
2. Actualizar `EC2_IP` y `SSH_PRIVATE_KEY` en GitLab: `scripts/actualizar-variables-sesion.sh <IP> <ruta a vockey.pem>` (necesita `GITLAB_API_TOKEN` en el entorno local).
3. En el pipeline de `main`, accionar `deploy-production`. `verify-production` corre a continuación.

**Rollback:** Operate → Environments → `production` → *Rollback* sobre un despliegue anterior. GitLab vuelve a ejecutar el `deploy-production` de ese pipeline con su SHA (probado en la Tarea 4.4: job 112706).

### Resultados medidos

| Medición | Resultado | Evidencia |
|---|---|---|
| Vulnerabilidades, Parte 1 → Parte 2 (misma fecha y DB de Trivy) | `CRITICAL`: 28 → 0. `CRITICAL` + `HIGH` con parche: 339 → 14 (excepción temporal documentada) | [`SEGURIDAD.md`](SEGURIDAD.md) §4.2 |
| Duración del pipeline, DAG frente a serie | 9 min 35 s contra 36 min 26 s (−74 %) | [`docs/evidencia/fase5-dag-vs-serie/`](docs/evidencia/fase5-dag-vs-serie/README.md) |
| Bloqueo ante una configuración insegura | `web` como root: `iac-misconfig` y `sast-semgrep` en rojo, ninguna imagen construida | [`SEGURIDAD.md`](SEGURIDAD.md) §4.3 |

### Evidencia de Producción

Todas las capturas son de una única sesión del Sandbox (instancia `i-06122946b026b03ec`, IP `32.201.1.30`) y del [pipeline 16993](https://labsys.frc.utn.edu.ar/gitlab/desarrollo-y-operaciones-devops/tps-2026/grupo-16/tp2026-grupo16/-/pipelines/16993) de `main` (`8c87f4ce`). Detalle de la instancia en [`AWS_EC2.md`](AWS_EC2.md).

**Pipeline completo en verde** (las capturas del grafo se tomaron antes de recargar la página tras accionar `deploy-production`, por eso la insignia dice `Blocked`; la lista de pipelines lo muestra como `Passed`):

![Pipeline 16993: static, build, scan, deploy](capturas/parte2/5.4-pipeline-16993-passed-1-32-201-1-30.png)
![Pipeline 16993: verify, promote, production, verify-production](capturas/parte2/5.4-pipeline-16993-passed-2-32-201-1-30.png)

**Artifacts descargables** (reportes de los controles y de los escaneos):

![Artifacts del pipeline 16993](capturas/parte2/5.4-pipeline-16993-artifacts-1-32-201-1-30.png)
![Artifacts del pipeline 16993 (cont.)](capturas/parte2/5.4-pipeline-16993-artifacts-2-32-201-1-30.png)
![Artifacts del pipeline 16993 (cont.)](capturas/parte2/5.4-pipeline-16993-artifacts-3-32-201-1-30.png)

**Imágenes en `$CI_REGISTRY`** (log de `build-images` publicando `<servicio>-grupo16:8c87f4ce`): [api-clientes](capturas/parte2/5.4-ci-registry-build-api-clientes-32-201-1-30.png) · [api-pagos](capturas/parte2/5.4-ci-registry-build-api-pagos-32-201-1-30.png) · [api-facturas](capturas/parte2/5.4-ci-registry-build-api-facturas-32-201-1-30.png) · [api-transacciones](capturas/parte2/5.4-ci-registry-build-api-transacciones-32-201-1-30.png) · [api-tarjetas](capturas/parte2/5.4-ci-registry-build-api-tarjetas-32-201-1-30.png) · [db](capturas/parte2/5.4-ci-registry-build-db-32-201-1-30.png) · [web](capturas/parte2/5.4-ci-registry-build-web-32-201-1-30.png)

**Imágenes en Docker Hub** (`fededlv/<servicio>:8c87f4ce`): [api-clientes](capturas/parte2/5.4-dockerhub-api-clientes-32-201-1-30.png) · [api-pagos](capturas/parte2/5.4-dockerhub-api-pagos-32-201-1-30.png) · [api-facturas](capturas/parte2/5.4-dockerhub-api-facturas-32-201-1-30.png) · [api-transacciones](capturas/parte2/5.4-dockerhub-api-transacciones-32-201-1-30.png) · [api-tarjetas](capturas/parte2/5.4-dockerhub-api-tarjetas-32-201-1-30.png) · [db](capturas/parte2/5.4-dockerhub-db-32-201-1-30.png) · [web](capturas/parte2/5.4-dockerhub-web-32-201-1-30.png)

**Consola de AWS EC2:** [resumen](capturas/parte2/5.4-ec2-summary-32-201-1-30.png) · [red](capturas/parte2/5.4-ec2-networking-32-201-1-30.png) · [Security Group](capturas/parte2/5.4-ec2-security-32-201-1-30.png)

**Los 5 ABM por HTTPS en `https://32.201.1.30`** (con la [advertencia del certificado autofirmado](capturas/parte2/5.4-tls-warning-32-201-1-30.png)):

![Clientes](capturas/parte2/5.4-web-clientes-32-201-1-30.png)
![Pagos](capturas/parte2/5.4-web-pagos-32-201-1-30.png)
![Facturas](capturas/parte2/5.4-web-facturas-32-201-1-30.png)
![Transacciones](capturas/parte2/5.4-web-transacciones-32-201-1-30.png)
![Tarjetas](capturas/parte2/5.4-web-tarjetas-32-201-1-30.png)

**Rollback** (Tarea 4.4, sesión anterior): [historial del entorno](capturas/parte2/production-environments-rollback.jpg) · [job 112706](capturas/parte2/deploy-production-112706-passed.jpg)

### Documentación de la Parte 2

- 🔒 [`SEGURIDAD.md`](SEGURIDAD.md): herramientas, políticas de bloqueo, excepciones, riesgos aceptados y manejo de secretos.
- 🛠️ [`ERRORES.md`](ERRORES.md): errores de la documentación (E-01 a E-08) y errores reales de la implementación (I-01 a I-11).
- ☁️ [`AWS_EC2.md`](AWS_EC2.md): instancia de producción.
- 📐 [`docs/ESPECIFICACION.md`](docs/ESPECIFICACION.md): especificación técnica, diagramas y respuestas a las preguntas de la consigna (Parte VI.1).
- 🗂️ [`docs/adr/`](docs/adr/): decisiones de arquitectura (`ADR-001` a `ADR-007`).
- ✅ [`docs/PLAN.md`](docs/PLAN.md) y [`docs/evidencia/`](docs/evidencia/): plan de tareas y evidencia de cada una.

---

# Parte 1 — Dockerización y despliegue manual

---

## 📑 Índice

1. [Introducción](#1-introducción)
2. [Arquitectura desplegada](#2-arquitectura-desplegada)
3. [Microservicios](#3-microservicios)
4. [Dockerización](#4-dockerización)
5. [Orquestación con docker-compose](#5-orquestación-con-docker-compose)
6. [HTTPS y certificado TLS](#6-https-y-certificado-tls)
7. [Gestión de secretos](#7-gestión-de-secretos)
8. [Despliegue en AWS EC2](#8-despliegue-en-aws-ec2)
9. [Automatización (scripts)](#9-automatización-scripts)
10. [Evidencia de funcionamiento](#10-evidencia-de-funcionamiento)
11. [Preguntas teóricas](#11-preguntas-teóricas)
12. [Posibles mejoras](#12-posibles-mejoras)
13. [Imágenes en Docker Hub y documentación](#13-imágenes-en-docker-hub-y-documentación)

---

## 1. Introducción

El proyecto consistió en **dockerizar, orquestar y desplegar** una arquitectura de microservicios políglota para *FinTech Nova*, sin modificar la lógica de negocio.

El stack tiene:
- **1 frontend** (`web`): Vite + NGINX, única puerta de entrada, solo por **HTTPS**.
- **5 APIs** en lenguajes distintos: Python, Node.js, Java, Go y .NET.
- **1 base de datos** MariaDB: un solo contenedor con **5 bases** (una por API).

Todo corre en **una única instancia EC2** (`t3.medium`, Amazon Linux 2023). Las imágenes se bajan de **Docker Hub**, ninguna se buildea en la EC2.

### Decisiones de diseño principales

| Decisión | Por qué |
|---|---|
| TLS termina en NGINX (`web`) | Un solo punto de entrada cifrado. Las APIs hablan HTTP puro dentro de la red Docker. |
| Certificado generado en **runtime** | La clave privada no queda embebida en la imagen pública de Docker Hub. |
| Secretos en archivos `.env` (`env_file`) | Nada hardcodeado en el código ni en el compose. Los `.env` están en `.gitignore`. |
| Una sola instancia de MariaDB | Ahorra RAM/CPU en una EC2 chica. Se inicializa sola con `db/init-scripts/`. |
| Builds multistage | Las imágenes finales llevan solo el runtime y el artefacto, no el SDK. |
| Límites de recursos por servicio | 7 contenedores en 4 GB de RAM: el heap de la JVM se limita con `-Xmx256m`. |

---

## 2. Arquitectura desplegada

```mermaid
flowchart TD
    Internet(["Internet (usuarios)"]) -->|"HTTPS :443"| SG

    subgraph EC2 ["AWS EC2 t3.medium — Amazon Linux 2023"]
        SG["Security Group tp-devops-https<br>22: solo IP del grupo<br>443: 0.0.0.0/0<br>80: CERRADO"] --> NGINX

        subgraph NET ["Red Docker: tp-network (bridge)"]
            NGINX["web<br>NGINX + Vite<br>TLS self-signed (runtime)"]

            NGINX -->|"/api/clientes"| C["api-clientes<br>Python Flask"]
            NGINX -->|"/api/pagos"| P["api-pagos<br>Node.js Express"]
            NGINX -->|"/api/facturas"| F["api-facturas<br>Java Spring Boot"]
            NGINX -->|"/api/transacciones"| T["api-transacciones<br>Go"]
            NGINX -->|"/api/tarjetas"| TJ["api-tarjetas<br>.NET Minimal API"]

            C --> DB
            P --> DB
            F --> DB
            T --> DB
            TJ --> DB
            DB[("db — MariaDB 11.8<br>db_clientes · db_pagos · db_facturas<br>db_transacciones · db_tarjetas")]
            VOL[["volumen db-data"]] -.- DB
        end
    end

    P -.->|"HTTPS saliente"| EXT1["open.er-api.com<br>(tipo de cambio ARS→USD)"]
    T -.->|"HTTPS saliente"| EXT2["ipwho.is<br>(geolocalización de IP)"]
```

- Solo `web` publica un puerto al host (`443:443`). Las APIs y la DB **no** se ven desde afuera.
- Las APIs llegan a la DB por el nombre del servicio (`DB_HOST=db`), usando el DNS interno de Docker.

---

## 3. Microservicios

| Servicio | Stack | Base de datos | API externa | Puerto interno |
|---|---|---|---|---|
| `web` | Vite (JS) + NGINX | — | — | 443 (publicado) |
| `api-clientes` | Python 3.11 / Flask | `db_clientes` | — | 8080 |
| `api-pagos` | Node.js 20 / Express | `db_pagos` | ✅ tipo de cambio | 8080 |
| `api-facturas` | Java 21 / Spring Boot / Maven | `db_facturas` | — | 8080 |
| `api-transacciones` | Go 1.22 / net/http | `db_transacciones` | ✅ geolocalización | 8080 |
| `api-tarjetas` | .NET 8 / Minimal API | `db_tarjetas` | — | 8080 |
| `db` | MariaDB `11.8.9-ubi9` | las 5 | — | 3306 |

---

## 4. Dockerización

Cada servicio tiene su `Dockerfile` y su `.dockerignore`. Todos los builds se corren **desde la raíz del repo** (`-f <servicio>/Dockerfile .`).

| Servicio | Multistage | Imagen de build | Imagen final | Notas |
|---|:---:|---|---|---|
| `web` | ✅ | `node:20-alpine` | `nginx:alpine` | Copia solo `dist/`, el `nginx.conf` y el `entrypoint.sh`. |
| `api-clientes` | ✅ | `python:3.11-slim` | `python:3.11-slim` | venv en `/opt/venv`, usuario no-root `appuser`. |
| `api-pagos` | — | — | `node:20-alpine` | `npm ci --only=production`, usuario no-root `node`. |
| `api-facturas` | ✅ | `maven:3.9-eclipse-temurin-21` | `eclipse-temurin:21-jre` | Las dependencias se resuelven antes de copiar `src/` (aprovecha la caché). JVM con `-Xmx256m`. |
| `api-transacciones` | ✅ | `golang:1.22` | `alpine` | Binario estático (`CGO_ENABLED=0`). La imagen final lleva solo el binario. |
| `api-tarjetas` | ✅ | `dotnet/sdk:8.0` | `dotnet/aspnet:8.0` | `dotnet publish -c Release`, corre con `$APP_UID` (no-root). |
| `db` | — | — | `mariadb:11.8.9-ubi9` | Copia `init-scripts/` a `/docker-entrypoint-initdb.d`, corre como `mysql`. |

**¿Por qué multistage?** En los lenguajes compilados (Java, Go, .NET y Vite) el SDK pesa cientos de MB y en producción no hace falta. En la imagen final queda solo el `.jar`, el binario, el `publish/` o el `dist/`.

---

## 5. Orquestación con docker-compose

El [`docker-compose.yml`](docker-compose.yml) cumple con:

- **Solo `image:`** desde Docker Hub (sin `build:`).
- **Red compartida** `tp-network` (bridge) para los 7 contenedores.
- **`env_file`** por servicio, centralizados en `envs/`.
- **`depends_on: db`** en las APIs, y `web` depende de las 5 APIs.
- **`restart: always`** en todos.
- **Volumen persistente** `db-data` para MariaDB.
- **Límites de recursos** (`deploy.resources.limits`):

| Servicio | CPU | Memoria |
|---|---|---|
| db | 0.5 | 512 MB |
| api-facturas | 0.5 | 512 MB |
| api-clientes | 0.25 | 256 MB |
| api-pagos | 0.25 | 256 MB |
| api-tarjetas | 0.25 | 256 MB |
| api-transacciones | 0.25 | 128 MB |
| web | 0.25 | 128 MB |

Java es el que más memoria pide, por eso tiene 512 MB y el heap acotado a 256 MB (deja margen para metaspace y threads). Go, con un binario estático, anda bien con 128 MB.

---

## 6. HTTPS y certificado TLS

- NGINX escucha **solo en `443 ssl`**. El puerto 80 no existe en el `nginx.conf`, ni en el compose, ni en el Security Group.
- El certificado autofirmado se genera **en runtime**, en [`web/entrypoint.sh`](web/entrypoint.sh):

```sh
openssl req -x509 -nodes -days 365 -newkey rsa:2048 \
  -keyout /etc/nginx/ssl/key.pem -out /etc/nginx/ssl/cert.pem \
  -subj "/CN=tp-devops-grupo16"
nginx -t && exec nginx -g 'daemon off;'
```

- **¿Por qué en runtime y no en build-time?** Si se genera en el `Dockerfile`, la clave privada queda en una capa de la imagen pública y cualquiera puede descargarla. En runtime se crea al arrancar el contenedor y nunca pasa por git ni por Docker Hub.
- `*.pem`, `*.key` y `*.crt` además están en el `.gitignore`.
- La advertencia del navegador por certificado no confiable es esperada ([captura](capturas/advertencia_tls.png)).

---

## 7. Gestión de secretos

- Las credenciales de la DB viven en `envs/*.env` (`db.env`, `api-*.env`). En el repo solo están los `env.example`, como plantilla.
- `.gitignore` excluye `*.env`, `.env` y `.env.*`, y deja pasar únicamente los `.env.example`.
- `deploy.sh` lleva la carpeta `envs/` a la EC2 por **SCP**, nunca por git.
- El compose las inyecta con `env_file:`. No hay ninguna contraseña escrita en el YAML.

Más detalle: ver los `SEGURIDAD.md` de cada servicio.

---

## 8. Despliegue en AWS EC2

| Dato | Valor (última sesión: 06/10/2026) |
|---|---|
| Instancia | `tp-devops-2026-ec2` — `t3.medium` |
| SO | Amazon Linux 2023 |
| Región / AZ | `us-east-1` / `us-east-1a` |
| IP pública | `44.202.101.129` |
| Security Group | `tp-devops-https`: 22 (solo IP del grupo), 443 (0.0.0.0/0), **80 cerrado** |
| Acceso | SSH con `ec2-user` + `vockey.pem` |

Configuración completa (VPC, subnet, reglas de entrada y salida, preparación de la instancia): **[AWS_EC2.md](AWS_EC2.md)**.

---

## 9. Automatización (scripts)

### `build_and_push.sh`
Buildea las 7 imágenes desde la raíz y las sube a Docker Hub.
```sh
./build_and_push.sh <usuario-dockerhub>
```

### `deploy.sh`
Deja una instancia **nueva** lista y el stack levantado, de punta a punta:
```sh
./deploy.sh <IP_EC2> <ruta_key.pem>
```
1. **Provisiona** la instancia: instala Docker y el plugin de Compose si no están, y agrega `ec2-user` al grupo `docker`.
2. **Copia** por SCP el `docker-compose.yml`, la carpeta `envs/` y `db/init-scripts/`.
3. **Despliega**: `docker compose pull` + `docker compose up -d`.
4. **Smoke tests**: hace `curl -k` a `/` y a los 5 `/api/*`, con **reintentos** (12 × 5 s) hasta recibir `200`. Así se cubre el arranque lento de Spring Boot.

Esto responde a la limitación del Learner Lab: cada sesión trae IP, SG y llaves nuevas.

---

## 10. Evidencia de funcionamiento

### 10.1 Imágenes en Docker Hub
![api-clientes y api-pagos](capturas/img_pagos_clientes.png)
![api-facturas, api-transacciones y web](capturas/img_web_transacciones.png)
![api-tarjetas y db](capturas/img_db_tarjetas.png)

### 10.2 Configuración de la EC2
![Detalle de la instancia](capturas/ec2_instance_details.png)
![Resumen de la instancia](capturas/ec2_instance_summary.png)
![Networking](capturas/ec2_networking.png)
![Security Group](capturas/ec2_security.png)

### 10.3 Contenedores corriendo en la EC2
![docker compose ps](capturas/estado_contenedores_ec2.png)

### 10.4 Pruebas por consola (curl HTTPS)
![curls](capturas/curls.png)

### 10.5 Frontend: ABM de las 5 entidades
![Advertencia TLS](capturas/advertencia_tls.png)
![Clientes](capturas/serv_clientes.png)
![Pagos](capturas/serv_pagos.png)
![Facturas](capturas/serv_factura.png)
![Tarjetas](capturas/serv_tarjetas.png)
![Transacciones](capturas/serv_transacciones.png)

### 10.6 Ejecución de deploy.sh
![deploy.sh parte 1](capturas/scripts1.png)
![deploy.sh parte 2](capturas/script2.png)

---

## 11. Preguntas teóricas

**1. ¿Ventajas y desventajas de una sola instancia de MariaDB para los 5 microservicios?**
- ✅ Consume mucha menos RAM y CPU que 5 motores en paralelo (clave en una `t3.medium`). Es un solo contenedor para inicializar, respaldar y mantener.
- ❌ Es un **único punto de falla**: si la DB cae, caen las 5 APIs. Además, la carga de una API (I/O, conexiones) afecta a las demás, y se pierde parte del aislamiento entre microservicios.

**2. ¿Qué servicios necesitan multistage y cuáles no tanto?**
- **Lo necesitan** los compilados: Java, Go, .NET y la web con Vite. Para compilar hacen falta Maven/JDK, el Go SDK, el .NET SDK o Node, pero para correr alcanza con un JRE, un binario, el runtime `aspnet` o NGINX sirviendo `dist/`.
- **No tanto** los interpretados: Python y Node backend. El intérprete tiene que estar en la imagen final igual, así que la ganancia es menor, aunque en Python se usó un builder para el venv.

**3. Si la API externa está caída, ¿qué pasa con el ABM?**
- **No se rompe.** `api-pagos` y `api-transacciones` capturan el error de la llamada externa (con timeout de 5 s en Go) y guardan el registro igual, con el campo enriquecido vacío.
- Lo vimos en la práctica: `ipapi.co` limitaba por rate limit a las IPs de AWS y las transacciones se guardaban con `pais` vacío. Se migró a `ipwho.is` (ver [ERRORES.md](ERRORES.md)).

**4. ¿Cómo evitaron subir contraseñas y certificado al repo?**
- **Contraseñas:** en archivos `.env` ignorados por git, inyectados con `env_file` y copiados a la EC2 por SCP.
- **Certificado:** se genera en runtime con `entrypoint.sh`, así que nunca existe en el repo ni en la imagen. Además `*.pem` y `*.key` están en `.gitignore`.

---

## 12. Posibles mejoras

- **Certificado de una CA real** (Let's Encrypt) con un dominio propio, para que no aparezca la advertencia del navegador.
- **Usuario no-root en todas las imágenes**: falta en `api-facturas` y `api-transacciones`, y en Go se podría usar `scratch` o `distroless`.
- **Healthchecks** en el compose (`depends_on: condition: service_healthy`), para que las APIs esperen a que MariaDB esté lista de verdad.
- **Desacoplar la DB**: una por servicio, o un servicio administrado como RDS, para eliminar el punto único de falla.
- **CI/CD** (GitHub/GitLab Actions): build, escaneo con Trivy y push automático en cada commit.
- **Gestor de secretos** (AWS Secrets Manager / SSM Parameter Store) en lugar de copiar `.env` por SCP.
- **Tags inmutables por commit** en vez de versiones manuales.

---

## 13. Imágenes en Docker Hub y documentación

### Imágenes
| Servicio | Imagen |
|---|---|
| web | [maxiescgit/web:1.0.1](https://hub.docker.com/r/maxiescgit/web) |
| api-clientes | [fededlv/api-clientes:1.0.0](https://hub.docker.com/r/fededlv/api-clientes) |
| api-pagos | [fededlv/api-pagos:1.0.0](https://hub.docker.com/r/fededlv/api-pagos) |
| api-facturas | [maxiescgit/api-facturas:1.0.0](https://hub.docker.com/r/maxiescgit/api-facturas) |
| api-transacciones | [maxiescgit/api-transacciones:1.0.1](https://hub.docker.com/r/maxiescgit/api-transacciones) |
| api-tarjetas | [franlopezmora/api-tarjetas:1.0.0](https://hub.docker.com/r/franlopezmora/api-tarjetas) |
| db | [franlopezmora/db:1.0.0](https://hub.docker.com/r/franlopezmora/db) |

### Documentación
- 🛠️ [ERRORES.md](ERRORES.md): errores encontrados y cómo se resolvieron
- 🔒 SEGURIDAD.md: [api-clientes](api-clientes/SEGURIDAD.md) · [api-pagos](api-pagos/SEGURIDAD.md) · [api-facturas](api-facturas/SEGURIDAD.md) · [api-transacciones](api-transacciones/SEGURIDAD.md) · [web](web/SEGURIDAD.md)
- ☁️ [AWS_EC2.md](AWS_EC2.md): configuración de la instancia
- 📄 [enunciado-tp.md](enunciado-tp.md): consigna original

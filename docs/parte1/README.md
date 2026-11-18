# Parte 1 — Dockerización y despliegue manual

**TP 2026 — DevOps — Grupo 16 · FinTech Nova**

> **Documento histórico.** Describe la entrega de la Parte 1 (octubre de 2026): imágenes construidas a mano, publicadas en Docker Hub y desplegadas en una EC2 con `deploy.sh`. El estado actual del proyecto (pipeline de GitLab, Staging y Producción) está en el [`README.md`](../../README.md) principal. Algunos detalles de esta página ya cambiaron en la Parte 2: versiones de las imágenes base, contexto de build por servicio, usuarios no-root en las 7 imágenes, healthchecks y tags inmutables por commit.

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
14. [Errores de la Parte 1](#errores-de-la-parte-1)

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

El [`docker-compose.yml`](../../docker-compose.yml) cumple con:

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
- El certificado autofirmado se genera **en runtime**, en [`web/entrypoint.sh`](../../web/entrypoint.sh):

```sh
openssl req -x509 -nodes -days 365 -newkey rsa:2048 \
  -keyout /etc/nginx/ssl/key.pem -out /etc/nginx/ssl/cert.pem \
  -subj "/CN=tp-devops-grupo16"
nginx -t && exec nginx -g 'daemon off;'
```

- **¿Por qué en runtime y no en build-time?** Si se genera en el `Dockerfile`, la clave privada queda en una capa de la imagen pública y cualquiera puede descargarla. En runtime se crea al arrancar el contenedor y nunca pasa por git ni por Docker Hub.
- `*.pem`, `*.key` y `*.crt` además están en el `.gitignore`.
- La advertencia del navegador por certificado no confiable es esperada ([captura](../../capturas/parte1/advertencia_tls.png)).

---

## 7. Gestión de secretos

- Las credenciales de la DB viven en `envs/*.env` (`db.env`, `api-*.env`). En el repo solo están los `env.example`, como plantilla.
- `.gitignore` excluye `*.env`, `.env` y `.env.*`, y deja pasar únicamente los `.env.example`.
- `deploy.sh` lleva la carpeta `envs/` a la EC2 por **SCP**, nunca por git.
- El compose las inyecta con `env_file:`. No hay ninguna contraseña escrita en el YAML.

Más detalle en los documentos de seguridad de cada servicio (sección 13).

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

### [`build_and_push.sh`](scripts/build_and_push.sh)
Buildea las 7 imágenes desde la raíz y las sube a Docker Hub.
```sh
./docs/parte1/scripts/build_and_push.sh <usuario-dockerhub>
```

### [`deploy.sh`](scripts/deploy.sh)
Deja una instancia **nueva** lista y el stack levantado, de punta a punta:
```sh
./docs/parte1/scripts/deploy.sh <IP_EC2> <ruta_key.pem>
```
1. **Provisiona** la instancia: instala Docker y el plugin de Compose si no están, y agrega `ec2-user` al grupo `docker`.
2. **Copia** por SCP el `docker-compose.yml`, la carpeta `envs/` y `db/init-scripts/`.
3. **Despliega**: `docker compose pull` + `docker compose up -d`.
4. **Smoke tests**: hace `curl -k` a `/` y a los 5 `/api/*`, con **reintentos** (12 × 5 s) hasta recibir `200`. Así se cubre el arranque lento de Spring Boot.

Esto responde a la limitación del Learner Lab: cada sesión trae IP, SG y llaves nuevas.

---

## 10. Evidencia de funcionamiento

### 10.1 Imágenes en Docker Hub
![api-clientes y api-pagos](../../capturas/parte1/img_pagos_clientes.png)
![api-facturas, api-transacciones y web](../../capturas/parte1/img_web_transacciones.png)
![api-tarjetas y db](../../capturas/parte1/img_db_tarjetas.png)

### 10.2 Configuración de la EC2
![Detalle de la instancia](../../capturas/parte1/ec2_instance_details.png)
![Resumen de la instancia](../../capturas/parte1/ec2_instance_summary.png)
![Networking](../../capturas/parte1/ec2_networking.png)
![Security Group](../../capturas/parte1/ec2_security.png)

### 10.3 Contenedores corriendo en la EC2
![docker compose ps](../../capturas/parte1/estado_contenedores_ec2.png)

### 10.4 Pruebas por consola (curl HTTPS)
![curls](../../capturas/parte1/curls.png)

### 10.5 Frontend: ABM de las 5 entidades
![Advertencia TLS](../../capturas/parte1/advertencia_tls.png)
![Clientes](../../capturas/parte1/serv_clientes.png)
![Pagos](../../capturas/parte1/serv_pagos.png)
![Facturas](../../capturas/parte1/serv_factura.png)
![Tarjetas](../../capturas/parte1/serv_tarjetas.png)
![Transacciones](../../capturas/parte1/serv_transacciones.png)

### 10.6 Ejecución de deploy.sh
![deploy.sh parte 1](../../capturas/parte1/scripts1.png)
![deploy.sh parte 2](../../capturas/parte1/script2.png)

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
- Lo vimos en la práctica: `ipapi.co` limitaba por rate limit a las IPs de AWS y las transacciones se guardaban con `pais` vacío. Se migró a `ipwho.is` (ver [Errores de la Parte 1](#errores-de-la-parte-1)).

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
- 🛠️ [Errores de la Parte 1](#errores-de-la-parte-1) y por servicio: [api-clientes](servicios/api-clientes/ERRORES.md) · [api-pagos](servicios/api-pagos/ERRORES.md) · [api-facturas](servicios/api-facturas/ERRORES.md) · [api-transacciones](servicios/api-transacciones/ERRORES.md) · [web](servicios/web/ERRORES.md)
- 🔒 SEGURIDAD.md: [api-clientes](servicios/api-clientes/SEGURIDAD.md) · [api-pagos](servicios/api-pagos/SEGURIDAD.md) · [api-facturas](servicios/api-facturas/SEGURIDAD.md) · [api-transacciones](servicios/api-transacciones/SEGURIDAD.md) · [web](servicios/web/SEGURIDAD.md)
- ☁️ [AWS_EC2.md](AWS_EC2.md): configuración de la instancia de la Parte 1

---

## Errores de la Parte 1

Errores del despliegue manual con `deploy.sh`. Los errores de cada servicio están en `servicios/<servicio>/ERRORES.md` (sección 13).

| Error | Causa | Solución |
|---|---|---|
| `deploy.sh` falla con `env file /home/ec2-user/tp-grupo16/api-pagos.env not found` | Los `.env` se centralizaron en la carpeta `envs/`, pero el `docker-compose.yml` seguía buscándolos en la raíz | Se actualizaron los `env_file` del compose para apuntar a `envs/<servicio>.env` |
| El smoke test de `deploy.sh` recibe `500` en 4 APIs y `502` en `api-facturas` | El hostname de la DB en los `.env` no coincidía con el nombre del servicio en el compose | Se corrigió `DB_HOST=db`. Al volver a correr `deploy.sh`, se copian los `.env` corregidos y `docker compose up -d` recrea las APIs |
| `api-facturas` responde `502` en el smoke test | El script esperaba 25 s fijos y Spring Boot todavía no había terminado de arrancar | Reintentos en el smoke test (12 × 5 s) hasta recibir `200` en cada endpoint |
| Las transacciones se guardan con el campo `pais` vacío | `ipapi.co` limita por *rate limit* a las IPs de AWS; `api-transacciones` captura el error y guarda la transacción sin país | Se cambió la API externa a `ipwho.is` en `geolocation.go` y se volvió a publicar la imagen |

# FinTech Nova — CI/CD y DevSecOps

**TP 2026 · Desarrollo y Operaciones (DevOps) · UTN FRC · Grupo 16**

> [!NOTE]
> Este repositorio es un **mirror público para portfolio** del trabajo práctico desarrollado originalmente en el GitLab institucional de la UTN FRC (Labsis). Como los enlaces a pipelines y entornos de Labsis requieren acceso a la red universitaria, toda la evidencia de ejecuciones, reportes de seguridad y despliegue en AWS EC2 está incluida en este repositorio (sección [Evidencia](#7-evidencia) y carpeta [`capturas/`](capturas/)).

**Equipo:** Federico Agustín de la Vega · Máximo Escobar · Francisco López Mora · Francisco Alfonso

FinTech Nova es una plataforma bancaria de microservicios políglota: un frontend y 5 APIs en Python, Node.js, Java, Go y .NET sobre una base MariaDB compartida. En la [Parte 1](docs/parte1/README.md) el stack se dockerizó y se desplegó a mano en AWS EC2 con un script local. En esta **Parte 2**, un pipeline de GitLab automatiza todo el ciclo: cada cambio pasa por controles de seguridad, se construye y escanea una sola vez, se prueba en **Staging** y la misma imagen se promueve a **Producción**.

```
Evento → Controles estáticos → Build → Scan → Staging (deploy + verify + DAST) → Promoción → Producción (deploy + verify)
```

**Accesos rápidos:** [Docker Hub `fededlv`](https://hub.docker.com/u/fededlv) · [Seguridad](SEGURIDAD.md) · [Errores](ERRORES.md) · [AWS EC2](AWS_EC2.md) · [Sprint Demo](docs/presentacion/DEMO_CTO.md) · [Pipelines Labsis *(red UTN)*](https://labsys.frc.utn.edu.ar/gitlab/desarrollo-y-operaciones-devops/tps-2026/grupo-16/tp2026-grupo16/-/pipelines)

---

## Índice

1. [Arquitectura](#1-arquitectura)
2. [Pipeline](#2-pipeline)
3. [Seguridad integrada](#3-seguridad-integrada)
4. [Mejoras respecto de la Parte 1](#4-mejoras-respecto-de-la-parte-1)
5. [Operación](#5-operación)
6. [Resultados medidos](#6-resultados-medidos)
7. [Evidencia](#7-evidencia)
8. [Estructura del repositorio](#8-estructura-del-repositorio)
9. [Documentación](#9-documentación)

---

## 1. Arquitectura

### Entornos y promoción de imágenes

La imagen se construye **una sola vez** por commit. Staging y Producción ejecutan exactamente la misma imagen (mismo digest), identificada por el SHA corto del commit.

```mermaid
flowchart TB
    DEV(["Equipo<br>push / merge request"]) --> GL["GitLab LabSys<br>repositorio + CI/CD"]

    subgraph LAB ["Red del laboratorio UTN FRC"]
        GL --> RUN["Runner runner-without-dind<br>controles · build · scan · promote · deploy prod"]
        RUN -->|"push &lt;servicio&gt;-grupo16:&lt;sha&gt;"| REG[("Registry del laboratorio<br>$CI_REGISTRY")]
        RUN_STG["Runner ssh-docker-alumnos01"] -->|"pull"| REG
        RUN_STG -->|"docker compose up"| STG["STAGING<br>VM docker-alumnos01 :8416"]
        RUN -->|"verify + DAST (ZAP)"| STG
    end

    subgraph CLOUD ["Internet"]
        RUN -->|"promote &lt;servicio&gt;:&lt;sha&gt;<br>(sin :latest)"| DH[("Docker Hub<br>docker.io/fededlv")]
        subgraph AWS ["PRODUCCIÓN — AWS Academy Sandbox"]
            SG["Security Group<br>443 público · 22 solo IP del laboratorio · 80 cerrado"] --> EC2["EC2 t3.medium<br>web + 5 APIs + MariaDB"]
        end
        RUN ==>|"deploy por SSH"| EC2
        EC2 -.->|"pull con token de solo lectura"| DH
        RUN ==>|"verify HTTPS :443 y :80 cerrado"| SG
    end
```

### Aplicación

`web` (NGINX) es el único punto de entrada y solo escucha HTTPS en `:443`. Las APIs y la base no publican puertos.

```mermaid
flowchart LR
    U(["Usuario"]) -->|"HTTPS :443"| WEB["web<br>Vite + NGINX<br>TLS en runtime"]
    WEB -->|"/api/clientes"| C["api-clientes<br>Python · Flask"]
    WEB -->|"/api/pagos"| P["api-pagos<br>Node.js · Express"]
    WEB -->|"/api/facturas"| F["api-facturas<br>Java · Spring Boot"]
    WEB -->|"/api/transacciones"| T["api-transacciones<br>Go"]
    WEB -->|"/api/tarjetas"| TJ["api-tarjetas<br>.NET Minimal API"]
    C & P & F & T & TJ --> DB[("db · MariaDB 11.8<br>5 bases lógicas")]
    P -.->|"tipo de cambio"| EXT1["open.er-api.com"]
    T -.->|"geolocalización"| EXT2["ipwho.is"]
```

| Servicio | Stack | Imagen final | Usuario |
|---|---|---|---|
| `web` | Vite + NGINX | `nginx:1.30-alpine` | `nginx` |
| `api-clientes` | Python 3.12 / Flask | `python:3.12-slim` | `appuser` |
| `api-pagos` | Node.js 24 / Express | `node:24-alpine` | `node` |
| `api-facturas` | Java 21 / Spring Boot | `eclipse-temurin:21-jre-alpine` | `appuser` |
| `api-transacciones` | Go 1.27 | `alpine:3.24` | `appuser` |
| `api-tarjetas` | .NET 10 / Minimal API | `mcr.microsoft.com/dotnet/aspnet:10.0` | `$APP_UID` |
| `db` | MariaDB | `mariadb:11.8.9-ubi9` | `mysql` |

---

## 2. Pipeline

Definido en [`.gitlab-ci.yml`](.gitlab-ci.yml). Los jobs usan `needs:`, así que el pipeline es un **DAG**: los controles estáticos corren en paralelo entre sí, las 7 imágenes se construyen y escanean en paralelo (`parallel: matrix`) y cada servicio avanza en cuanto termina lo que necesita.

```mermaid
flowchart LR
    subgraph STATIC ["static · 13 jobs en paralelo"]
        direction TB
        Q["Calidad<br>lint-yaml · lint-dockerfiles<br>lint-code x6"]
        S1["🔒 secret-detection<br>Gitleaks"]
        S2["🔒 sast-semgrep<br>Semgrep"]
        S3["🔒 sca-dependencies<br>Trivy fs"]
        S4["🔒 iac-misconfig<br>Trivy config"]
    end
    STATIC --> BUILD["build-images x7<br>registry del laboratorio"]
    BUILD --> SCAN["🔒 scan-images x7<br>Trivy + SBOM"]
    SCAN --> DEP_S["deploy-staging"]
    DEP_S --> VER_S["verify-staging<br>HTTPS x6"]
    VER_S --> DAST["🔒 dast-staging<br>OWASP ZAP"]
    DAST --> PROMO["promote-images x7<br>Docker Hub"]
    PROMO --> DEP_P["deploy-production<br>EC2 por SSH"]
    DEP_P --> VER_P["verify-production<br>HTTPS x6 + :80 cerrado"]
```

🔒 = control de seguridad. Todos son **bloqueantes**: ninguno usa `allow_failure`.

| Etapa | Jobs | Qué hace |
|---|---|---|
| `static` | `lint-yaml`, `lint-dockerfiles`, `lint-code` (x6), `secret-detection`, `sast-semgrep`, `resolve-maven-deps`, `sca-dependencies`, `iac-misconfig` | Linters de cada lenguaje, política del compose, secretos, SAST, dependencias y `Dockerfile`. Si uno falla, no se construye nada. |
| `build` | `build-images` (x7) | Construye cada servicio con su propio contexto y lo publica como `$CI_REGISTRY/<servicio>-grupo16:<sha>`. Si la imagen de ese SHA ya existe, la reutiliza. |
| `scan` | `scan-images` (x7) | Trivy sobre la imagen publicada: reporte completo, SBOM CycloneDX y gate `CRITICAL`/`HIGH` con parche. |
| `deploy` / `verify` | `deploy-staging`, `verify-staging`, `dast-staging` | Despliega en `docker-alumnos01`, comprueba `/` y las 5 APIs por HTTPS y corre el baseline pasivo de OWASP ZAP. |
| `promote` | `promote-images` (x7) | Copia la misma imagen a `docker.io/fededlv/<servicio>:<sha>` (y `:<tag>` en un `v*`). Nunca `:latest`. |
| `production` / `verify-production` | `deploy-production`, `verify-production` | Despliega por SSH en la EC2, comprueba las 5 APIs por HTTPS y que el puerto `80` esté cerrado. |

### Qué corre en cada caso

| Evento | Etapas |
|---|---|
| Merge request | `static`, `build`, `scan` |
| Push a `develop` | Lo anterior + `deploy-staging`, `verify-staging` y `dast-staging` |
| Push a `main` | Lo anterior + `promote-images`; `deploy-production` queda **manual** (botón *Play*) |
| Tag `v*` (protegido) | Igual que `main`, con `deploy-production` automático |

`develop` y `main` son ramas protegidas; los cambios se integran por merge request.

---

## 3. Seguridad integrada

| Categoría | Herramienta | Política |
|---|---|---|
| Secretos | Gitleaks (todo el historial) | Corta ante cualquier hallazgo |
| SAST | Semgrep | Corta en severidad `ERROR` |
| Dependencias (SCA) | Trivy `fs` | Corta en `CRITICAL`/`HIGH` con parche |
| Infraestructura como código | Trivy `config` + `scripts/validate-compose-policy.sh` | Corta en `CRITICAL`/`HIGH`; el script exige en el compose un solo puerto publicado (`443`), sin `80`, sin tags fijos, sin `privileged`, con healthcheck y límites de recursos |
| Imágenes | Trivy `image` + SBOM CycloneDX | Corta en `CRITICAL`/`HIGH` con parche; las excepciones vencen ([`.trivyignore.yaml`](.trivyignore.yaml)) |
| Aplicación en ejecución (DAST) | OWASP ZAP baseline contra Staging | Corta ante una regla `FAIL` de [`zap-rules.tsv`](zap-rules.tsv); nunca se escanea Producción |

Los secretos viven solo en variables de CI/CD enmascaradas y protegidas, con alcance por entorno. El login a los registries usa `--password-stdin` y `docker logout` aunque el despliegue falle. El detalle de herramientas, hallazgos, excepciones y riesgos aceptados está en [`SEGURIDAD.md`](SEGURIDAD.md).

---

## 4. Mejoras respecto de la Parte 1

### Oportunidades de mejora de la Parte 1

| Mejora propuesta en la Parte 1 | Estado | Cómo se resolvió |
|---|---|---|
| CI/CD con build, escaneo y push automático | ✅ Implementada | Pipeline de GitLab con 6 categorías de controles bloqueantes |
| Tags inmutables por commit | ✅ Implementada | `:<sha>` en ambos registries; un SHA corresponde a una sola imagen y nunca se publica `:latest` ([`ADR-005`](docs/adr/ADR-005.md)) |
| Usuario no-root en todas las imágenes | ✅ Implementada | Las 7 imágenes declaran `USER` no-root, incluidas `web`, `api-facturas` y `api-transacciones` |
| Healthchecks en el compose | ✅ Implementada | `healthcheck` en los 7 servicios y `depends_on: condition: service_healthy`; el deploy espera con `up --wait` |
| Gestor de secretos en lugar de copiar `.env` a mano | 🟡 Parcial | Los `.env` se generan en el job a partir de variables de CI/CD enmascaradas; no hay un gestor externo como AWS Secrets Manager |
| Certificado de una CA real | ⏳ Pendiente | Requiere un dominio propio; la IP de la EC2 cambia en cada sesión del Sandbox |
| Desacoplar la base de datos | ⏳ Pendiente | Sigue una instancia de MariaDB con 5 bases ([`M-04`](docs/MEJORAS.md) propone usuarios por servicio) |

Además, se actualizaron los runtimes a versiones con soporte vigente (Go, Node.js, .NET, Python, NGINX y Alpine), cada servicio se construye con su propio contexto y la verificación del despliegue pasó del script local a jobs del pipeline.

### Mejoras opcionales de la Parte 2

| Mejora | Estado | Evidencia |
|---|---|---|
| **M-01** SBOM CycloneDX por imagen | ✅ Implementada | [`docs/evidencia/mejoras/m01-sbom/`](docs/evidencia/mejoras/m01-sbom/README.md) |
| **M-02** DAST con OWASP ZAP contra Staging | ✅ Implementada | [`docs/evidencia/mejoras/m02-dast/`](docs/evidencia/mejoras/m02-dast/README.md) |
| **M-03** Firma de imágenes con Cosign | 📐 Diseñada | [`ADR-008`](docs/adr/ADR-008.md) |

Las mejoras registradas para entregas futuras (`M-04` a `M-10`) están en [`docs/MEJORAS.md`](docs/MEJORAS.md).

---

## 5. Operación

| | Staging | Producción |
|---|---|---|
| Host | VM del laboratorio `docker-alumnos01` (compartida) | EC2 `t3.medium` del Sandbox de AWS Academy |
| Registry | `$CI_REGISTRY/<servicio>-grupo16:<sha>` | `docker.io/fededlv/<servicio>:<sha>` |
| Acceso | `https://docker-alumnos01:8416` (red del laboratorio) | `https://<IP pública de la sesión>` |
| Variables | Alcance `staging` en GitLab | Alcance `production`; `EC2_IP` y `SSH_PRIVATE_KEY` cambian en cada sesión |

### Desplegar en producción

1. Iniciar la sesión del Sandbox y lanzar la EC2 (configuración en [`AWS_EC2.md`](AWS_EC2.md)).
2. Actualizar las variables de la sesión: `scripts/actualizar-variables-sesion.sh <IP> <ruta a vockey.pem>` (necesita `GITLAB_API_TOKEN` en el entorno local).
3. En el pipeline de `main`, accionar `deploy-production`. `verify-production` corre a continuación.

El job deja la instancia lista desde cero: instala Docker y el plugin de Compose si faltan, copia la configuración y levanta el stack.

### Rollback

Operate → Environments → `production` → *Rollback* sobre un despliegue anterior. GitLab vuelve a ejecutar el `deploy-production` de ese pipeline con su SHA. Se probó en la Tarea 4.4 ([job 112706](capturas/parte2/deploy-production-112706-passed.jpg)).

### Levantar el stack localmente

```sh
cp .env.example .env              # completar IMAGE_TAG con un SHA publicado
cp envs/db.env.example envs/db.env
cp envs/env.example envs/api-clientes.env   # repetir para cada API
docker compose up -d --wait
```

---

## 6. Resultados medidos

| Medición | Resultado | Evidencia |
|---|---|---|
| Vulnerabilidades, Parte 1 → Parte 2 (misma fecha y DB de Trivy) | `CRITICAL`: 28 → 0. `CRITICAL` + `HIGH` con parche: 339 → 14 (excepción temporal documentada) | [`SEGURIDAD.md`](SEGURIDAD.md) §4.2 |
| Duración del pipeline, DAG frente a serie | 9 min 35 s contra 36 min 26 s (−74 %) | [`docs/evidencia/fase5-dag-vs-serie/`](docs/evidencia/fase5-dag-vs-serie/README.md) |
| Bloqueo ante una configuración insegura | `web` como root: `iac-misconfig` y `sast-semgrep` en rojo, ninguna imagen construida | [`SEGURIDAD.md`](SEGURIDAD.md) §4.3 |
| Bloqueo ante un hallazgo de DAST | `web` sin el header `X-Content-Type-Options`: `dast-staging` en rojo y `promote-images` sin ejecutar | [`docs/evidencia/mejoras/m02-dast/`](docs/evidencia/mejoras/m02-dast/README.md) |

---

## 7. Evidencia

Todas las capturas son de una única sesión del Sandbox (instancia `i-06122946b026b03ec`, IP `32.201.1.30`) y del [pipeline 16993](https://labsys.frc.utn.edu.ar/gitlab/desarrollo-y-operaciones-devops/tps-2026/grupo-16/tp2026-grupo16/-/pipelines/16993) de `main` (`8c87f4ce`). Detalle de la instancia en [`AWS_EC2.md`](AWS_EC2.md).

### Pipeline completo en verde

Las capturas del grafo se tomaron antes de recargar la página tras accionar `deploy-production`; por eso la insignia dice `Blocked`. La lista de pipelines lo muestra como `Passed`.

![Pipeline 16993: static, build, scan, deploy](capturas/parte2/5.4-pipeline-16993-passed-1-32-201-1-30.png)
![Pipeline 16993: verify, promote, production, verify-production](capturas/parte2/5.4-pipeline-16993-passed-2-32-201-1-30.png)

### Artifacts descargables

Reportes de los controles y de los escaneos:

![Artifacts del pipeline 16993](capturas/parte2/5.4-pipeline-16993-artifacts-1-32-201-1-30.png)
![Artifacts del pipeline 16993 (cont.)](capturas/parte2/5.4-pipeline-16993-artifacts-2-32-201-1-30.png)
![Artifacts del pipeline 16993 (cont.)](capturas/parte2/5.4-pipeline-16993-artifacts-3-32-201-1-30.png)

### Imágenes publicadas

| Servicio | Registry del laboratorio (`<servicio>-grupo16:8c87f4ce`) | Docker Hub (`fededlv/<servicio>:8c87f4ce`) |
|---|---|---|
| `api-clientes` | [log de `build-images`](capturas/parte2/5.4-ci-registry-build-api-clientes-32-201-1-30.png) | [captura](capturas/parte2/5.4-dockerhub-api-clientes-32-201-1-30.png) · [repositorio](https://hub.docker.com/r/fededlv/api-clientes) |
| `api-pagos` | [log de `build-images`](capturas/parte2/5.4-ci-registry-build-api-pagos-32-201-1-30.png) | [captura](capturas/parte2/5.4-dockerhub-api-pagos-32-201-1-30.png) · [repositorio](https://hub.docker.com/r/fededlv/api-pagos) |
| `api-facturas` | [log de `build-images`](capturas/parte2/5.4-ci-registry-build-api-facturas-32-201-1-30.png) | [captura](capturas/parte2/5.4-dockerhub-api-facturas-32-201-1-30.png) · [repositorio](https://hub.docker.com/r/fededlv/api-facturas) |
| `api-transacciones` | [log de `build-images`](capturas/parte2/5.4-ci-registry-build-api-transacciones-32-201-1-30.png) | [captura](capturas/parte2/5.4-dockerhub-api-transacciones-32-201-1-30.png) · [repositorio](https://hub.docker.com/r/fededlv/api-transacciones) |
| `api-tarjetas` | [log de `build-images`](capturas/parte2/5.4-ci-registry-build-api-tarjetas-32-201-1-30.png) | [captura](capturas/parte2/5.4-dockerhub-api-tarjetas-32-201-1-30.png) · [repositorio](https://hub.docker.com/r/fededlv/api-tarjetas) |
| `db` | [log de `build-images`](capturas/parte2/5.4-ci-registry-build-db-32-201-1-30.png) | [captura](capturas/parte2/5.4-dockerhub-db-32-201-1-30.png) · [repositorio](https://hub.docker.com/r/fededlv/db) |
| `web` | [log de `build-images`](capturas/parte2/5.4-ci-registry-build-web-32-201-1-30.png) | [captura](capturas/parte2/5.4-dockerhub-web-32-201-1-30.png) · [repositorio](https://hub.docker.com/r/fededlv/web) |

### AWS EC2

[Resumen de la instancia](capturas/parte2/5.4-ec2-summary-32-201-1-30.png) · [Red](capturas/parte2/5.4-ec2-networking-32-201-1-30.png) · [Security Group](capturas/parte2/5.4-ec2-security-32-201-1-30.png)

### Aplicación funcionando en `https://32.201.1.30`

Los 5 ABM por HTTPS (con la [advertencia esperada del certificado autofirmado](capturas/parte2/5.4-tls-warning-32-201-1-30.png)):

![Clientes](capturas/parte2/5.4-web-clientes-32-201-1-30.png)
![Pagos](capturas/parte2/5.4-web-pagos-32-201-1-30.png)
![Facturas](capturas/parte2/5.4-web-facturas-32-201-1-30.png)
![Transacciones](capturas/parte2/5.4-web-transacciones-32-201-1-30.png)
![Tarjetas](capturas/parte2/5.4-web-tarjetas-32-201-1-30.png)

### Rollback

Tarea 4.4, sesión anterior: [historial del entorno](capturas/parte2/production-environments-rollback.jpg) · [job 112706](capturas/parte2/deploy-production-112706-passed.jpg)

---

## 8. Estructura del repositorio

```
.
├── .gitlab-ci.yml            Pipeline de CI/CD
├── docker-compose.yml        Stack parametrizado por registry y tag
├── .env.example              Variables del compose (registry, tag, puertos)
├── envs/                     Plantillas de variables por servicio
├── web/  api-*/  db/         Código y Dockerfile de cada servicio
├── scripts/                  Política del compose, limpieza, variables de sesión y despliegue remoto (con tests)
├── capturas/                 Evidencia gráfica (parte1/ y parte2/)
├── docs/
│   ├── ESPECIFICACION.md     Especificación técnica y respuestas de la consigna
│   ├── MEJORAS.md            Mejoras opcionales
│   ├── PLAN.md               Plan de tareas del camino mínimo
│   ├── PLAN-MEJORAS.md       Plan de tareas de las mejoras
│   ├── adr/                  Decisiones de arquitectura (ADR-001 a ADR-008)
│   ├── evidencia/            Evidencia de cada tarea y bitácora
│   ├── presentacion/         Material de la Sprint Demo
│   ├── parte1/               Documentación de la Parte 1
│   ├── enunciado/            Consigna de la Parte 2
│   └── historico/            Documentos de análisis originales
├── SEGURIDAD.md
├── ERRORES.md
└── AWS_EC2.md
```

Los archivos de configuración de las herramientas están en la raíz: [`.yamllint.yml`](.yamllint.yml), [`.hadolint.yaml`](.hadolint.yaml), [`.gitleaksignore`](.gitleaksignore), [`.trivyignore.yaml`](.trivyignore.yaml) y [`zap-rules.tsv`](zap-rules.tsv).

---

## 9. Documentación

| Documento | Contenido |
|---|---|
| 🔒 [`SEGURIDAD.md`](SEGURIDAD.md) | Herramientas, política ante vulnerabilidades, hallazgos, excepciones, riesgos aceptados y manejo de secretos |
| 🛠️ [`ERRORES.md`](ERRORES.md) | Errores de la documentación (`E-01` a `E-08`) y de la implementación (`I-01` a `I-13`) |
| ☁️ [`AWS_EC2.md`](AWS_EC2.md) | Instancia de Producción y cómo la prepara el pipeline |
| 📐 [`docs/ESPECIFICACION.md`](docs/ESPECIFICACION.md) | Especificación técnica, diagramas y respuestas a las preguntas de la consigna (Parte VI.1) |
| 🗂️ [`docs/adr/`](docs/adr/) | Decisiones de arquitectura (`ADR-001` a `ADR-008`) |
| ✅ [`docs/PLAN.md`](docs/PLAN.md) · [`docs/evidencia/`](docs/evidencia/) | Plan de tareas y evidencia de cada una |
| 📦 [`docs/parte1/`](docs/parte1/README.md) | Dockerización y despliegue manual de la Parte 1 |
| 📄 [`docs/enunciado/`](docs/enunciado/Enunciado-TP-Parte-2.md) | Consigna de la Parte 2 |

# TP 2026 - DevOps - Grupo 16

## 👥 Integrantes

- de la Vega, Federico Agustín - 95680
- Escobar, Máximo - 93052
- López Mora, Francisco -  96274
- Alfonso, Francisco - 96742

## 📝 Introducción y Decisiones de Diseño

El presente proyecto consistió en la dockerización, orquestación y despliegue de una arquitectura de microservicios políglota para *FinTech Nova*. El sistema cuenta con **6 microservicios**: un frontend construido en Vite y servido mediante NGINX, y 5 APIs backend desarrolladas en diferentes tecnologías (Python, Node.js, Java, Go y .NET).

Para llevar a cabo el despliegue en la instancia EC2 de AWS, se tomaron las siguientes decisiones de diseño:

1. **Gestión de Secretos y `.env`**: Los datos sensibles y contraseñas no están hardcodeados en el código ni en el `docker-compose.yml`. Se administran a través de archivos `.env` que se excluyen del repositorio usando `.gitignore` y se copiaron de manera segura vía SCP hacia la EC2.
2. **Generación de TLS en Runtime**: Para cumplir con el requerimiento estricto de exponer la plataforma de forma segura únicamente por HTTPS, el certificado autofirmado se genera de forma dinámica en *runtime* a través de un `entrypoint.sh` en el contenedor `web`. Esto previene que la clave privada quede expuesta en las capas públicas de la imagen subida a Docker Hub.
3. **Restricción de Privilegios (Usuarios *no-root*)**: Para mitigar posibles ataques de ejecución remota o "escape de contenedor", configuramos explícitamente los Dockerfiles (por ejemplo, en Python) para crear y utilizar usuarios locales (`appuser`) que no tienen permisos de superusuario, mejorando sustancialmente la seguridad.
4. **Base de Datos Compartida**: Se utilizó un único contenedor MariaDB para hostear las 5 bases de datos, con inicialización automatizada de esquemas y usuarios mediante los scripts `00-databases.sh` alojados en el directorio `/docker-entrypoint-initdb.d`.

## 🏗️ Diagrama de Arquitectura

El siguiente diagrama detalla cómo se encuentra desplegado el stack en nuestra instancia AWS EC2:

```mermaid
flowchart TD
    Internet(["Internet (Usuarios)"]) -->|"Solo HTTPS: 443"| EC2_SG
    
    subgraph EC2 ["Instancia EC2 AWS (t3.medium)"]
        EC2_SG["Security Group<br>Puerto 443: Abierto<br>Puerto 80: Cerrado"] --> NGINX
        
        subgraph Docker ["Red de Docker (docker-compose)"]
            NGINX["Contenedor web<br>(NGINX + Vite)"]
            
            NGINX -->|"/api/clientes"| Clientes["api-clientes<br>(Python Flask)"]
            NGINX -->|"/api/pagos"| Pagos["api-pagos<br>(Node.js Express)"]
            NGINX -->|"/api/facturas"| Facturas["api-facturas<br>(Java Spring Boot)"]
            NGINX -->|"/api/transacciones"| Transacciones["api-transacciones<br>(Go)"]
            NGINX -->|"/api/tarjetas"| Tarjetas["api-tarjetas<br>(.NET Minimal API)"]

            Clientes --> DB[("Contenedor db<br>MariaDB")]
            Pagos --> DB
            Facturas --> DB
            Transacciones --> DB
            Tarjetas --> DB
            
            noteDB["1 Instancia MariaDB<br>5 bases de datos<br>db_clientes, db_pagos, etc."] -.- DB
        end
    end

    Pagos -.->|"Llamada externa"| API_Cambio["API Tipo de Cambio"]
    Transacciones -.->|"Llamada externa"| API_Geo["API Geolocalización"]
```

## 🚀 Posibles Mejoras

A futuro, el proyecto se podría mejorar aplicando los siguientes puntos:

- **Migrar de un certificado autofirmado a uno emitido por una CA (ej: Let's Encrypt):** De este modo los navegadores no darían alertas de seguridad al acceder a la plataforma. Esto requeriría adquirir un dominio real para la instancia.
- **Desacoplamiento de la Base de Datos:** Separar la única instancia de MariaDB en múltiples contenedores (o usar un servicio administrado como RDS) de forma que un pico de consumo en un microservicio no arrastre el rendimiento de las demás APIs, eliminando así el único punto de falla (SPOF).
- **Implementación de Pipelines CI/CD:** Utilizar GitLab CI o GitHub Actions para automatizar el linter de código, la construcción (*build*) de las imágenes Docker y el empuje a Docker Hub de forma automática ante cada *commit*, quitando la carga manual al desarrollador.
- **Gestión de Secretos en la Nube:** Sustituir la transferencia manual de archivos `.env` por un gestor como AWS Secrets Manager, centralizando la seguridad y facilitando su rotación periódica.

## 🔗 Imágenes en Docker Hub y Otros Archivos

- [api-clientes](https://hub.docker.com/repository/docker/fededlv/api-clientes/general)
- [api-facturas](https://hub.docker.com/r/maxiescgit/api-facturas)
- [api-pagos](https://hub.docker.com/repository/docker/fededlv/api-pagos/general)
- [api-transacciones](https://hub.docker.com/r/maxiescgit/api-transacciones)
- [api-tarjetas](https://hub.docker.com/r/franlopezmora/api-tarjetas)
- [db](https://hub.docker.com/r/franlopezmora/db)
- [web](https://hub.docker.com/r/maxiescgit/web)

Documentación adicional generada para el TP:
- [📄 Documentación de Seguridad (Consolidado y específicos)](SEGURIDAD.md)
- [📄 Documentación de Errores (Resolución de conflictos)](ERRORES.md)
- [📄 Configuración de la Instancia AWS EC2](AWS_EC2.md)

---

## 📸 Capturas de Pantalla

### 1. Imágenes en Docker Hub
![api-clientes y api-pagos](capturas/img_pagos_clientes.png)
![api-facturas, api-transacciones y web](capturas/img_web_transacciones.png)
![api-tarjetas y db](capturas/img_db_tarjetas.png)

### 2. Estado Contenedores en EC2
![contenedores en EC2](capturas/estado_contenedores_ec2.png)

### 2. Comprobación del Frontend (ABMs Funcionales)
![Servicio de Clientes](capturas/serv_clientes.png)
![Servicio de Pagos](capturas/serv_pagos.png)
![Servicio de Facturas](capturas/serv_factura.png)
![Servicio de Tarjetas](capturas/serv_tarjetas.png)
![Servicio de Transacciones](capturas/serv_transacciones.png)

### 3. Pruebas por Consola (Curls HTTPS)
![Pruebas curl](capturas/curls.png)

### 4. Automatización con deploy.sh
![Script 1](capturas/scripts1.png)
![Script 2](capturas/script2.png)

---

## 💡 Preguntas Teóricas ("Para pensar / responder")

**1. ¿Qué ventajas y qué desventajas tiene compartir una sola instancia de MariaDB para los 5 microservicios, en vez de un contenedor de DB por microservicio?**
- **Ventajas:** Consume drásticamente menos recursos en el servidor (memoria RAM y CPU de la EC2), ya que no es necesario levantar 5 motores completos de base de datos en paralelo. También es más fácil de mantener e inicializar localmente.
- **Desventajas:** Genera un único punto de fallo (*Single Point Of Failure*). Si la instancia de base de datos falla o se cae, se rompen los 5 microservicios simultáneamente. Además, una alta carga en transacciones de la tabla de una API afectará los recursos de E/S del motor y perjudicará la respuesta de los demás microservicios.

**2. ¿Qué microservicios necesitan un Dockerfile multistage para tener una imagen final liviana, y cuáles no lo necesitan tanto? ¿Por qué?**
- **Necesitan multistage (Lenguajes Compilados):** Java (`api-facturas`), Go (`api-transacciones`), .NET (`api-tarjetas`) y el frontend con Vite (`web`). Esto ocurre porque para compilar se necesitan herramientas o SDKs pesados (como Maven, Go SDK o Node.js para Vite), pero la imagen que corre en producción solo necesita el artefacto binario generado, la carpeta `dist/` estática o un entorno ligero como un JRE o Alpine, ahorrando decenas o cientos de MBs.
- **No lo necesitan tanto (Lenguajes Interpretados):** Python (`api-clientes`) y Node.js en backend (`api-pagos`). Dado que el intérprete necesita el código fuente y las herramientas para ejecutarse en tiempo real, el motor base debe estar presente en la imagen final sí o sí (ejemplo: runtime de Node.js o el intérprete de Python completo), por lo que las diferencias de peso no son tan abismales aunque se usen *builders* para instalar dependencias.

**3. `api-pagos` y `api-transacciones` dependen de una API pública externa. ¿Qué pasa con el ABM si esa API externa está caída? ¿Cómo lo manejaron en el código?**
- Si la API externa pública falla (por rate limits o caídas del servicio), **el ABM no se rompe**. Estos microservicios fueron programados de manera resiliente: cuando detectan el error al realizar la petición externa, capturan la excepción y dejan el campo enriquecido en blanco o lo omiten, pero permiten que el flujo principal continúe guardando el registro base de forma exitosa en la base de datos MariaDB. Esto se evidenció al cambiar de proveedor temporalmente por bloqueos de IP.

**4. En la EC2, ¿cómo evitaron subir las contraseñas de la base de datos (y el certificado TLS) al repositorio git?**
- **Para las contraseñas de DB:** Se manejaron mediante archivos locales de entorno (`.env`) que fueron agregados de inmediato al `.gitignore`. Estos archivos `.env` se inyectaron directamente por configuración del `docker-compose.yml` (`env_file`) y se enviaron a la EC2 por fuera de git (utilizando conexiones remotas por SCP (`scp -i ...`)).
- **Para el certificado TLS:** En lugar de generarlo manualmente y agregarlo al repo, o crearlo dentro del Dockerfile (lo cual lo incrustaría en la imagen en Docker Hub), se escribió un script *bash* en un `entrypoint.sh`. El certificado `cert.pem` y la llave `key.pem` se generan bajo demanda (*runtime*) en el momento que arranca el contenedor NGINX dentro de la EC2, asegurando que nunca toquen el repositorio ni el registro público.

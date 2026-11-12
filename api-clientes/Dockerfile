# Etapa 1: Builder
# Usamos una imagen de Python 3.12 reducida para compilar e instalar dependencias
FROM python:3.12-slim AS builder

# Establecemos el directorio de trabajo
WORKDIR /app

# Creamos un entorno virtual dentro de la imagen
RUN python -m venv /opt/venv

# Activamos el entorno virtual (agregándolo al PATH)
ENV PATH="/opt/venv/bin:$PATH"

# Copiamos el archivo de requerimientos
COPY requirements.txt .

# Instalamos las dependencias en el entorno virtual
# Usamos --no-cache-dir para no guardar el caché de pip, reduciendo el tamaño temporal
RUN pip install --no-cache-dir -r requirements.txt


# Etapa 2: Runner (Imagen final)
# Usamos nuevamente una imagen base slim para que sea liviana
FROM python:3.12-slim
LABEL com.fintechnova.grupo=grupo16

# Configuramos variables de entorno de Python
# PYTHONDONTWRITEBYTECODE: evita que Python escriba archivos .pyc en el disco
# PYTHONUNBUFFERED: asegura que la salida de stdout/stderr se imprima directamente, útil para logs en Docker
ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1

# Apply every OS security update published after the upstream base image was
# built, so a patched CVE never waits for a new base tag. CI passes the build
# date in SECURITY_PATCH_DATE: a new value invalidates the layer cache of the
# shared daemon, so packages are refreshed at least once a day.
ARG SECURITY_PATCH_DATE=unset
RUN apt-get update \
    && apt-get upgrade -y --no-install-recommends \
    && rm -rf /var/lib/apt/lists/*

# Creamos un usuario "no-root" por motivos de seguridad
RUN adduser --disabled-password --gecos '' appuser

# Directorio de trabajo
WORKDIR /app

# Copiamos ÚNICAMENTE el entorno virtual ya instalado de la etapa 'builder'
COPY --from=builder /opt/venv /opt/venv

# Nos aseguramos de utilizar el entorno virtual en esta etapa
ENV PATH="/opt/venv/bin:$PATH"

# Copiamos el código fuente de nuestra aplicación
COPY . .

# Cambiamos el propietario de los archivos al usuario no-root
RUN chown -R appuser:appuser /app

# Cambiamos la ejecución a nuestro usuario no-root (evita correr como root)
USER appuser

# Exponemos el puerto 8080 en el que correrá Flask
EXPOSE 8080

# Comando para levantar la aplicación
CMD ["python", "main.py"]


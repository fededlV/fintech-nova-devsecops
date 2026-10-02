# Configuración de AWS EC2

Documentación de la instancia utilizada para desplegar el trabajo práctico. Los datos corresponden a la última sesión de pruebas del 2 de octubre de 2026.

## Resumen de la instancia

| Dato | Valor |
|---|---|
| Nombre | `tp1-grupo16` |
| Instance ID | `i-07754b7ed6c0a71ee` |
| Región observada | `us-east-1` |
| IPv4 pública | `50.16.48.137` |

El nombre y el ID de la instancia se observan en la captura de reglas del Security Group. La IP pública se validó durante la última sesión mediante las solicitudes HTTPS incluidas en este documento.

## Sistema operativo

| Dato | Valor |
|---|---|
| Sistema operativo | Ubuntu Server 26 |

## Red

| Dato | Valor |
|---|---|
| VPC ID | `vpc-03b3d1771529b1e8d` |
| CIDR IPv4 de la VPC | `172.31.0.0/16` |
| VPC predeterminada | Sí |
| Resolución DNS | Habilitada |
| Nombres de host DNS | Habilitados |
| Subnet ID | `subnet-0a7a4b925ecaebc33` |
| CIDR IPv4 de la subnet | `172.31.32.0/20` |
| Availability Zone | `us-east-1b` (`use1-az6`) |
| Subnet predeterminada | Sí |
| Asignación automática de IPv4 pública | Sí |
| Estado de la subnet | Disponible |

## Security Group

Security Group asociado: `launch-wizard-2`.

### Reglas de entrada

| Rule ID | Puerto | Protocolo | Origen | Uso |
|---|---:|---|---|---|
| `sgr-03fef5a3658c88e65` | 22 | TCP | `200.61.165.127/32` | SSH únicamente desde la IP autorizada |
| `sgr-069298293a229f160` | 443 | TCP | `0.0.0.0/0` | HTTPS público |

El puerto **80 no está abierto**: no existe una regla de entrada que lo permita.

### Reglas de salida

| Rule ID | Puerto | Protocolo | Destino | Descripción |
|---|---|---|---|---|
| `sgr-03e4df737e76da66` | Todo | Todo | `0.0.0.0/0` | — |

## Conexión SSH

La instancia se administró desde Windows con OpenSSH usando el usuario `ubuntu` y la clave privada `grupo16.pem`:

```bat
ssh -i "D:\grupo16.pem" ubuntu@50.16.48.137
```

Antes de conectarse, se corrigieron con `icacls` los permisos excesivamente abiertos del archivo `.pem` en Windows.

## Preparación de la instancia

Se instaló Docker desde el repositorio oficial de Docker para Ubuntu, con Docker Engine, Docker CLI, `containerd`, Docker Buildx y Docker Compose plugin:

```bash
sudo apt update
sudo apt install -y ca-certificates curl

sudo install -m 0755 -d /etc/apt/keyrings
sudo curl -fsSL https://download.docker.com/linux/ubuntu/gpg \
  -o /etc/apt/keyrings/docker.asc
sudo chmod a+r /etc/apt/keyrings/docker.asc

sudo tee /etc/apt/sources.list.d/docker.sources > /dev/null <<EOF
Types: deb
URIs: https://download.docker.com/linux/ubuntu
Suites: $(. /etc/os-release && echo "${UBUNTU_CODENAME:-$VERSION_CODENAME}")
Components: stable
Architectures: $(dpkg --print-architecture)
Signed-By: /etc/apt/keyrings/docker.asc
EOF

sudo apt update
sudo apt install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
```

Luego se habilitó el servicio y se verificaron Docker y Docker Compose:

```bash
sudo systemctl enable --now docker
docker --version
docker compose version
```

El usuario `ubuntu` inicialmente no tenía permiso para usar el socket de Docker. Se lo agregó al grupo `docker` y se cerró y volvió a abrir la sesión SSH para aplicar el cambio:

```bash
sudo usermod -aG docker $USER
```

Finalmente, se autenticó Docker Hub con `docker login`, utilizando el usuario de Docker Hub y un Personal Access Token. No se almacenaron credenciales en el repositorio.

## Copia de archivos de configuración

Los archivos `.env` se copiaron al directorio `/home/ubuntu/tp-grupo16/`:

```bat
scp -i "D:\grupo16.pem" D:\Descargas\*.env ubuntu@50.16.48.137:/home/ubuntu/tp-grupo16/
```

También se copió la carpeta `init-scripts`:

```bat
scp -r -i "D:\grupo16.pem" "D:\Descargas\init-scripts" ubuntu@50.16.48.137:/home/ubuntu/tp-grupo16/
```

La captura de la instancia confirma la presencia de los archivos `.env`, `docker-compose.yml` e `init-scripts` en ese directorio.

## Verificación del despliegue por HTTPS

La publicación se verificó contra la IPv4 pública mediante HTTPS. Se utilizó `-k` por el certificado TLS empleado durante la prueba:

```bash
curl -k https://50.16.48.137/
curl -k https://50.16.48.137/api/clientes
curl -k https://50.16.48.137/api/pagos
curl -k https://50.16.48.137/api/facturas
curl -k https://50.16.48.137/api/transacciones
curl -k https://50.16.48.137/api/tarjetas
```

Las capturas muestran respuestas para la página principal y para todos los endpoints listados. El contenedor `web` expone el puerto `443` de la instancia; el puerto `80` permanece sin una regla de entrada en el Security Group.

### Evidencia de contenedores en ejecución

![Contenedores del despliegue en ejecución](capturas/WhatsApp%20Image%202026-10-02%20at%206.29.27%20PM.jpeg)

### Evidencia de respuestas HTTPS

![Respuestas HTTPS de los endpoints](capturas/WhatsApp%20Image%202026-10-02%20at%206.35.32%20PM.jpeg)

## Capturas de configuración

### Archivos de despliegue en la instancia

![Archivos de despliegue en la instancia](capturas/WhatsApp%20Image%202026-10-02%20at%206.14.22%20PM.jpeg)

### Detalle de red de la VPC

![Detalle de la VPC](capturas/WhatsApp%20Image%202026-10-02%20at%206.39.38%20PM.jpeg)

### Detalle de la subnet

La subnet pertenece a la VPC documentada y tiene habilitada la asignación automática de IPv4 pública.

![Detalle de la subnet](capturas/WhatsApp%20Image%202026-10-02%20at%206.57.31%20PM.jpeg)

### Instancia EC2 asociada

La captura identifica la instancia `i-07754b7ed6c0a71ee` (`tp1-grupo16`).

![Instancia EC2 asociada](capturas/WhatsApp%20Image%202026-10-02%20at%206.45.03%20PM.jpeg)

### Reglas de entrada del Security Group

La captura muestra las dos reglas de entrada documentadas: SSH restringido y HTTPS público.

![Reglas de entrada del Security Group](capturas/WhatsApp%20Image%202026-10-02%20at%206.45.03%20PM.jpeg)

### Reglas de salida del Security Group

La misma captura contiene la sección de reglas de salida.

![Reglas de salida del Security Group](capturas/WhatsApp%20Image%202026-10-02%20at%206.45.03%20PM.jpeg)

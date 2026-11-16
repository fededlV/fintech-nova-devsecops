# Configuración de AWS EC2

Instancias del Sandbox de AWS Academy usadas en el trabajo práctico. Cada sesión del Sandbox (2 horas) crea una cuenta y una instancia nuevas, así que el ID, la IP pública, la VPC y el Security Group cambian entre sesiones; la configuración se repite igual en cada una.

- **Parte 2:** instancia de Producción del pipeline, sesión del 16 de noviembre de 2026.
- **Parte 1:** instancia del despliegue manual, sesión del 6 de octubre de 2026.

# Parte 2 — Producción del pipeline

## Resumen de la instancia

| Dato | Valor |
|---|---|
| Nombre | `tp-devops-2026-ec2` |
| Instance ID | `i-06122946b026b03ec` |
| Región / zona | `us-east-1` / `us-east-1a` (`use1-az6`) |
| IPv4 pública | `32.201.1.30` (asignada automáticamente, sin Elastic IP) |
| IPv4 privada | `10.0.1.194` |
| Tipo de instancia | `t3.medium` |
| Sistema operativo | Amazon Linux 2023 |
| Par de claves | `vockey` |
| IMDSv2 | Requerido |
| Lanzamiento | 16/11/2026 19:04:41 (UTC−3) |

## Red

| Dato | Valor |
|---|---|
| VPC ID | `vpc-01fbf2374563624d0` (Lab VPC) |
| Subnet ID | `subnet-094ad563ae9d7b1ab` (Public Subnet) |
| DNS público | `ec2-32-201-1-30.compute-1.amazonaws.com` |

## Security Group

Security Group asociado: `devops-tp-https` (`sg-0c5276b83df3262b2`).

| Rule ID | Puerto | Protocolo | Origen | Uso |
|---|---:|---|---|---|
| `sgr-0c82acdb7679a62a4` | 22 | TCP | `200.10.191.20/32` | SSH solo desde la IP de salida del laboratorio (runner de `deploy-production`) |
| `sgr-05e52ede32a14b321` | 443 | TCP | `0.0.0.0/0` | HTTPS público |

El puerto **80 no está abierto**: `verify-production` lo comprueba en cada despliegue.

`200.10.191.20` es la IP de salida del laboratorio medida en la Fase 0 ([`ADR-007`](docs/adr/ADR-007.md)): limitar el puerto `22` a ese origen deja el SSH abierto solo para el runner. Si esa IP cambiara, `deploy-production` fallaría por timeout de SSH.

## Cómo llega el pipeline a la instancia

A diferencia de la Parte 1, nada se configura a mano dentro de la EC2. Por cada sesión nueva:

1. Se inicia la sesión del Sandbox, se lanza la instancia con la configuración de arriba y se descarga `vockey.pem`.
2. `scripts/actualizar-variables-sesion.sh <IP> <ruta a vockey.pem>` actualiza `EC2_IP` y `SSH_PRIVATE_KEY` (alcance `production`) por la API de GitLab.
3. `deploy-production` (manual en `main`, automático en un tag `v*`):
   - registra la host key de la instancia con `ssh-keyscan` y comprueba la conexión SSH ([`ADR-006`](docs/adr/ADR-006.md));
   - instala Docker y el plugin Docker Compose si faltan (`scripts/production/provision-ec2.sh`, idempotente);
   - copia `.env`, `envs/*.env` y `docker-compose.yml` a `~/tp-grupo16/` con permisos `600`;
   - hace login en Docker Hub con un token de solo lectura por `stdin`, `docker compose pull` y `up --wait` con `docker.io/fededlv/<servicio>:<sha>`, y logout aunque falle el despliegue.
4. `verify-production` comprueba `/` y las 5 APIs por HTTPS y que el puerto `80` esté cerrado.

## Evidencia de la sesión

Pipeline [16993](https://labsys.frc.utn.edu.ar/gitlab/desarrollo-y-operaciones-devops/tps-2026/grupo-16/tp2026-grupo16/-/pipelines/16993) de `main` (`8c87f4ce`): `deploy-production` (job 113502) y `verify-production` (job 113503) en verde contra `32.201.1.30`. Todas las capturas son de la misma sesión (bitácora §44).

![Resumen de la instancia](capturas/parte2/5.4-ec2-summary-32-201-1-30.png)

![Red de la instancia](capturas/parte2/5.4-ec2-networking-32-201-1-30.png)

![Security Group](capturas/parte2/5.4-ec2-security-32-201-1-30.png)

![Advertencia TLS en https://32.201.1.30](capturas/parte2/5.4-tls-warning-32-201-1-30.png)

![ABM de clientes en https://32.201.1.30](capturas/parte2/5.4-web-clientes-32-201-1-30.png)

# Parte 1 — Despliegue manual

Los datos de esta parte corresponden a la sesión de pruebas del 6 de octubre de 2026.

## Resumen de la instancia

| Dato | Valor |
|---|---|
| Nombre | `tp-devops-2026-ec2` |
| Instance ID | `i-0f1fd62a9dfa65fe0` |
| Región observada | `us-east-1` |
| IPv4 pública | `44.202.101.129` |
| Tipo de instancia | `t3.medium` |

El nombre y el ID de la instancia se observan en las capturas de la consola de AWS. La IP pública se validó durante la última sesión mediante las solicitudes HTTPS incluidas en este documento.

## Sistema operativo

| Dato | Valor |
|---|---|
| Sistema operativo | Amazon Linux 2023 |

## Red

| Dato | Valor |
|---|---|
| VPC ID | `vpc-0c6fc4ba735e0d814` (Lab VPC) |
| Resolución DNS | Habilitada |
| Nombres de host DNS | Habilitados |
| Subnet ID | `subnet-05b5194b650b826d5` (Public Subnet) |
| Availability Zone | `us-east-1a` (`use1-az2`) |
| Asignación automática de IPv4 pública | Sí |
| Estado de la subnet | Disponible |

## Security Group

Security Group asociado: `tp-devops-https` (`sg-02614669e113686f2`).

### Reglas de entrada

| Rule ID | Puerto | Protocolo | Origen | Uso |
|---|---:|---|---|---|
| `sgr-0353adada36922860` | 22 | TCP | `200.43.203.111/32` | SSH únicamente desde la IP autorizada |
| `sgr-093a00513b76cb26f` | 443 | TCP | `0.0.0.0/0` | HTTPS público |

El puerto **80 no está abierto**: no existe una regla de entrada que lo permita.

### Reglas de salida

| Rule ID | Puerto | Protocolo | Destino | Descripción |
|---|---|---|---|---|
| `sgr-03e4df737e76da66` | Todo | Todo | `0.0.0.0/0` | — |

## Conexión SSH

La instancia se administró desde Windows con OpenSSH usando el usuario `ec2-user` y la clave privada `vockey.pem`:

```bat
ssh -i "D:\vockey.pem" ec2-user@44.202.101.129
```

Antes de conectarse, se corrigieron con `icacls` los permisos excesivamente abiertos del archivo `.pem` en Windows.

## Preparación de la instancia

Se instaló Docker en Amazon Linux 2023 usando el gestor de paquetes `dnf`:

```bash
sudo dnf update -y
sudo dnf install -y docker
```

Luego se habilitó el servicio y se verificaron Docker y Docker Compose:

```bash
sudo systemctl enable --now docker
docker --version
docker compose version
```

El usuario `ec2-user` inicialmente no tenía permiso para usar el socket de Docker. Se lo agregó al grupo `docker` y se cerró y volvió a abrir la sesión SSH para aplicar el cambio:

```bash
sudo usermod -aG docker $USER
```

Finalmente, se autenticó Docker Hub con `docker login`, utilizando el usuario de Docker Hub y un Personal Access Token. No se almacenaron credenciales en el repositorio.

## Copia de archivos de configuración

Los archivos `.env` se copiaron al directorio `/home/ec2-user/tp-grupo16/`:

```bat
scp -i "D:\vockey.pem" D:\Descargas\*.env ec2-user@44.202.101.129:/home/ec2-user/tp-grupo16/
```

También se copió la carpeta `init-scripts`:

```bat
scp -r -i "D:\vockey.pem" "D:\Descargas\init-scripts" ec2-user@44.202.101.129:/home/ec2-user/tp-grupo16/
```

La captura de la instancia confirma la presencia de los archivos `.env`, `docker-compose.yml` e `init-scripts` en ese directorio.

## Verificación del despliegue por HTTPS

La publicación se verificó contra la IPv4 pública mediante HTTPS. Se utilizó `-k` por el certificado TLS empleado durante la prueba:

```bash
curl -k https://44.202.101.129/
curl -k https://44.202.101.129/api/clientes
curl -k https://44.202.101.129/api/pagos
curl -k https://44.202.101.129/api/facturas
curl -k https://44.202.101.129/api/transacciones
curl -k https://44.202.101.129/api/tarjetas
```

Las capturas muestran respuestas para la página principal y para todos los endpoints listados. El contenedor `web` expone el puerto `443` de la instancia; el puerto `80` permanece sin una regla de entrada en el Security Group.

## Capturas de configuración

### Detalle de red de la VPC y Subnet

La información de red corresponde a la Lab VPC (`vpc-0c6fc4ba735e0d814`) y la subnet pública (`subnet-05b5194b650b826d5`).

![Detalle de red](capturas/ec2_networking.png)

### Instancia EC2 asociada

La captura identifica la instancia `i-0f1fd62a9dfa65fe0` (`tp-devops-2026-ec2`).

![Instancia EC2 asociada](capturas/ec2_instance_summary.png)

### Detalles de la instancia

La captura muestra la AMI seleccionada y el par de claves `vockey` asignado.

![Detalles de la instancia](capturas/ec2_instance_details.png)

### Reglas de entrada y salida del Security Group

La captura muestra las reglas de entrada documentadas: SSH restringido y HTTPS público, así como las reglas de salida.

![Reglas del Security Group](capturas/ec2_security.png)

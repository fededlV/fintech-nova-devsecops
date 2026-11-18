# Configuración de AWS EC2

Instancia de Producción del pipeline, en el Sandbox de AWS Academy. Cada sesión del Sandbox (2 horas) crea una cuenta y una instancia nuevas, así que el ID, la IP pública, la VPC y el Security Group cambian entre sesiones; la configuración se repite igual en cada una y el pipeline la recibe por variables de CI/CD.

Datos de la sesión del 16 de noviembre de 2026. La instancia del despliegue manual de la Parte 1 está en [`docs/parte1/AWS_EC2.md`](docs/parte1/AWS_EC2.md).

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

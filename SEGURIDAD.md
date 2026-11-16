# Seguridad en el Pipeline y en la Arquitectura — FinTech Nova (Grupo 16)

## 1. Herramientas de Seguridad Elegidas y Justificación

`[COMPLETAR EN FASE 5]`

## 2. Matriz de Políticas del Pipeline ante Vulnerabilidades (Escalas Nativas)

`[COMPLETAR EN FASE 2]`

`[COMPLETAR EN FASE 5]`

## 3. Relevamiento de Versiones de Runtime y Ciclo de Vida (EOL)

### 3.1. Tabla de Versiones de Runtime Verificadas

`[COMPLETAR EN FASE 0]`

`[COMPLETAR EN FASE 1]`

### 3.2. Trade-off sobre `apk/apt upgrade` frente a Fijación por Digest

Decisión del 2026-11-12 (ver `docs/ESPECIFICACION.md` Parte I.4): la etapa final de los 7 `Dockerfile` aplica todas las actualizaciones de seguridad del SO, y `build-images` pasa `SECURITY_PATCH_DATE` para invalidar una vez por día la capa de actualización en el caché del daemon compartido. Se acepta perder determinismo entre builds de fechas distintas a cambio de que un CVE del SO con parche no bloquee el pipeline hasta que se publique un tag nuevo de la imagen base. La trazabilidad se mantiene porque cada SHA corresponde a una única imagen inmutable que pasa por `scan-images` antes de desplegarse.

`[COMPLETAR EN FASE 5]`

## 4. Evolución de Vulnerabilidades: Medición Oficial "Antes vs. Después"

### 4.1. Metodología y Línea Base (`:parte1` / `docs/evidencia/parte1-digests.md`)

`[COMPLETAR EN FASE 0]`

`[COMPLETAR EN FASE 5]`

### 4.2. Tabla Comparativa de Hallazgos (Parte 1 vs. Parte 2 — Misma Fecha y Versión de DB)

Medición del 2026-11-16 con `aquasec/trivy:0.75.0` y la misma DB para las dos versiones (`UpdatedAt 2026-11-16 07:10:39 UTC`). Antes: `docker.io/fededlv/<servicio>:parte1`, fijadas por digest. Después: `docker.io/fededlv/<servicio>:5680fb14`, publicadas por el pipeline 16838 de `main` y desplegadas en producción. Condiciones, digests y comandos en [`docs/evidencia/fase5-antes-despues/`](docs/evidencia/fase5-antes-despues/README.md).

Vulnerabilidades únicas (`ID` + paquete + versión). "C+H con parche" es lo que evalúa el gate de `scan-images` antes de `.trivyignore.yaml`.

| Servicio | SO base (antes → después) | CRITICAL | HIGH | MEDIUM | LOW | Total | C+H con parche |
|---|---|---:|---:|---:|---:|---:|---:|
| `web` | alpine 3.24.2 → alpine 3.24.4 | 1 → 0 | 17 → 0 | 11 → 0 | 44 → 0 | 73 → 0 | **18 → 0** |
| `db` | redhat 9.8 → redhat 9.9 | 2 → 0 | 106 → 22 | 461 → 291 | 128 → 102 | 699 → 415 | **100 → 14** |
| `api-clientes` | debian 13.3 → debian 13.7 | 7 → 0 | 123 → 47 | 215 → 98 | 138 → 66 | 491 → 216 | **83 → 0** |
| `api-pagos` | alpine 3.23.4 → alpine 3.24.4 | 1 → 0 | 29 → 0 | 30 → 1 | 35 → 0 | 95 → 1 | **30 → 0** |
| `api-facturas` | ubuntu 26.04 → alpine 3.24.4 | 9 → 0 | 42 → 0 | 110 → 0 | 53 → 0 | 215 → 0 | **51 → 0** |
| `api-transacciones` | alpine 3.24.2 → alpine 3.24.4 | 1 → 0 | 28 → 0 | 38 → 0 | 4 → 1 | 72 → 1 | **29 → 0** |
| `api-tarjetas` | debian 12.15 → ubuntu 24.04 | 7 → 0 | 127 → 0 | 173 → 18 | 156 → 5 | 471 → 23 | **28 → 0** |
| **Total** | | 28 → 0 | 472 → 69 | 1038 → 408 | 558 → 174 | 2116 → 656 | **339 → 14** |

- Las 7 imágenes de la Parte 1 fallarían el gate. En la Parte 2 las 7 lo pasan: los 14 `HIGH` con parche restantes son `krb5-libs` en `db`, cubiertos por la excepción temporal de §5.1.
- Los demás `HIGH` (47 en `api-clientes`, 8 en `db`) no tienen parche publicado y quedan fuera del gate por `--ignore-unfixed` (§5.2).

### 4.3. Evidencia de Bloqueo del Pipeline ("Pipeline en Rojo")

Prueba controlada del 2026-11-16 en la rama descartable `test/security-gate-block` (nunca mergeada): el commit `7c974f3` borra `USER nginx` de `web/Dockerfile`, de modo que NGINX, el único servicio expuesto en `:443`, correría como `root`.

| Control | Job | Hallazgo | Resultado |
|---|---|---|---|
| `iac-misconfig` (Trivy `config`) | 113197 | `DS-0002 (HIGH)`: falta un `USER` no root en `web/Dockerfile` | Rojo (`exit 1`) |
| `sast-semgrep` (Semgrep) | 113194 | `dockerfile.security.missing-user.missing-user` en `web/Dockerfile` | Rojo |
| `build-images` (x7) y `scan-images` (x7) | — | — | `skipped`: no se construye ninguna imagen |

El [pipeline 16984](https://labsys.frc.utn.edu.ar/gitlab/desarrollo-y-operaciones-devops/tps-2026/grupo-16/tp2026-grupo16/-/pipelines/16984) termina en rojo y la configuración insegura no llega a ningún registry ni entorno. Dos controles independientes detectan el mismo problema. Captura: [`capturas/parte2/pipeline-16984-security-gate-block.png`](capturas/parte2/pipeline-16984-security-gate-block.png). Detalle en `docs/evidencia/fase0-bitacora.md` §43.

Antes, la Tarea 2.3 había verificado el bloqueo por una dependencia vulnerable: `Werkzeug 2.3.7` en `api-clientes` puso en rojo `sca-dependencies` (pipeline 16709, bitácora §28).

## 5. Gestión de Excepciones y Riesgos Aceptados

### 5.0. Falsos Positivos Auditados de Gitleaks (`.gitleaksignore`)

| Fingerprint | Regla | Justificación |
|---|---|---|
| `f1036a5745083e2b01c426b18bc913947dfaf0c6:docs/evidencia/fase0-bitacora.md:generic-api-key:270` | `generic-api-key` | Línea 270 de la bitácora de la Fase 0: la etiqueta de imagen citada allí no existe y se usó a propósito para provocar un fallo de pull (`manifest unknown`). No es una credencial: la regla se activó por la entropía del sufijo numérico de la etiqueta. Esa etiqueta no se repite aquí para no generar un falso positivo nuevo. Auditado el 2026-11-12. |

El fingerprint incluye el SHA del commit, así que solo cubre el commit original. Para que el falso positivo no reaparezca si ese contenido se reescribe (squash o rebase), la línea lleva además el marcador inline `gitleaks:allow`, que Gitleaks respeta en cualquier commit.

Una credencial real nunca se agrega a `.gitleaksignore`: se revoca, se rota y se corrige el historial según el protocolo de la Parte IV.1.

### 5.1. Excepciones Temporales con Vencimiento (`.trivyignore.yaml`)

Los gates `scan-images`, `sca-dependencies` e `iac-misconfig` leen `.trivyignore.yaml`. Una vulnerabilidad `CRITICAL` o `HIGH` con parche solo puede exceptuarse por uno de estos motivos:

1. **Cambio mayor incompatible:** aplicar el parche exige una migración mayor que no entra en el corto plazo.
2. **Falso positivo demostrado.**
3. **Parche publicado upstream pero ausente del repositorio de la base, con componente ausente** *(agregado el 2026-11-13)*: el arreglo existe en la distribución de origen (por ejemplo, RHEL) pero todavía no en los repositorios de los que actualiza la imagen (por ejemplo, UBI), de modo que la actualización diaria del SO no lo puede instalar, **y** el componente vulnerable no está instalado en la imagen. La entrada se ata al paquete exacto con `purls` (si la versión del paquete cambia, la excepción deja de aplicar) y vence en dos semanas como máximo.

Toda entrada lleva `id`, `statement` y `expired_at`. Al vencer, Trivy vuelve a bloquear. Las vulnerabilidades sin parche no van en este archivo: `--ignore-unfixed` ya las filtra en el gate.

**Excepciones vigentes:**

| Imagen | Paquete | CVE | Motivo | Vence |
|---|---|---|---|---|
| `db` (`mariadb:11.8.9-ubi9`) | `krb5-libs 1.21.1-10.el9_8.1` | 14 `HIGH`: CVE-2026-71199, CVE-2026-71200, CVE-2026-107364, CVE-2026-112315 a CVE-2026-112323, CVE-2026-118380, CVE-2026-119079 | 3 | `2026-11-27` |

Detalle de `krb5-libs` (pipeline 16761, job `scan-images [db]`, 2026-11-13): el arreglo es `1.21.1-10.el9_9.2` de RHEL, pero `ubi-9-baseos-rpms` solo ofrece `el9_8.1`, y un build sin caché con `--pull` y `microdnf upgrade` no encuentra nada que actualizar. Los 14 CVE afectan al KDC y a `kadmind` (DoS y alteración de solicitudes de administración). Ni `krb5-server` ni `krb5-workstation` están instalados: solo está la librería cliente, y MariaDB no corre ningún servicio Kerberos. Verificado en local: el gate pasa con la excepción y vuelve a bloquear si el `purl` no coincide o si la fecha está vencida. Si al vencer la excepción UBI sigue sin publicar el paquete, se vuelve a evaluar con una nueva fecha y nueva evidencia.

`[COMPLETAR EN FASE 5]`

### 5.2. Vulnerabilidades sin Parche (`unfixed`) y Controles Compensatorios Verificables

`[COMPLETAR EN FASE 5]`

### 5.3. Procedimiento Operativo ante "Pipeline en Rojo sin Cambios de Código"

`[COMPLETAR EN FASE 5]`

### 5.4. Riesgos Aceptados del Entorno Académico (Repositorios Públicos, Cuenta Personal `fededlV` y Host Key TOFU en Sandbox)

`[COMPLETAR EN FASE 5]`

### 5.5. Aislamiento de Credenciales en la VM Compartida `docker-alumnos01`

`[COMPLETAR EN FASE 3]`

## 6. Detección de Secretos y Protocolo de Rotación (Gitleaks)

`[COMPLETAR EN FASE 0]`

`[COMPLETAR EN FASE 5]`

## 7. Gestión de Secretos en GitLab CI/CD y Autenticación contra Registries

### 7.1. Tabla de Variables Protegidas, Enmascaradas y por Alcance de Entorno

`[COMPLETAR EN FASE 0]`

`[COMPLETAR EN FASE 5]`

### 7.2. Variables Heredadas del Grupo de la Cátedra y Esquema de Nombres Planos

`[COMPLETAR EN FASE 0]`

`[COMPLETAR EN FASE 5]`

### 7.3. Autenticación con Mínimo Privilegio en Staging y en AWS EC2 (`--password-stdin` y `docker logout`)

`[COMPLETAR EN FASE 3]`

`[COMPLETAR EN FASE 4]`

## 8. Seguridad en Runners y Mitigación del Socket Docker Compartido

`[COMPLETAR EN FASE 2]`

`[COMPLETAR EN FASE 5]`

## 9. Documentación de Seguridad por Microservicio

`[COMPLETAR EN FASE 5]`

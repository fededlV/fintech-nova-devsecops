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

`[COMPLETAR EN FASE 5]`

### 4.3. Evidencia de Bloqueo del Pipeline ("Pipeline en Rojo")

`[COMPLETAR EN FASE 5]`

## 5. Gestión de Excepciones y Riesgos Aceptados

### 5.0. Falsos Positivos Auditados de Gitleaks (`.gitleaksignore`)

| Fingerprint | Regla | Justificación |
|---|---|---|
| `f1036a5745083e2b01c426b18bc913947dfaf0c6:docs/evidencia/fase0-bitacora.md:generic-api-key:270` | `generic-api-key` | Línea 270 de la bitácora de la Fase 0: la etiqueta de imagen citada allí no existe y se usó a propósito para provocar un fallo de pull (`manifest unknown`). No es una credencial: la regla se activó por la entropía del sufijo numérico de la etiqueta. Esa etiqueta no se repite aquí para no generar un falso positivo nuevo. Auditado el 2026-11-12. |

El fingerprint incluye el SHA del commit, así que solo cubre el commit original. Para que el falso positivo no reaparezca si ese contenido se reescribe (squash o rebase), la línea lleva además el marcador inline `gitleaks:allow`, que Gitleaks respeta en cualquier commit.

Una credencial real nunca se agrega a `.gitleaksignore`: se revoca, se rota y se corrige el historial según el protocolo de la Parte IV.1.

### 5.1. Excepciones Temporales con Vencimiento (`.trivyignore.yaml`)

`[COMPLETAR EN FASE 2]`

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

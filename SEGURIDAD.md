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

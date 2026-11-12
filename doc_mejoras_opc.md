# Contexto

Ya existe la estructura del camino mínimo: `CLAUDE.md`, `docs/ESPECIFICACION.md`, `docs/PLAN.md`, `docs/adr/` y `docs/historico/` con los documentos v2.3. Tu tarea es crear la documentación de las **mejoras opcionales**, para implementarlas una vez que el camino mínimo esté completo y llevar el trabajo a un nivel profesional destacado.

# Regla absoluta: cero invención

- Solo se documentan mejoras que **ya figuran** en las fuentes, o propuestas explícitamente marcadas como tales (ver abajo). No agregues mejoras nuevas.
- No inventes versiones de herramientas, flags, permisos de AWS, capacidades del GitLab del LabSys ni resultados. Todo lo no confirmado lleva `[VERIFICAR]` con su método de comprobación.
- No presentes una propuesta como decisión tomada.

# Criterio de entrada (obligatorio en todos los documentos)

Ninguna mejora se empieza a implementar hasta que el camino mínimo cumpla todos los criterios de cierre de las Fases 0 a 4 de `docs/PLAN.md`. Cada mejora debe poder implementarse, probarse y **desactivarse** de forma independiente, sin romper el circuito mínimo.

# Mejoras ya decididas en las fuentes (Categoría A)

Tomá el contenido de `docs/historico/` (lista de "Mejoras opcionales" de la Parte VII y referencias relacionadas):
1. **Labels OCI y SBOM CycloneDX por imagen** (C-21). La firma con `cosign` figura como mejora futura: documentala como tal, sin diseño detallado si las fuentes no lo tienen.
2. **Usuarios de base de datos individuales por microservicio** en `00-databases.sh` (C-16).
3. **Job manual `provision-ec2` con AWS CLI**, condicionado a los permisos IAM del `LabRole` (C-02). Si los permisos no lo permiten, el resultado esperado es documentar el bloqueo como mejora evaluada.
4. **Cruce automático contra el catálogo CISA KEV** para vulnerabilidades `unfixed` (C-10).
5. **KICS** como complemento del script de política sobre el compose (C-08).

# Propuestas pendientes de decisión (Categoría B)

Surgieron de una revisión técnica y **todavía no fueron aprobadas** por el equipo. Documentalas con su ADR en `Estado: Propuesto`, presentando pros y contras sin recomendar una opción como final:
1. **Caché compartida de la base de Trivy** (un solo job la descarga y la comparte por artifact o caché), para reducir las descargas desde la IP compartida del laboratorio.
2. **Copia entre registries con `crane` o `skopeo`** en `promote-images`, sin usar el daemon Docker compartido.
3. **Procedimiento de excepción** cuando un gate falla por una dependencia externa caída (base de Trivy o reglas de Semgrep) y no por el código.

# Documentos a crear

## 1. `docs/MEJORAS.md` (índice)

Tabla con: mejora, categoría (A o B), valor que aporta (técnico y para la demo ante el CTO), esfuerzo relativo (bajo, medio o alto) justificado en una línea, dependencias, estado (`Pendiente`, `En curso`, `Hecha` o `Descartada`) y enlace a su documento. **Mantené el orden de prioridad de las fuentes** para la Categoría A; para la Categoría B no asignes prioridad.

## 2. `docs/mejoras/<nombre>.md` (uno por mejora)

Cada uno con estas secciones:
- **Objetivo** y **valor**, con su trazabilidad a la fuente (ID C-xx o "Propuesta de revisión").
- **Prerrequisitos** y **verificaciones previas** `[VERIFICAR]` (por ejemplo, permisos IAM o disponibilidad de la herramienta en los runners).
- **Diseño**: solo lo que las fuentes definen. Lo no definido va en `Preguntas abiertas`.
- **Tareas** con casilla y responsable (`[CC]`, `[YO]` o `[CC→YO]`), igual que `docs/PLAN.md`.
- **Criterio de aceptación verificable.**
- **Cómo desactivarla** sin afectar el camino mínimo.
- **Riesgos** e impacto en la duración del pipeline (marcado `[COMPLETAR TRAS MEDIR]`).
- **Evidencia a generar** para `SEGURIDAD.md`, el `README.md` o la demo.

## 3. ADR

- Las mejoras de la Categoría A que impliquen una decisión de arquitectura llevan su ADR (numeración desde el último existente), con `Estado: Aceptado` solo si las fuentes ya la deciden; si no, `Propuesto`.
- Las de la Categoría B llevan ADR con `Estado: Propuesto`.

## 4. Integración mínima con lo existente

- En `docs/PLAN.md`, agregá al final una sección `Mejoras opcionales` que solo enlace a `docs/MEJORAS.md`, sin duplicar tareas.
- No modifiques `docs/ESPECIFICACION.md` ni `CLAUDE.md`, salvo para agregar el puntero a `docs/MEJORAS.md` si falta.

# Entrega

Respondé con: (1) el árbol de archivos creados; (2) la tabla de `docs/MEJORAS.md`; (3) la lista consolidada de `[VERIFICAR]` y `Preguntas abiertas`; (4) la confirmación de que no se agregaron mejoras, valores ni decisiones fuera de las fuentes y de las propuestas de la Categoría B.
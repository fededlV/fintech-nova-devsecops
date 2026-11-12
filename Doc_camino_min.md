# Contexto

La fuente de verdad son `ANALISIS_Y_ESPECIFICACION_PARTE2.md` y `PLAN_IMPLEMENTACION_PARTE2.md` en su versión **v2.3**. Tu tarea es reorganizar ese contenido en una estructura de trabajo para implementar el **camino mínimo obligatorio** del TP. La implementación la va a hacer Claude Code junto con los integrantes del equipo.

# Regla absoluta: cero invención

- Todo contenido debe poder rastrearse a una sección de los documentos v2.3, al enunciado del TP o al `.gitlab-ci.yml` de ejemplo de la cátedra.
- Lo que no esté confirmado se marca `[VERIFICAR]` (con su método de verificación) y no se presenta como hecho.
- Los resultados que aún no se midieron se marcan `[COMPLETAR EN FASE 5]`. No escribas cifras, conteos de CVE, tiempos ni capturas.
- Si algo es necesario y los documentos no lo definen, anotalo en una sección `## Preguntas abiertas` y no lo resuelvas por tu cuenta.
- Si encontrás contradicciones entre los documentos, listalas en `Preguntas abiertas` en vez de elegir una.

# Alcance del camino mínimo

Incluye solo lo necesario para cumplir el circuito exigido por el enunciado (`Evento → Controles estáticos → Build → Deploy → Live check`) en staging y producción, con la evidencia y la documentación entregable:

- **Fase 0:** todas las verificaciones (incluidas C-34 a C-37), el relevamiento de tags y digests de la Parte 1, y la creación de tokens y variables.
- **Fase 1:** contexto de build por servicio, runtimes con soporte, usuarios `no-root`, `LABEL com.fintechnova.grupo=grupo16`, healthchecks, compose parametrizado, verificación de endpoints contra `nginx.conf` y código que pasa los linters. Quedan **fuera** los labels OCI y el SBOM (C-21) y los usuarios de base de datos por servicio.
- **Fase 2:** controles estáticos de la matriz de la Parte IV (Gitleaks, Semgrep, Hadolint, linters, yamllint, script de política del compose, `trivy fs`, `trivy config`), `build-images` y `scan-images`. **KICS queda fuera.**
- **Fase 3:** `deploy-staging`, `verify-staging` y `cleanup-old-images.sh`.
- **Fase 4:** `promote-images` (sin `:latest`), script de variables de sesión, `deploy-production`, `verify-production` con la prueba negativa del puerto 80 y la prueba de rollback.
- **Fase 5:** medición Antes/Después, medición DAG frente a serie, prueba de gate en rojo, capturas y documentación entregable.
- **Fase 6:** demo y Plan B.

Si algún ítem de los documentos no encaja claramente en "mínimo" u "opcional", ubicalo en `Preguntas abiertas` con la etiqueta `[CONFIRMAR CONTRA ENUNCIADO]`.

# Documentos a crear

## 1. `CLAUDE.md` (raíz del repositorio)

Es lo que Claude Code lee al iniciar cada sesión. Debe ser **breve (máximo unas 150 líneas)** y contener solo reglas y punteros, sin repetir la especificación (debe encontrarse redactado en Ingles):
- Qué es el proyecto en 3 o 4 líneas, y los 7 servicios.
- **Reglas no negociables:** sin `allow_failure: true` en gates; sin `CI_DEBUG_TRACE` ni `set -x` con credenciales; `docker login` solo con `--password-stdin`; ningún secreto en el repositorio, en `--build-arg` ni en capas de imagen; esquema de nombres de imagen de C-32 y C-33; nunca usar `CI_REGISTRY_IMAGE`; nunca publicar ni desplegar `:latest`; versiones de herramientas e imágenes fijadas según la tabla de la Fase 0.
- **Forma de trabajo:** una tarea del plan por vez, en una rama propia, con commits chicos; no marcar una tarea como cumplida sin la verificación indicada en su criterio; si la realidad contradice la documentación, detenerse, informar y actualizar `docs/ESPECIFICACION.md` en el mismo commit que el cambio; no avanzar a la Fase 4 sin la Fase 3 en verde.
- **Límites:** qué no puede hacer Claude Code (crear tokens, cargar variables en la UI de GitLab, operar la consola de AWS, decidir sobre `Preguntas abiertas`) y que en esos casos debe pedir la acción al integrante.
- Punteros a `docs/ESPECIFICACION.md`, `docs/PLAN.md` y `docs/adr/`.
- Comandos de verificación local por servicio, **solo los que figuran en los documentos** (por ejemplo `flake8`, `go vet`, `dotnet format --verify-no-changes`).

## 2. `docs/ESPECIFICACION.md`

Es el contenido normativo de la especificación v2.3, limitado al camino mínimo:
- Sin el historial de cambios C-01 a C-37 en el cuerpo. Al final va un apéndice breve `Trazabilidad` con una tabla `ID → sección`.
- Se debe considerar la implementación de la Auditoría Microservicio por Microservicio y Deuda Técnica Detectada.
- Cada dato aparece una sola vez. Lo opcional se reemplaza por una línea: "Fuera del camino mínimo: ver `docs/MEJORAS.md`".
- Conservá las decisiones, las tablas de variables, la matriz de políticas, los diagramas, los runbooks y el troubleshooting.

## 3. `docs/PLAN.md`

Lista de tareas operativa:
- Por fase, cada tarea con una casilla `- [ ]`, un responsable y una referencia a la sección de `ESPECIFICACION.md` (sin copiar su contenido).
- Responsables: `[CC]` (Claude Code: código, YAML, scripts y documentación), `[YO]` (integrante: UI de GitLab, Docker Hub, consola de AWS, consultas a docentes, demo) y `[CC→YO]` (Claude Code lo prepara y un integrante lo ejecuta o valida en el entorno real, como el job de diagnóstico de la Fase 0).
- Cada tarea tiene un **criterio de cumplimiento verificable**, por ejemplo "job X en verde en el pipeline #...".
- Al inicio, una **ruta incremental**: primero un pipeline mínimo de punta a punta con un solo servicio (build, push, deploy y verify en staging) y después la extensión a los 7 servicios y a los gates, uno por uno.
- Una sección `Estado` al final para que los integrantes registren el avance.

## 4. `docs/adr/ADR-001.md` a `ADR-006.md` y los ADR de las puertas de decisión

- Usá el formato Contexto, Decisión, Alternativas consideradas, Consecuencias y Estado.
- El contenido sale exclusivamente de la Parte V.4 de la especificación y de C-36.
- Si C-37 dejó una decisión pendiente (alternativa al SSH), creá su ADR con `Estado: Pendiente` y las alternativas `[VERIFICAR]`, sin elegir ninguna.

## 5. Plantillas de los entregables (solo estructura)

Creá `SEGURIDAD.md` (raíz), `ERRORES.md` y `AWS_EC2.md` **únicamente con encabezados y marcadores** `[COMPLETAR EN FASE X]`, sin datos. Si ya existen en el repositorio, **no los sobrescribas**: listá qué secciones faltan agregar.

## 6. Archivado

Mové los dos documentos v2.3 originales a `docs/historico/` sin modificarlos.

# Entrega

Al terminar, respondé con: (1) el árbol de archivos creados o movidos; (2) la sección `Preguntas abiertas` consolidada; (3) la confirmación de que no agregaste valores ni decisiones que no estén en las fuentes, junto con la lista de cada `[VERIFICAR]` pendiente.
# Contexto

Trabajás sobre `ANALISIS_Y_ESPECIFICACION_PARTE2.md` y `PLAN_IMPLEMENTACION_PARTE2.md` (ambos v2.2) del TP Parte 2 (Grupo 16, FinTech Nova). Una revisión detectó tres problemas que hay que corregir antes de usarlos como base de los próximos documentos. Subí ambos a **v2.3** y registrá los cambios como **C-35**, **C-36** y **C-37** en una sección `v2.2 → v2.3`.

# Regla general

No inventes valores. Toda versión, nombre, puerto, endpoint o comportamiento que no esté confirmado debe quedar como `[VERIFICAR]`, indicando la fuente oficial o el comando con el que se comprueba en la Fase 0. No agregues decisiones que no estén en este prompt.

# C-35: Versiones de runtime posiblemente sin soporte

**Problema:** Las versiones propuestas en la Parte I.4 y en la Fase 1 (tarea 4) pueden estar fuera de soporte en noviembre de 2026. Go soporta solo las dos últimas versiones mayores, por lo que `golang:1.24` o `1.25` probablemente ya no tengan soporte. `alpine:3.21` estaría en su fin de soporte, y Node 24 sería preferible a Node 22. Estos datos no están verificados.

**Cambios:**
1. Reemplazá los números concretos de versión de **Go, Alpine, Node, NGINX y .NET** por la fórmula "versión vigente con soporte, verificada en Fase 0", con el `[VERIFICAR]` correspondiente y su fuente oficial: go.dev/doc/devel/release, alpinelinux.org/releases, nodejs.org (calendario de releases), nginx.org (rama stable) y el ciclo de vida oficial de .NET de Microsoft. Podés mencionar versiones como candidatas a confirmar, pero nunca como decisión tomada.
2. Agregá a la Fase 0 una tarea que **registre en una tabla** la versión elegida de cada runtime, su fecha de fin de soporte y la URL consultada. La Fase 1 usa exclusivamente los valores de esa tabla.
3. Agregá como criterio: no se elige ninguna versión cuyo fin de soporte sea anterior a la fecha prevista de la defensa del TP.
4. Mantené el objetivo de C-07: compilar Go con una versión con soporte para eliminar los CVE de la stdlib embebidos en el binario.

# C-36: Preservación de la línea base "Antes" en Docker Hub

**Problema:** La Fase 1 indica conservar las imágenes de la Parte 1 en `docker.io/fededlv/<servicio>` para la medición Antes/Después de la Fase 5 (C-30). Pero `promote-images` publica `:latest` en esos mismos repositorios en cada push a `main`, así que si la Parte 1 usó `:latest`, la línea base se pierde en la primera promoción.

**Decisiones:**
1. **Antes de la primera ejecución de `promote-images`**, como tarea de la Fase 0 a cargo de un integrante:
   - Relevar qué tags existen hoy en los 7 repositorios de `fededlv` (`[VERIFICAR]` en Docker Hub; no asumas cuáles son).
   - Registrar el **digest** (`sha256:...`) de cada imagen de la Parte 1 en un archivo versionado, por ejemplo `docs/evidencia/parte1-digests.md`.
   - Re-etiquetar esas imágenes con el tag inmutable `parte1` (`docker.io/fededlv/<servicio>:parte1`).
2. **`promote-images` deja de publicar `:latest`.** Publica solo `:$CI_COMMIT_SHORT_SHA` y, en tags `v*`, también `:$CI_COMMIT_TAG`. La justificación es que el compose exige un tag explícito (`${IMAGE_TAG:?...}`), por lo que `latest` no aporta y es un tag mutable.
3. La medición oficial de la Fase 5 escanea `fededlv/<servicio>:parte1` (o los digests registrados) contra las imágenes de la Parte 2.
4. Actualizá todas las menciones de `:latest` en `promote-images` (Fase 4, Parte V y diagramas), en la Fase 1 tarea 1 y en la Fase 5 tarea 1.

# C-37: Conectividad completa en Fase 0 y puerta de decisión para SSH hacia AWS

**Problema:** La Fase 0 solo prueba la descarga de la base de Trivy, pero el pipeline depende de muchos más destinos externos. Además, si el laboratorio bloquea la salida por el puerto 22 hacia AWS, la ruta de producción por SSH es inviable, y los documentos no lo contemplan.

**Cambios:**
1. Agregá al job de diagnóstico de la Fase 0 una **matriz de conectividad saliente** desde `runner-without-dind`, con una fila por destino y el resultado (OK o falla). Incluí los destinos que el propio pipeline documentado necesita:
   - Docker Hub (registry e imágenes base), `ghcr.io` y `public.ecr.aws` (base de Trivy).
   - Reglas de Semgrep (registry de reglas de semgrep.dev).
   - Repositorios de dependencias del stack: Maven Central, NuGet, npm, PyPI y el proxy de módulos de Go.
   - `$CI_REGISTRY` y `docker-alumnos01`.
   - Puertos 22 y 443 hacia una EC2 de prueba.

   Si algún job documentado necesita un destino que no figura en esta lista, agregalo y justificá de qué job proviene. No agregues destinos sin esa justificación.
2. Convertí la prueba de SSH hacia AWS en una **puerta de decisión** explícita:
   - **Si el puerto 22 de salida funciona:** se sigue con el diseño actual.
   - **Si falla:** no se avanza a la Fase 4. Se consulta a los docentes y se documentan como **alternativas a evaluar** (todas `[VERIFICAR]`, sin elegir ninguna): (a) AWS Systems Manager (SSM) por HTTPS, sujeto a los permisos IAM del `LabRole` del sandbox; (b) un runner registrado en la propia EC2, sujeto a que la EC2 pueda alcanzar el GitLab del LabSys; (c) la vía que indique la cátedra. La decisión final se registra en un ADR nuevo.
3. Para cada destino que falle en la matriz, el criterio de cierre de la Fase 0 exige una nota con su impacto y la acción a tomar (alternativa o consulta), sin inventar soluciones.

# Restricciones

- No modifiques otras decisiones (C-01 a C-34) salvo lo que contradiga estos tres cambios.
- Mantené el estilo, la numeración y el formato existentes.
- Al terminar, entregá: (1) la lista de secciones modificadas en cada archivo; (2) una búsqueda que confirme que no quedan referencias a publicar `:latest` en `promote-images`; (3) una búsqueda que confirme que no quedan números de versión de runtime presentados como decisión firme.
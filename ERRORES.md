- Correr deploy.sh: "env file /home/ec2-user/tp-grupo16/api-pagos.env not found: stat /home/ec2-user/tp-grupo16/api-pagos.env: no suchfile or directory"
    - Se debe a que como implementamos el uso de las variables de entorno dentro de una carpeta para tenerlas centralizadas y hacer que el despliegue sea más sencillo, y debido a esto debemos actualizar el docker-compose para asignar correctamente las variables de entorno. 

- Fallo de Smoke Test: 
    """[FALLO] https://54.81.15.185/api/clientes respondió 500
    [FALLO] https://54.81.15.185/api/pagos respondió 500
    [FALLO] https://54.81.15.185/api/facturas respondió 502
    [FALLO] https://54.81.15.185/api/transacciones respondió 500
    [FALLO] https://54.81.15.185/api/tarjetas respondió 500"""
    - Se debe al falló en la conexión con la base de datos, ya que se especificaba de forma incorrecta el hostname y no estaba alineado con el que se especifica en el docker-compose.yml. Luego de este cambio, al correr nuevamente el script deploy.sh copiará la carpeta envs/ con los valores corregidos a la EC2. Cuando haga docker compose up -d, Docker detectará que los .env cambiaron, reiniciará los contenedores de las APIs, y esta vez se conectarán exitosamente al contenedor db

- Fallo 502 en servicio de facturas hecho con Java
    - Al principio teniamos configurado para que el script realicé el smoke test a los 25 segundos, y al ejecutarse y llegar al api-facturas, este todavía se estaba cargando, por ende daba error al hacer la request. Ahora aplicamos una tecnica de reintentos en nuestro script para hacer el curl hasta que todos los servicios respondan un código 200. 
- Campo "pais" en blanco al listar las transacciones en la interfaz
    - Se debe a un bloqueo por límite de peticiones (Rate Limiting) de la API pública externa de geolocalización (`ipapi.co`) al consultar desde la instancia EC2. Al provenir las peticiones de una IP pública de AWS, la capa gratuita limitaba rápidamente el acceso respondiendo con un error (`RateLimited`). Como el microservicio `api-transacciones` está programado de forma resiliente, atrapaba este error de terceros y dejaba el país en blanco (`""`) para evitar que fallara la creación de la transacción en la base de datos. Se solucionó modificando el archivo `geolocation.go` para utilizar una API alternativa (`ipwho.is`) que es menos restrictiva con IPs de la nube, y luego construyendo y redesplegando la nueva versión de la imagen Docker en el clúster.

---

# Parte 2 — Errores detectados en la revisión de la documentación

Revisión realizada el 2026-11-06 sobre `docs/ESPECIFICACION.md`, `docs/PLAN.md` y el repositorio, antes de implementar el pipeline.

**Estado de los 8 errores (2026-11-16): corregidos en la documentación e implementados.** La última columna indica dónde se validó cada uno.

| Error | Documentación corregida | Implementación | Validación |
|---|---|---|---|
| **E-01** | `ESPECIFICACION.md` (I.2 y IV.4), `PLAN.md` (1.4) | `web/Dockerfile` con `USER nginx` (Tarea 1.4) | `iac-misconfig` en verde en `develop` y `main`; si se quita el `USER`, el pipeline 16984 queda en rojo (bitácora §43) |
| **E-02** | `ESPECIFICACION.md` (I.2 y IV.1), `PLAN.md` (1.4 y 2.3) | `packages.lock.json` versionado en `api-tarjetas` (Tarea 1.4) | `sca-dependencies` en verde (Tarea 2.3, pipeline 16705) |
| **E-03** | `ESPECIFICACION.md` (IV.1 y V.1.A.2), `PLAN.md` (2.3) | Jobs `resolve-maven-deps` y `sca-dependencies` con `--offline-scan` | `api-facturas/pom.xml`: 74 paquetes, igual que en modo online (2026-11-12) |
| **E-04** | `ESPECIFICACION.md` (V.1.A.2), `PLAN.md` (0.6) | Job de diagnóstico de la Fase 0 | Pipeline de diagnóstico de `a8247d4` (bitácora §7) |
| **E-05** | `ESPECIFICACION.md` (IV.2), `ADR-003`, `PLAN.md` (2.2) | `scan-images` con `--image-src remote`, `--java-db-repository` y `--skip-java-db-update` | `scan-images` x7 en verde (Tarea 2.2, pipeline 16570) |
| **E-06** | `ESPECIFICACION.md` (II.4, III.2, IV.3 y V.2.C), `ADR-005`, `CLAUDE.md`, `PLAN.md` (2.2 y 4.1) | `build-images` reutiliza la candidata; `promote-images` no republica un `:<sha>` | Tag `v1.0.0`: mismo digest antes y después (bitácora §29-32) |
| **E-07** | `ESPECIFICACION.md` (V.1.A.5, V.1.C y V.2.C), `SEGURIDAD.md` (5.5), `CLAUDE.md`, `PLAN.md` (3.2 y 4.3) | `DOCKER_CONFIG` por job y limpieza en `after_script` en `deploy-staging` y `deploy-production` | Fallo forzado de `pull` en staging (job 107153, bitácora §24) y en producción (job 111072, bitácora §37): 0 credenciales al terminar |
| **E-08** | `PLAN.md` (Ruta Incremental, orden de ejecución y 0.5), `ESPECIFICACION.md` (II.1, V.1.C y Preguntas abiertas §2.5), `ADR-001` | Rama protegida `develop` y Etapas A y B | Etapa A en verde en `develop` (bitácora §13) |

Tipos de evidencia:
- **Comprobado:** se ejecutó la herramienta o se consultó la fuente.
- **Deducido:** surge del diseño documentado y todavía no se reprodujo en el pipeline.

## E-01 — `web` frena el gate `iac-misconfig` por ejecutarse como root

- **Problema:** la especificación solo exige workers no-root en `web`, y `web/Dockerfile` no declara `USER`. El gate bloquea hallazgos `CRITICAL` y `HIGH`.
- **Evidencia (comprobado):** `trivy config` 0.76.2 sobre el repositorio informa `DS-0002 (HIGH): Specify at least 1 USER command in Dockerfile with non-root user as argument` en `web/Dockerfile`. También lo informa en `api-facturas/Dockerfile` y `api-transacciones/Dockerfile`, cuya corrección ya está prevista.
- **Corrección:** declarar un `USER` no-root en `web/Dockerfile` y ajustar `web/entrypoint.sh`, que hoy escribe el certificado en `/etc/nginx/ssl`. También hay que dar permisos de escritura a las rutas de PID y temporales de NGINX y comprobar que pueda abrir el puerto `443`.
- **Validación (Fase 1):** `trivy config` sin `DS-0002` en los 7 `Dockerfile`, `id -u` distinto de `0` en `web` y respuesta HTTPS correcta.

## E-02 — La SCA no audita las dependencias de `api-tarjetas`

- **Problema:** la Parte IV.1 (fila 5) indica que `trivy fs` audita `ApiTarjetas.csproj`, pero Trivy no analiza ese formato. El job termina en verde sin haber revisado el servicio.
- **Evidencia (comprobado):** `trivy fs` 0.76.2 sobre `api-tarjetas/` devuelve `Results: []`. La [documentación de Trivy para .NET](https://github.com/aquasecurity/trivy/blob/main/docs/guide/coverage/language/dotnet.md) lista `*.deps.json`, `packages.config`, `*Packages.props` y `packages.lock.json`.
- **Corrección:** agregar `<RestorePackagesWithLockFile>true</RestorePackagesWithLockFile>` en `ApiTarjetas.csproj`, versionar `packages.lock.json` y corregir la fila 5.
- **Validación (Fase 2):** `trivy fs` lista `api-tarjetas/packages.lock.json` como objetivo analizado.

## E-03 — `trivy fs` puede fallar por límite de peticiones de Maven Central

- **Problema:** al analizar `pom.xml`, Trivy consulta Maven Central. Si recibe un `429`, el job termina con error fatal y el gate falla por un motivo ajeno a las vulnerabilidades. El riesgo puede ser mayor desde la IP de salida compartida del laboratorio.
- **Evidencia (comprobado):** al ejecutar `trivy fs` sobre el repositorio desde una IP particular: `FATAL Error remote Maven repository returned 429 Too Many Requests for https://repo.maven.apache.org/maven2/org/springframework/boot/spring-boot-starter-parent/3.3.4/spring-boot-starter-parent-3.3.4.pom. Retry-After: 1758.`
- **Corrección:** poblar el repositorio local de Maven con `mvn dependency:resolve` antes del escaneo, como indica el propio mensaje de Trivy. Un job previo, `resolve-maven-deps`, lo entrega a `sca-dependencies` como artifact, solo con los POM, y Trivy lo lee desde `$HOME/.m2`. `--offline-scan` solo no alcanza: sin repositorio local, `pom.xml` da 4 paquetes (solo las dependencias directas). Con el repositorio local da 74, igual que en modo online, así que `sca-dependencies` usa las dos cosas juntas y no consulta Maven Central (verificado en local el 2026-11-12).
- **Validación (Fase 2):** `sca-dependencies` termina sin consultas fallidas a Maven Central y reporta las dependencias de `api-facturas`.

## E-04 — La matriz de conectividad de la Fase 0 está incompleta

- **Problema:** faltan destinos que el pipeline necesita y hay filas con el origen equivocado, por lo que la Fase 0 podría aprobarse y fallar después en la Fase 2.
- **Evidencia (comprobado):**
  - `api-tarjetas/Dockerfile` descarga sus imágenes de `mcr.microsoft.com`, que no figura en la matriz.
  - La [referencia CLI de Trivy](https://github.com/aquasecurity/trivy/blob/main/docs/guide/references/configuration/cli/trivy_image.md) usa `mirror.gcr.io` por defecto para la Java DB y el paquete de checks, y tampoco figura.
  - La matriz ubica `hadolint` y `trivy` en `ghcr.io`, pero las imágenes `hadolint/hadolint` y `aquasec/trivy` se descargan de Docker Hub.
- **Corrección:** agregar ambos destinos en la Parte V.1.A.2 y en el job de diagnóstico, y corregir los jobs asociados a `ghcr.io` y Docker Hub.
- **Validación (Fase 0):** el pipeline de diagnóstico registra un resultado `RESULT:` para cada fila de la matriz corregida.

## E-05 — A `scan-images` le faltan opciones de Trivy

- **Problema:** la especificación exige escanear desde el registry y no volver a descargar bases en el gate, pero no define las opciones necesarias:
  - Sin `--image-src remote`, Trivy intenta primero el daemon Docker si el job tiene acceso al socket, que en este entorno es compartido.
  - `--skip-db-update` no cubre la Java DB, que `api-facturas` necesita.
  - `--db-repository` tampoco define el origen de la Java DB.
- **Evidencia:**
  - **Comprobado:** la referencia CLI de Trivy indica `--image-src` con orden por defecto `docker,containerd,podman,remote`, y opciones separadas `--skip-java-db-update` y `--java-db-repository`. El job `diag-trivy-registry` de `.gitlab-ci.yml` ya usa `--image-src remote`.
  - **Deducido:** el efecto sobre el pipeline, que todavía no se reprodujo.
- **Corrección:** agregar `--image-src remote` y `--java-db-repository` al Paso A, y `--image-src remote` y `--skip-java-db-update` al Paso B de la Parte IV.2.
- **Validación (Fase 2):** el log de `scan-images` de `api-facturas` no muestra una segunda descarga de bases en el Paso B y el escaneo funciona con la imagen ausente del daemon.

## E-06 — Un pipeline de tag sobrescribe la imagen ya validada

- **Problema:** la especificación promete que la misma imagen inmutable pasa de `staging` a `production`. Sin embargo, un tag `v*` sobre un commit que ya corrió en `main` vuelve a construir la imagen y pisa el mismo `:$CI_COMMIT_SHORT_SHA`, tanto en `$CI_REGISTRY` como en Docker Hub. Lo mismo ocurre al reejecutar un pipeline.
- **Evidencia (deducido):** Parte II.1 (disparo en `main` y en tags `v*`), Parte II.4 (cada corrida construye los 7 servicios) y Parte V.2.C (`promote-images`). Los tags de Docker Hub no son inmutables por sí mismos.
- **Corrección:** un SHA corresponde a una sola imagen. `build-images` reutiliza la candidata si ya existe, también al reejecutar un pipeline. En un pipeline de tag, si no existe, falla con un mensaje claro. `promote-images` no vuelve a publicar un `:<sha>` existente y, en tags, solo agrega `:$CI_COMMIT_TAG`. Los controles, el escaneo y los live checks se ejecutan igual. Como consecuencia, reconstruir para incorporar un parche requiere un commit nuevo.
- **Validación (Fase 4):** el digest de `docker.io/fededlv/<servicio>:<sha>` es el mismo antes y después del pipeline del tag.

## E-07 — Pueden quedar credenciales en la VM compartida y en la EC2

- **Problema:** `docker logout` no se ejecuta si falla un paso anterior:
  - En `deploy-staging`, si falla `docker compose pull`, la sesión queda abierta en la VM compartida. Si los grupos comparten usuario del sistema (a confirmar en la Fase 0), su configuración de Docker también sería compartida y `chmod 600` no aislaría los archivos `.env`.
  - En `deploy-production`, `pull && up && logout` omite el `logout` ante cualquier fallo y deja el token en la EC2.
- **Evidencia (deducido):** pasos de la Parte V.1.C y comando de la Parte V.2.C. El job `diag-staging-vm` de `.gitlab-ci.yml` ya evita este riesgo con un `DOCKER_CONFIG` temporal.
- **Corrección:**
  - Definir `DOCKER_CONFIG: /tmp/docker-config-$CI_JOB_ID` como variable del job y eliminarlo en `after_script`. No se usa `mktemp` porque `after_script` corre en otro shell y perdería la ruta.
  - En la EC2, ejecutar el `logout` aunque falle el despliegue y conservar el código de salida (lógica probada en `sh` con fallos simulados de `cd`, `pull` y `up`), con un intento adicional en `after_script`.
  - Si se confirma el usuario compartido, registrarlo como riesgo aceptado en `SEGURIDAD.md`.
- **Validación (Fases 3 y 4):** forzar un fallo de `pull` y comprobar que no queda la credencial en la configuración de Docker de la VM ni de la EC2.

## E-08 — El plan no se puede ejecutar en el orden escrito

- **Problema:**
  - La Etapa A despliega solo `web`, pero `deploy-staging` ejecuta `pull` y `up` de los 7 servicios, que todavía no tendrían imagen.
  - La Etapa A necesita jobs de las tareas 2.2 y 3.2, y los gates de la tarea 2.3 se activan después de staging, aunque el plan esté ordenado por fases.
  - `deploy-staging` solo corre en `main`, y las variables `Protected` no llegan a ramas sin proteger, de modo que no hay dónde probar el despliegue antes de integrarlo.
- **Evidencia (deducido):** `docs/PLAN.md` (Ruta Incremental, tareas 2.2, 2.3 y 3.2), Parte V.1.C y tabla de la Parte V.3.A.
- **Corrección:**
  - En la Etapa A, desplegar con `docker compose pull web` y `docker compose up -d --no-deps web`, y pasar al stack completo en la Etapa B.
  - Ejecutar las tareas según la tabla "Orden de ejecución de las tareas" de `docs/PLAN.md`.
  - Usar `develop` como rama de integración protegida para probar el despliegue antes de `main` (decisión del equipo, 2026-11-07).
- **Validación (Fases 2 y 3):** el corte vertical de la Etapa A termina en verde sin haber integrado cambios incompletos en `main`.

---

# Parte 2 — Errores encontrados durante la implementación

Problemas reales que aparecieron al construir y ejecutar el pipeline, en orden cronológico. El detalle y los logs están en [`docs/evidencia/fase0-bitacora.md`](docs/evidencia/fase0-bitacora.md).

| Id | Error | Causa | Corrección |
|---|---|---|---|
| **I-01** | GitLab rechaza `.gitlab-ci.yml` con `script config should be a string or a nested array of strings`, aunque `yamllint` lo da por válido (2026-11-07) | Una línea `- echo "RESULT: x"` contiene `: `, y YAML la interpreta como un mapa, no como un texto | Las líneas con `: ` van en bloques `- \|`; antes de cada push se valida con CI Lint de GitLab |
| **I-02** | `deploy-staging` termina con `exit 1` sin imprimir nada (bitácora §12) | El runner usa `errexit` y `pipefail`; `df` falla sobre el directorio de Docker (`userns-remap`) y el shell corta antes del mensaje | Cada medición de disco queda protegida y registrada en el log, con fallback a `$HOME` |
| **I-03** | `sast-semgrep` termina con `exit 2` sin mensaje de error | La imagen `semgrep/semgrep` define `SEMGREP_IN_DOCKER=1` y, sin un objetivo explícito, escanea `/src`, que en el runner está vacío | Los dos escaneos pasan `.` como objetivo (`880de22`) |
| **I-04** | `build-images` hace pull anónimo de Docker Hub en `develop` (bitácora §18) | `DOCKERHUB_USER` y `DOCKERHUB_TOKEN_RO` tenían alcance `staging`, y `build-images` no declara entorno | Alcance cambiado a `*` en la UI de GitLab; verificado con dos `Login Succeeded` (bitácora §19) |
| **I-05** | `db` queda sin bases de datos en staging y el healthcheck nunca pasa | El entrypoint de MariaDB espera 30 intentos (~48 s) al servidor temporal de inicialización; en la VM compartida no alcanza, el contenedor sale con `1` y al reiniciar saltea la inicialización | Espera ampliada a 180 intentos, con un control que hace fallar el build si cambia el bucle de la imagen base (merge `8031485`); reproducido en local con `--cpus 0.1` |
| **I-06** | `scan-images [db]` en rojo sin cambios en `db` (bitácora §20) | La DB de Trivy incorporó `CVE-2026-53613` (`util-linux`) con parche; más tarde pasó lo mismo con `perl-DBI` | La etapa final de los 7 `Dockerfile` actualiza todo el SO y `SECURITY_PATCH_DATE` refresca esa capa a diario (`SEGURIDAD.md` §3.2 y §5.3) |
| **I-07** | `scan-images [db]` en rojo por 14 `HIGH` de `krb5-libs` (pipeline 16761) | El parche existe en RHEL pero no en el repositorio de UBI, así que ninguna actualización lo instala | Excepción temporal atada al paquete exacto (`purls`), con vencimiento el 2026-11-27 (`SEGURIDAD.md` §5.1) |
| **I-08** | `secret-detection` en rojo en el MR !55 (bitácora §35) | Un test escribía una clave PEM falsa con el encabezado literal | El encabezado se arma en ejecución; como Gitleaks revisa todo el historial, se reescribió el commit (`c63194f` → `2307c76`) |
| **I-09** | Un despliegue fallido deja el `.env` de la EC2 con el tag nuevo (bitácora §38) | El job copia `.env` antes del `pull` | Sin impacto mientras nadie ejecute `docker compose` a mano. Mejora no implementada: reemplazar el directorio recién cuando el `pull` termina bien |
| **I-10** | `deploy-production` no conecta por SSH en una sesión nueva del Sandbox, y el script de sesión responde `401` (bitácora §39) | `EC2_IP` tenía la IP de la sesión anterior y el token de la API de GitLab estaba revocado | Token nuevo y ejecución del script al inicio de cada sesión |
| **I-11** | `scan-images [api-facturas]` en rojo por `context deadline exceeded` (pipeline 16963, bitácora §42) | Trivy descarga la Java DB dentro del escaneo y ese tiempo cuenta contra el timeout de 5 minutos; con 7 scans descargando a la vez no alcanzó | `TRIVY_TIMEOUT: 15m` en `scan-images` (MR !64) |

## El error más interesante del sprint (I-05)

El pipeline estaba en verde hasta `deploy-staging`, pero `db` quedaba vacía: sin las 5 bases y sin el usuario del healthcheck. No había ningún error en nuestro código. La imagen oficial de MariaDB arranca un servidor temporal para inicializar las bases y lo espera un tiempo fijo; en una VM compartida y cargada, ese tiempo no alcanzaba. El contenedor salía con error y, al reiniciarse por `restart: always`, encontraba el directorio de datos ya creado y salteaba la inicialización. **El impacto:** un reinicio "exitoso" dejaba la base inutilizable en silencio. Lo reprodujimos en local limitando la CPU a `0.1` y lo corregimos ampliando la espera, con un control en el build para enterarnos si la imagen base cambia ese bucle.


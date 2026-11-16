# Duración del pipeline: DAG frente a corrida en serie (Tarea 5.2)

> **Propósito:** medir en GitLab cuánto tiempo ahorra el DAG (`needs:` y matrices en paralelo) frente a correr los mismos jobs uno por uno.

## Método

Dos ramas de prueba salen de `develop` (`7b7e13b`) y nunca se mergean:

| Rama | Cambio sobre `.gitlab-ci.yml` |
|---|---|
| `test/pipeline-dag` | Agrega a `workflow:rules` el caso `$CI_COMMIT_BRANCH =~ /^test\/pipeline-/`. Las reglas de staging y producción no aplican a esa rama, así que el pipeline corre las etapas `static`, `build` y `scan` (27 jobs), que son las que el DAG paraleliza. Lleva además la corrección `TRIVY_TIMEOUT: 15m` (MR !64). |
| `test/pipeline-serie` | Lo mismo, y los 10 jobs de esas etapas (con sus matrices) comparten `resource_group: serial-measurement`. GitLab ejecuta un solo job del grupo por vez, así que los 27 jobs corren de a uno. |

Cada rama tiene un commit propio, así que `build-images` construye las 7 imágenes en los dos casos (no las encuentra ya publicadas en `$CI_REGISTRY`). Las dos corridas se hicieron el mismo día, con la capa de actualizaciones del SO ya en caché (`SECURITY_PATCH_DATE` del 2026-11-16).

## Resultados (2026-11-16)

| | DAG (pipeline 16974) | Serie (pipeline 16966) |
|---|---:|---:|
| Commit | `92d60756` | `f6ef6b2f` |
| Estado | `success` (27/27) | `success` (27/27) |
| Duración informada por GitLab | **575 s (9 min 35 s)** | **2186 s (36 min 26 s)** |
| Reloj de pared (creación → fin) | 9 min 41 s | 37 min 27 s |
| Suma de las duraciones de los jobs | 3423 s | 2186 s |

Por etapa (inicio del primer job → fin del último):

| Etapa | Jobs | DAG | Serie |
|---|---:|---:|---:|
| `static` | 13 | 3 min 29 s | 13 min 55 s |
| `build` | 7 | 1 min 53 s | 14 min 2 s |
| `scan` | 7 | 4 min 13 s | 9 min 21 s |

**El DAG reduce la duración de 36 min 26 s a 9 min 35 s: un 74 % menos, 3,8 veces más rápido.**

## Lectura

- La suma de las duraciones de los jobs es mayor en el DAG (3423 s contra 2186 s): los jobs que corren a la vez comparten el runner, el daemon Docker y la red, y cada uno tarda más. Por ejemplo, el `scan-images` más lento tardó 251 s en el DAG y 152 s en la serie, porque los 7 descargan la DB de Trivy al mismo tiempo. Aun así, el tiempo de espera del equipo baja a la cuarta parte.
- Durante la corrida en serie corrieron otros dos pipelines del proyecto: 16967 (MR !64, 11:24 a 11:33) y 16969 (`develop`, 11:33 a 11:50). Compartieron runners con la serie, así que algunos jobs pudieron tardar algo más. La corrida del DAG no tuvo otros pipelines en paralelo.
- **Primer intento descartado:** el pipeline 16963 (`bfce1287`) terminó en rojo por un timeout de Trivy en `scan-images [api-facturas]` (bitácora §42) y corrió a la vez que el pipeline 16964 del MR !63, abierto desde la rama de prueba, con lo que se duplicó la carga. Se corrigió el timeout (MR !64), se cerró el MR !63 sin mergear y se repitió la corrida en el pipeline 16974.

# Registro Oficial de Línea Base — Imágenes de la Parte 1 (C-30, C-36)

> [!IMPORTANT]
> **Propósito:** Este documento registra los digests inmutables (`sha256:...`) de las 7 imágenes construidas en la **Parte 1** del Trabajo Práctico (Grupo 16 — FinTech Nova), publicadas en Docker Hub bajo la cuenta `fededlv` con el tag inmutable `:parte1`.
> 
> Esta línea base garantiza que la medición oficial **"Antes vs. Después"** de la **Fase 5** compare exactamente el estado de seguridad de la Parte 1 frente al de la Parte 2, escaneando ambos conjuntos **el mismo día, con la misma versión de Trivy y la misma base de vulnerabilidades**, sin riesgo de que un posterior `promote-images` sobreescriba los binarios originales.

---

## Tabla de Digests Oficiales de la Parte 1

* **Namespace de Docker Hub:** `docker.io/fededlv`
* **Tag Inmutable:** `:parte1`
* **Fecha de Resguardo y Push:** 2026-11-06 (construidas originalmente el 2026-10-09)

| Microservicio / Componente | Tag Inmutable Publicado | Imagen ID Local | Digest Inmutable Oficial (`RepoDigest`) |
|---|---|---|---|
| **web** | `docker.io/fededlv/web:parte1` | `e7a0cb1f4969` | `sha256:0a83447897e4d785b6d92b0634a217b2b9a2c04980254ad4966de98d90ae9fdc` |
| **db** | `docker.io/fededlv/db:parte1` | `89e4f4103f56` | `sha256:913a572207c2d7c49ef230dab97ba701177e9daf8a7060deabb49f3e59ef44b4` |
| **api-clientes** | `docker.io/fededlv/api-clientes:parte1` | `c48d9560346f` | `sha256:df0dfa6382a1f6f0a4436a4b449d2f0dcd3a892ddbfb3c91842b460a491f438f` |
| **api-pagos** | `docker.io/fededlv/api-pagos:parte1` | `0356f39777c4` | `sha256:a485a763a60fc7903780a3ee09e0ce14e0a7c7c20704e56a209eeb98154ce2fd` |
| **api-facturas** | `docker.io/fededlv/api-facturas:parte1` | `869f035c33f6` | `sha256:5b4191470d0027096c5b8236992840381c28abc17d5472c356e448f82576b36a` |
| **api-transacciones** | `docker.io/fededlv/api-transacciones:parte1` | `99b4e4aaba84` | `sha256:163b8bfb3216ce90cb8ad8c9343d91e873a98feb923836d9dffe7b9830a25844` |
| **api-tarjetas** | `docker.io/fededlv/api-tarjetas:parte1` | `ace674b684ae` | `sha256:ef20d0d0e0bcbb893ea78b11d4dfea86fc9ffea2638c4e02aee4bd8abbce96a7` |

---

## Verificación de Integridad

Para verificar que las imágenes en Docker Hub corresponden exactamente a estos digests, se puede ejecutar:

```bash
docker pull docker.io/fededlv/<servicio>:parte1
docker inspect --format '{{index .RepoDigests 0}}' docker.io/fededlv/<servicio>:parte1
```

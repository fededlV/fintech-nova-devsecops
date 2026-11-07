# Registro Oficial de Línea Base — Imágenes de la Parte 1 (C-30, C-36)

> [!IMPORTANT]
> **Propósito:** Este documento registra los digests (`sha256:...`) de las imágenes de la **Parte 1** del Trabajo Práctico (Grupo 16 — FinTech Nova) y la política de tags que separa esa etapa de la Parte 2.
>
> La medición **"Antes vs. Después"** de la **Fase 5** escanea las imágenes `:parte1` contra las de la Parte 2 **el mismo día, con la misma versión de Trivy y la misma base de vulnerabilidades**.

---

## Política de Tags (decisión del equipo, 2026-11-07)

1. **La primera etapa no se modifica.** No se mueven, sobrescriben ni eliminan los tags existentes de la Parte 1, en ninguna de las cuentas listadas en este documento.
2. **Las imágenes de la Parte 2 se publican en `docker.io/fededlv/<servicio>`**, únicamente con los tags `:$CI_COMMIT_SHORT_SHA` y, en tags `v*`, `:$CI_COMMIT_TAG`. No se publica `:latest`.
3. **Los tags `:parte1` se conservan como línea base "Antes"** de la medición de la Fase 5.

---

## Tabla de Digests de la Línea Base

* **Namespace de Docker Hub:** `docker.io/fededlv`
* **Tag:** `:parte1`
* **Fecha de Resguardo y Push:** 2026-11-06 (construidas originalmente el 2026-10-09)
* **Última comprobación contra Docker Hub:** 2026-11-07 (los 7 digests coinciden)

| Microservicio / Componente | Tag Publicado | Imagen ID Local | Digest (`sha256`) |
|---|---|---|---|
| **web** | `docker.io/fededlv/web:parte1` | `e7a0cb1f4969` | `sha256:0a83447897e4d785b6d92b0634a217b2b9a2c04980254ad4966de98d90ae9fdc` |
| **db** | `docker.io/fededlv/db:parte1` | `89e4f4103f56` | `sha256:913a572207c2d7c49ef230dab97ba701177e9daf8a7060deabb49f3e59ef44b4` |
| **api-clientes** | `docker.io/fededlv/api-clientes:parte1` | `c48d9560346f` | `sha256:df0dfa6382a1f6f0a4436a4b449d2f0dcd3a892ddbfb3c91842b460a491f438f` |
| **api-pagos** | `docker.io/fededlv/api-pagos:parte1` | `0356f39777c4` | `sha256:a485a763a60fc7903780a3ee09e0ce14e0a7c7c20704e56a209eeb98154ce2fd` |
| **api-facturas** | `docker.io/fededlv/api-facturas:parte1` | `869f035c33f6` | `sha256:dfbdb6ecada735c9826cd6f4dcdf2c65cd854554e5eac0a292affbca3b8b231a` |
| **api-transacciones** | `docker.io/fededlv/api-transacciones:parte1` | `99b4e4aaba84` | `sha256:163b8bfb3216ce90cb8ad8c9343d91e873a98feb923836d9dffe7b9830a25844` |
| **api-tarjetas** | `docker.io/fededlv/api-tarjetas:parte1` | `ace674b684ae` | `sha256:ef20d0d0e0bcbb893ea78b11d4dfea86fc9ffea2638c4e02aee4bd8abbce96a7` |

> **Corrección del 2026-11-07:** el digest de `api-facturas` estaba registrado como `sha256:5b41…`, valor que no existe en Docker Hub. Se reemplazó por el que publica el tag `:parte1`.

---

## Imágenes Efectivamente Entregadas en la Parte 1

Estas son las imágenes referenciadas por `docker-compose.yml` y `AWS_EC2.md` en la entrega de la Parte 1. Se conservan sin cambios. Digests consultados en Docker Hub el 2026-11-06.

| Microservicio / Componente | Imagen Entregada | Digest (`sha256`) |
|---|---|---|
| **web** | `maxiescgit/web:1.0.1` | `sha256:f01dc5a2c172d69b61a6433a1eece653c118116adfcf1c77030e73162a6ceab2` |
| **db** | `franlopezmora/db:1.0.0` | `sha256:715a7cf423757d79ca7481ea0e1e60735ed813224b10deddc29d1e721e8f1d55` |
| **api-clientes** | `fededlv/api-clientes:1.0.0` | Tag no visible en Docker Hub al 2026-11-07 |
| **api-pagos** | `fededlv/api-pagos:1.0.0` | Tag no visible en Docker Hub al 2026-11-07 |
| **api-facturas** | `maxiescgit/api-facturas:1.0.0` | `sha256:c89a7fbedf677a2b763904d1a20f1e604ad4b69d1d9e6a2b75f7f23049ed8475` |
| **api-transacciones** | `maxiescgit/api-transacciones:1.0.1` | `sha256:db7fcafee943743ffcd41ed027356ecdacd34d220a95584c665935ee6410ae56` |
| **api-tarjetas** | `franlopezmora/api-tarjetas:1.0.0` | `sha256:9ee6b78322be4020a7fd8c813709670b9db900ab8c42c73d175c176eba8e5ed1` |

### Limitación de la Medición (a declarar en `SEGURIDAD.md`)

Las imágenes `:parte1` se construyeron el 2026-10-09 en la cuenta `fededlv`. **No son las mismas imágenes desplegadas en la entrega de la Parte 1:** en los 5 servicios comparables el digest difiere y, en `web`, la línea base proviene de `1.0.0` mientras que se entregó `1.0.1`. La comparación "Antes vs. Después" debe presentarse como una medición contra esta línea base, no contra los binarios exactos de la entrega.

---

## Verificación de Integridad

Un tag de Docker Hub puede moverse; la referencia inmutable es el digest. Para verificar que el tag `:parte1` sigue apuntando al digest registrado:

```bash
curl -s "https://hub.docker.com/v2/repositories/fededlv/<servicio>/tags/parte1" | jq -r .digest
```

No se debe usar `{{index .RepoDigests 0}}`: una imagen local puede tener varios `RepoDigests`, y el primero no corresponde necesariamente al tag consultado. Esa fue la causa probable del error en el digest de `api-facturas`.

# Evidencia M-01 — SBOM CycloneDX por Imagen

- **Commit de implementación:** `f91b1bc` (`feat(ci): generate CycloneDX SBOM per image in scan-images (M-01)`), MR !72.
- **Pipeline del MR:** `17094` (`refs/merge-requests/72/head`) — `success`.
- **Pipeline de `develop` (merge `281645a8`):** `17113` — `success`.
- **Fecha de verificación:** 2026-11-17.
- **Criterios:** [`docs/MEJORAS.md`](../../../MEJORAS.md) §2.3.

## M-01.1 — 7 jobs `scan-images` en verde con su SBOM

| Servicio | Job (`17113`) | Estado | Artifact |
|---|---|---|---|
| `web` | `115426` | `success` | `reports/sbom-web.cdx.json` |
| `db` | `115427` | `success` | `reports/sbom-db.cdx.json` |
| `api-clientes` | `115428` | `success` | `reports/sbom-api-clientes.cdx.json` |
| `api-pagos` | `115429` | `success` | `reports/sbom-api-pagos.cdx.json` |
| `api-facturas` | `115430` | `success` | `reports/sbom-api-facturas.cdx.json` |
| `api-transacciones` | `115431` | `success` | `reports/sbom-api-transacciones.cdx.json` |
| `api-tarjetas` | `115432` | `success` | `reports/sbom-api-tarjetas.cdx.json` |

Cada log muestra `INFO: SBOM written to reports/sbom-<svc>.cdx.json` (comprobación mínima del job superada).

## M-01.2 y M-01.3 — Contenido de los SBOM

Artifacts descargados con `glab api projects/24777/jobs/<id>/artifacts` y verificados en local:

```sh
jq -r '[.bomFormat, .specVersion, (.components|length),
  ([.components[].purl // "" | select(startswith("pkg:maven/"))] | length),
  ([.components[].purl // "" | select(startswith("pkg:rpm/"))] | length),
  (.vulnerabilities // [] | length)] | @tsv' reports/sbom-<svc>.cdx.json
```

| Servicio | `bomFormat` | `specVersion` | `components` | `pkg:maven/` | `pkg:rpm/` | `vulnerabilities` |
|---|---|---|---|---|---|---|
| `web` | `CycloneDX` | `1.7` | 73 | 0 | 0 | 0 |
| `db` | `CycloneDX` | `1.7` | 233 | 0 | **232** | 0 |
| `api-clientes` | `CycloneDX` | `1.7` | 100 | 0 | 0 | 0 |
| `api-pagos` | `CycloneDX` | `1.7` | 101 | 0 | 0 | 0 |
| `api-facturas` | `CycloneDX` | `1.7` | 141 | **67** | 0 | 0 |
| `api-transacciones` | `CycloneDX` | `1.7` | 23 | 0 | 0 | 0 |
| `api-tarjetas` | `CycloneDX` | `1.7` | 105 | 0 | 0 | 0 |

- **M-01.2:** los 7 son JSON válidos, `bomFormat = "CycloneDX"` y `components` no vacío. Cumplido.
- **M-01.3:** `api-facturas` incluye 67 componentes `pkg:maven/` y `db` incluye 232 `pkg:rpm/`. Cumplido.
- Como se previó en M0.1, el SBOM es solo inventario (`vulnerabilities` vacío); las vulnerabilidades siguen en `reports/trivy-image-<svc>.json`.

## M-01.4 — Duración de `scan-images`

| Servicio | Base `16993` (s) | `17113` (s) | Diferencia (s) |
|---|---|---|---|
| `web` | 332.50 | 193.48 | −139.02 |
| `db` | 300.56 | 203.33 | −97.23 |
| `api-clientes` | 335.84 | 192.76 | −143.08 |
| `api-pagos` | 337.27 | 190.86 | −146.41 |
| `api-facturas` | 378.27 | 276.95 | −101.32 |
| `api-transacciones` | 334.67 | 189.21 | −145.46 |
| `api-tarjetas` | 334.84 | 191.75 | −143.09 |

Ningún servicio aumenta; el límite era `+60 s`. Cumplido. La baja absoluta se atribuye a la carga del runner compartido y de las descargas de la base de Trivy en ese momento, no a M-01; el costo propio del paso SBOM medido en M0.1 fue de `2.25 s` a `7.42 s` por servicio.

## M-01.5 — El gate no cambia

El diff de `f91b1bc` sobre `.gitlab-ci.yml` es solo aditivo (`+12` líneas, `0` eliminadas): inserta el paso SBOM entre `trivy convert` y el gate. El comando del gate (`--severity CRITICAL,HIGH --ignore-unfixed --ignorefile .trivyignore.yaml --exit-code 1 "$IMAGE"`) queda textualmente igual que en el control en rojo de la tarea 5.3.

Ante una imagen con vulnerabilidades, el paso SBOM termina en `0` (solo inventario, no evalúa severidades) y la ejecución llega al gate, que sale con `1` como antes. Si el paso SBOM fallara, el job también falla, por lo que el bloqueo nunca se debilita. Cumplido por análisis del diff; no se repitió el control en rojo en vivo.

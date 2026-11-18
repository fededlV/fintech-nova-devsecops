# Sprint Demo ante el CTO — FinTech Nova (Grupo 16)

Material de apoyo para los 10 minutos de la demo. Duración objetivo: **8 min 30 s**, con 1 min 30 s de margen. Estructura y reglas en [`docs/ESPECIFICACION.md`](../ESPECIFICACION.md) Parte VI.2: se habla de valor, riesgo e impacto, sin comandos ni teoría.

**Slides de la presentación:** [Figma Slides](https://www.figma.com/slides/KW7YbHJJaB29RqF3P1qE9x).

| Bloque | Tema | Tiempo | Pantalla |
|---|---|---|---|
| 1 | Qué cambió para el negocio | `0:00 – 2:10` | Diagrama de promoción (abajo) |
| 2 | Seguridad dentro del circuito | `2:10 – 4:25` | Pipeline en GitLab + tabla Antes/Después |
| 3 | Disponibilidad y el error del sprint | `4:25 – 6:35` | Environments de GitLab + aplicación en vivo |
| 4 | Circuito completo y cierre | `6:35 – 8:30` | Último pipeline completo + `verify-production` en vivo |

---

## Bloque 1 — Qué cambió para el negocio (2 min 10 s)

**Mensaje:** antes, publicar una versión dependía de la computadora y la memoria de una persona. Hoy, cada cambio recorre el mismo circuito automático, y a producción llega exactamente la imagen que se probó.

```mermaid
flowchart LR
    DEV(["Cambio de código"]) --> CTRL["Controles automáticos<br>secretos · código · dependencias<br>configuración"]
    CTRL --> BUILD["Se construye<br>una sola vez"]
    BUILD --> SCAN["Escaneo de<br>vulnerabilidades"]
    SCAN --> STG["Staging<br>prueba real del stack"]
    STG --> DAST["Prueba de seguridad<br>sobre la app desplegada"]
    DAST --> PROMO["Publicación de la<br>misma imagen"]
    PROMO --> PROD["Producción<br>AWS"]
```

- **De manual a automático:** el `deploy.sh` de la Parte 1 construía 7 imágenes en la máquina de un integrante y las subía sin validar nada. Ahora el circuito corre solo en cada cambio, y si una etapa falla, lo que sigue no se ejecuta.
- **Una imagen, un recorrido:** la imagen que se publica en producción es la misma que pasó el escaneo y la prueba en Staging. No se reconstruye en el camino.
- **Deudas de la Parte 1 saldadas:**
  - Los 7 servicios corren sin privilegios de administrador.
  - Los 7 tienen controles de salud.
  - Las credenciales ya no viajan en archivos locales: viven en GitLab, separadas por entorno.

---

## Bloque 2 — Seguridad dentro del circuito (2 min 15 s)

**Mensaje:** la seguridad no es una revisión al final, es una condición para avanzar. Si un control falla, la versión no se publica.

**Qué se controla, en una frase cada uno:**

- **Secretos:** se revisa el historial completo, no solo el código actual, para que ninguna contraseña quede en el repositorio.
- **Código propio:** análisis estático de las 6 tecnologías del stack.
- **Dependencias y configuración:** librerías con vulnerabilidades conocidas y configuraciones inseguras de contenedores.
- **Imágenes:** escaneo de vulnerabilidades antes de publicar. Bloquea lo que tiene parche disponible.
- **Inventario de componentes (mejora del sprint):** cada imagen sale con su lista completa de componentes. Ante una vulnerabilidad nueva, se sabe en minutos qué servicios la contienen.
- **Prueba sobre la aplicación desplegada (mejora del sprint):** después de Staging, una herramienta revisa las respuestas reales de la aplicación. Si faltan protecciones del navegador, la versión no pasa a producción.

**Dato del equipo — antes y después de actualizar las imágenes** (medido el 2026-11-16, misma herramienta y misma base de datos de vulnerabilidades):

| Indicador (7 imágenes) | Parte 1 | Parte 2 |
|---|---:|---:|
| Vulnerabilidades críticas | 28 | **0** |
| Críticas y altas con parche disponible | 339 | **14** |
| Total de hallazgos | 2116 | **656** |

Las 14 restantes están en un mismo componente de la imagen de la base de datos. El fabricante ya publicó el arreglo, pero todavía no llegó al repositorio del que se actualiza esa imagen. Tienen una excepción que vence el 27 de noviembre: si para entonces no se resolvieron, el circuito vuelve a bloquear solo. Las vulnerabilidades sin parche se compensan con aislamiento de red, usuarios sin privilegios y límites de recursos.

**El circuito bloqueando de verdad:**

- Configuración insegura detectada por dos controles independientes: [pipeline 16984](../../capturas/parte2/pipeline-16984-security-gate-block.png).
- Aplicación desplegada sin una protección del navegador: [pipeline 17286](../../capturas/parte2/pipeline-17286-dast-gate-block.png). La prueba falla y la publicación queda en espera.

---

## Bloque 3 — Disponibilidad y el error del sprint (2 min 10 s)

**Mensaje:** sabemos cuánto cuesta una caída, qué la reduce hoy y qué falta para eliminarla.

**Costo de 1 hora de caída (supuesto de negocio, no un dato medido):**

- 3.000 operaciones por hora, ticket promedio de USD 50 y comisión del 1,5 %.
- **Resultado:** unos **USD 2.250** de comisiones perdidas por hora.
- A eso se suma lo que no se mide en dólares: el cliente que no puede pagar se va a la competencia.

**Qué lo reduce hoy:**

- **Prevención:** una versión rota no llega a producción, porque primero tiene que funcionar en Staging.
- **Contención:** cada servicio tiene límites de memoria y CPU y se reinicia solo. Un pico en Facturas no tumba Pagos.
- **Degradación elegante:** si fallan los proveedores externos de cotización o geolocalización, la operación igual se registra.
- **Vuelta atrás:** desde GitLab se vuelve a la versión anterior con un clic. **Medido: unos 2 minutos** (114 s, en la prueba del 2026-11-16).

**Qué falta para alta disponibilidad real:**

- Hoy hay un único servidor y una única base de datos. Faltan al menos dos servidores en zonas distintas detrás de un balanceador y una base de datos administrada con réplica.
- Faltan backups automáticos fuera del servidor.
- Falta un despliegue sin corte: hoy hay unos segundos de reconexión.

**El error del sprint (45 s): "el circuito se puso en rojo sin que nadie tocara el código".**

- Un commit que ayer pasaba apareció bloqueado hoy. No cambió el código: se publicó una vulnerabilidad nueva, con parche, en un componente de la imagen de la base de datos. Pasó dos veces durante el sprint.
- **Lectura de negocio:** el control funcionó como debe. Sin él, esa imagen habría llegado a producción con una vulnerabilidad conocida y ya corregible.
- **Qué hicimos:** un procedimiento escrito para estos casos. Se identifica el componente en el reporte, se reconstruye la imagen con el parche y se verifica. Solo si el parche no existe se registra una excepción con vencimiento.

---

## Bloque 4 — Circuito completo y cierre (1 min 55 s)

**Mensaje:** el circuito está funcionando y deja evidencia de cada paso.

- **Ejecución completa ya terminada:** el último pipeline de `main` con despliegue en producción. Se muestran las etapas en verde y los reportes descargables: vulnerabilidades, inventario de componentes y prueba de seguridad.
- **En vivo:** solo se relanza la verificación de producción (unos segundos). Comprueba los 6 módulos por HTTPS y que el puerto inseguro 80 esté cerrado.
- **Próximo paso — firma de imágenes:** hoy confiamos en que la imagen que se despliega es la que publicamos. El siguiente paso es comprobarlo criptográficamente: cada imagen se firma al publicarla, y producción se niega a desplegar una imagen sin firma válida. El diseño ya está aprobado ([`ADR-008`](../adr/ADR-008.md)) y se implementa después de la entrega para no tocar el circuito antes de la defensa.

```mermaid
flowchart LR
    PROMO["Publicación<br>(Docker Hub)"] -->|"se firma con la<br>clave del equipo"| HUB[("Imagen + firma")]
    HUB -->|"antes de conectarse<br>al servidor"| CHECK{"¿Firma válida?"}
    CHECK -->|"sí"| PROD["Despliegue en<br>producción"]
    CHECK -->|"no"| STOP["Se cancela.<br>Producción no se toca"]
```

- **Riesgos ya identificados del próximo paso** (`R-01` a `R-04` en `ADR-008`):
  - volver atrás a una versión anterior a la firma, que no tiene firma;
  - una ventana entre comprobar la firma y descargar la imagen;
  - las etiquetas técnicas que la firma agrega en Docker Hub;
  - firmas duplicadas si se reintenta una publicación.
- **Cierre (20 s):** cada cambio pasa por los mismos controles, llega a producción la misma imagen que se probó y, si algo sale mal, volvemos atrás en unos 2 minutos.

---

## Plan B (si AWS no responde el día de la demo)

1. No se intenta levantar AWS en vivo.
2. Se muestra Staging (`docker-alumnos01`) funcionando en la red del laboratorio.
3. Se muestra el último pipeline completo en GitLab y las capturas de una misma sesión de AWS que ya están en el [`README.md`](../../README.md) (Tarea 5.4).

## Fuentes de los datos

| Dato | Fuente |
|---|---|
| Antes/Después de vulnerabilidades | [`docs/evidencia/fase5-antes-despues/`](../evidencia/fase5-antes-despues/README.md) |
| Paralelismo (36 min 26 s → 9 min 35 s, si lo preguntan) | [`docs/evidencia/fase5-dag-vs-serie/`](../evidencia/fase5-dag-vs-serie/README.md) |
| Rollback en 114 s | Job `112706`, [`docs/evidencia/fase0-bitacora.md`](../evidencia/fase0-bitacora.md) §41 |
| Bloqueo por configuración insegura | Pipeline `16984`, `SEGURIDAD.md` §4.3 |
| Inventario de componentes (M-01) | [`docs/evidencia/mejoras/m01-sbom/`](../evidencia/mejoras/m01-sbom/README.md) |
| Prueba sobre la app desplegada (M-02) | [`docs/evidencia/mejoras/m02-dast/`](../evidencia/mejoras/m02-dast/README.md) |
| Pipeline en rojo sin cambios de código | `SEGURIDAD.md` §5.3 |
| Firma de imágenes (M-03) | [`docs/adr/ADR-008.md`](../adr/ADR-008.md) |

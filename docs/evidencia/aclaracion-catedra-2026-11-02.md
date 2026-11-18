# Aclaración de la Cátedra sobre las Opciones de Despliegue (2026-11-02)

- **Emisor:** profesora a cargo del Trabajo Práctico.
- **Fecha del mensaje:** 2026-11-02.
- **Alcance:** Parte 2 del TP, puntos 1 y 4 del enunciado ([`Enunciado-TP-Parte-2.md`](../enunciado/Enunciado-TP-Parte-2.md)).
- **Guía mencionada:** el `.gitlab-ci.yml` enlazado en el mensaje se conserva como [`gitlab-ci-ejemplo.yml`](../historico/gitlab-ci-ejemplo.yml).

## Mensaje textual

> Buenas buenas, chicos una aclaración de la parte 2 de la consigna, tienen dos opciones de deploy:
> 1. pueden hacerlo en una ec2. Consideren que los push de las imagenes debe ser a docker hub y crear el job para que puedan interactuar con la ec2 por ssh.
> 2. pueden hacerlo en el servidor del laboratorio, lac conexion entre los jobs, registry privado (registry-alumnos.labsis.frc.utn.edu.ar:8443) el servidor ya estan configuradas. dejo el nombre del servidor: docker-alumnos01 (solo acceso desde las máquinas del laboratorio por ahora y es una VM compartida). GUIA: https://labsys.frc.utn.edu.ar/gitlab/desarrollo-y-operaciones-devops/clases-2025/repos-guia/clase-13-analisis-de-codigo-y-seguridad-en-cicd/-/blob/main/.gitlab-ci.yml?ref_type=heads
>
> Ambos casos van a ser tomados validos, el objetivo es que el circuito sea: Evento para deploy (push o tag) -> jobs SAST, linters, etc -> job de build -> job de deploy -> live check desde el cicd (si el deploy fue exitoso o no, puede ser con curl).

## Efecto sobre la documentación del proyecto

1. **Registry:** el enunciado pide publicar en el Container Registry de GitLab y no en Docker Hub. Este mensaje habilita Docker Hub para el despliegue en EC2, y es la fuente de esa decisión en [`ADR-001`](../adr/ADR-001.md) y [`ADR-002`](../adr/ADR-002.md).
2. **Opciones de despliegue:** cualquiera de las dos es válida por sí sola. Usar ambas (`staging` y `production`) es una decisión del Grupo 16, no un requisito de la cátedra.
3. **Circuito:** el mensaje define el orden `Evento → SAST, linters → build → deploy → live check`.
4. **Acceso a `docker-alumnos01`:** solo es posible desde las máquinas del laboratorio, según la fecha del mensaje.

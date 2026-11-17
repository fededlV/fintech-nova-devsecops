# CLAUDE.md — FinTech Nova CI/CD & DevSecOps (Group 16)

## 1. Project Overview

FinTech Nova is a polyglot microservices banking platform for the UTN FRC DevOps 2026 coursework (Group 16, 4 members — `web2` is excluded).
Part 2 automates the full delivery lifecycle (`Event → Static Controls → Build → Scan → Deploy → Live Check`) through a GitLab CI/CD pipeline targeting two environments: **Staging** (`docker-alumnos01` lab VM via the shared external lab registry `$CI_REGISTRY`) and **Production** (AWS Academy Sandbox EC2 via Docker Hub `docker.io/fededlv`).

### The 7 Services
- `web`: Frontend SPA (Vite/JS) + NGINX TLS reverse proxy (sole entry point on `:443`).
- `db`: Shared MariaDB instance hosting the 5 logical databases (`init-scripts/`).
- `api-clientes`: Python / Flask (`db_clientes`).
- `api-pagos`: Node.js / Express (`db_pagos`).
- `api-facturas`: Java / Spring Boot / Maven (`db_facturas`).
- `api-transacciones`: Go (`db_transacciones`).
- `api-tarjetas`: .NET / C# Minimal API (`db_tarjetas`).

---

## 2. Non-Negotiable Rules

1. **No Soft Failures on Gates:** Never set `allow_failure: true` on any quality, linting, security, build, deployment, or verification job.
2. **No Credential Leaks in Logs:** Never enable `CI_DEBUG_TRACE: "true"` and never run `set -x` in script blocks that handle credentials, tokens, or SSH keys.
3. **Secure Registry Login:** Always authenticate with `docker login` using `--password-stdin` (never `-p`), and always run `docker logout` immediately after registry operations. Logout must also run when a previous step fails. On `docker-alumnos01`, use a job-scoped `DOCKER_CONFIG` and remove it in `after_script`.
4. **Zero Secrets in Repo or Images:** Never commit `.env` files, private keys, or tokens to Git; never pass secrets via `--build-arg`; never bake credentials or TLS private keys into Docker image layers.
5. **Image Naming Scheme (`C-32`, `C-33`):**
   - **Lab Candidate / Staging Registry (`$CI_REGISTRY`):** Flat naming with mandatory group suffix: `$CI_REGISTRY/<service>-$ALUMNO:$CI_COMMIT_SHORT_SHA` (where `ALUMNO: grupo16`). Every job building, scanning, deploying, or promoting images must start with fail-fast guards: `: "${CI_REGISTRY:?CI_REGISTRY no definido}"` and `: "${ALUMNO:?ALUMNO no definido}"`.
   - **Production Release Registry (Docker Hub):** `docker.io/fededlv/<service>:$CI_COMMIT_SHORT_SHA` (no `-grupo16` suffix).
   - **Docker Compose Image Reference:** `${REGISTRY_BASE:-docker.io/fededlv}/<service>${IMAGE_SUFFIX:-}:${IMAGE_TAG:?IMAGE_TAG no definido}`.
6. **Never Use `CI_REGISTRY_IMAGE`:** The lab uses an external shared registry (`registry-alumnos.labsis.frc.utn.edu.ar:8443`), not GitLab's integrated project registry. `CI_REGISTRY_IMAGE` is undefined and strictly forbidden.
7. **Never Publish or Deploy `:latest` (`C-24`, `C-36`):** Do not push `:latest` in `promote-images` (publish only `:$CI_COMMIT_SHORT_SHA`, plus `:$CI_COMMIT_TAG` on `v*` tags) and never use `:latest` as a fallback in `docker-compose.yml`. Never overwrite an existing `:$CI_COMMIT_SHORT_SHA` image: one SHA maps to one image.
8. **Pinned Versions from Phase 0 Table (`C-35`):** Pin all runtime base images and CI security/lint tool images exclusively to the verified, actively supported versions recorded in the Phase 0 verification table (`docs/ESPECIFICACION.md` §1.4 / §5.1).
9. **Per-Service Build Context & Shared Daemon Hygiene (`C-03`, `C-06`, `C-28`):** Build every service with its own directory as context (`docker build -f <service>/Dockerfile <service>/`), include `LABEL com.fintechnova.grupo=grupo16` in all 7 Dockerfiles, and remove local tags (`docker rmi`) in `after_script` on shared lab runners.

---

## 3. Working Methodology

- **One Task at a Time:** Work on a single task from `docs/PLAN.md` at a time, on a dedicated branch, using small, atomic commits.
- **Evidence-Based Completion:** Never mark a task as completed (`[x]`) in `docs/PLAN.md` until its explicit verification criterion has been executed and confirmed.
- **Sync Spec with Reality:** If empirical behavior in the lab or AWS contradicts the documentation, **stop immediately**, report the finding to the user, and update `docs/ESPECIFICACION.md` in the **exact same commit** as the implementation change.
- **Strict Phase Ordering (`C-37`):** Do **not** advance to Phase 4 (Docker Hub promotion and AWS EC2 deployment) until Phase 3 (`deploy-staging` and `verify-staging` on `docker-alumnos01`) is 100% green and the Phase 0 outbound SSH (port 22) decision gate is resolved.

---

## 4. Agent Boundaries (What Claude Code Cannot Do)

Claude Code **cannot** perform the following actions and must stop and ask a team member (`[YO]` / `[CC→YO]`) to execute or confirm them:
- Create or rotate Personal Access Tokens (PAT) in Docker Hub (`fededlV`) or Project/Personal Access Tokens in GitLab.
- Configure CI/CD variables, environment scopes, or protected branches/tags in the GitLab LabSys UI.
- Operate the AWS Academy Sandbox console (starting lab sessions, launching EC2 instances, configuring Security Groups, downloading `vockey.pem`).
- Consult course professors or make unilateral decisions on items marked `[VERIFICAR]`, `[CONFIRMAR CONTRA ENUNCIADO]`, or listed under `## Preguntas abiertas` in `docs/ESPECIFICACION.md`.

---

## 5. Documentation Pointers

- **Normative Specification (Minimum Path):** [`docs/ESPECIFICACION.md`](docs/ESPECIFICACION.md)
- **Operational Task Plan & Checklist:** [`docs/PLAN.md`](docs/PLAN.md)
- **Architecture Decision Records:** [`docs/adr/`](docs/adr/) (`ADR-001.md` to `ADR-008.md`)
- **Optional Improvements (Post-Minimum Path):** `docs/MEJORAS.md`
- **Part 1 Baseline Image Digests:** [`docs/evidencia/parte1-digests.md`](docs/evidencia/parte1-digests.md)
- **Archived v2.3 Source Documents:** [`docs/historico/`](docs/historico/)

---

## 6. Local Verification Commands (Strictly from v2.3 Sources)

Run only the verification commands defined in the specification for each component:
- **`web`:** `npm run build` / ESLint (inside `web/`)
- **`api-clientes`:** `flake8` (inside `api-clientes/`)
- **`api-pagos`:** `node --check` / ESLint (inside `api-pagos/`)
- **`api-facturas`:** `mvn -B test-compile` / `mvn verify` (inside `api-facturas/`)
- **`api-transacciones`:** `gofmt -l .` and `go vet ./...` (inside `api-transacciones/`)
- **`api-tarjetas`:** `dotnet format --verify-no-changes` and `dotnet build -warnaserror` (inside `api-tarjetas/`)
- **YAML & Compose Policy:** `yamllint` and `./scripts/validate-compose-policy.sh`
- **Container Builds (all 7 services):** `docker build -f <service>/Dockerfile <service>/`

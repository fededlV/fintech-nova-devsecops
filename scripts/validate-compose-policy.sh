#!/bin/sh
# Validate docker-compose.yml against the project policy
# (docs/ESPECIFICACION.md Part IV.1, row 6). `trivy config` does not analyze
# Compose files, so these rules are checked here:
#
#   - only `web` publishes ports, and only "${WEB_HTTPS_PORT:-443}:443"
#   - port 80 never appears in `ports` or `expose`
#   - every image follows the parameterized scheme, with no default tag
#   - no `privileged: true` and no `network_mode: host`
#   - every service has `restart: always`, a healthcheck and CPU/memory limits
#
# The file is read as raw YAML, without variable interpolation, because the
# policy applies to the template strings themselves.
#
# Usage: validate-compose-policy.sh [compose-file]   (default: docker-compose.yml)
# Exit:  0 compliant, 1 policy violations, 2 unusable input.
# Needs: python3 with PyYAML (both ship in the yamllint CI image).
set -eu

# A second file would be silently skipped, so it is rejected.
if [ "$#" -gt 1 ]; then
  echo "usage: $0 [compose-file]  (one file at most; got $#)" >&2
  exit 2
fi

compose_file="${1:-docker-compose.yml}"

exec python3 - "$compose_file" <<'PY'
import re
import sys

try:
    import yaml
except ImportError:
    sys.exit("validate-compose-policy: PyYAML is required")

PUBLISHED_SERVICE = "web"
PUBLISHED_PORTS = ["${WEB_HTTPS_PORT:-443}:443"]
IMAGE_SCHEME = (
    "${{REGISTRY_BASE:-docker.io/fededlv}}/{service}${{IMAGE_SUFFIX:-}}"
    ":${{IMAGE_TAG:?IMAGE_TAG no definido}}"
)
FORBIDDEN_PORT = "80"


def unusable(message):
    print(f"validate-compose-policy: {message}", file=sys.stderr)
    sys.exit(2)


def port_numbers(entry):
    """Port numbers named by a `ports` or `expose` entry, as strings."""
    if isinstance(entry, dict):
        return [str(entry[k]) for k in ("target", "published") if k in entry]
    # "${VAR:-443}:443/tcp" -> "443:443"; then split host:container and ranges.
    text = re.sub(r"\$\{[^}:]+:?[-?]([^}]*)\}", r"\1", str(entry))
    return re.findall(r"\d+", text.split("/")[0])


def check_service(name, service):
    problems = []

    expected_image = IMAGE_SCHEME.format(service=name)
    if service.get("image") != expected_image:
        problems.append(f"image must be exactly {expected_image}")

    ports = service.get("ports")
    if name == PUBLISHED_SERVICE:
        if ports != PUBLISHED_PORTS:
            problems.append(f"ports must be exactly {PUBLISHED_PORTS}")
    elif ports is not None:
        problems.append(f"ports must not be published (only {PUBLISHED_SERVICE} may)")

    for key in ("ports", "expose"):
        for entry in service.get(key) or []:
            if FORBIDDEN_PORT in port_numbers(entry):
                problems.append(f"port {FORBIDDEN_PORT} must not appear ({key}: {entry})")

    if service.get("privileged") is True:
        problems.append("privileged: true is forbidden")
    if service.get("network_mode") == "host":
        problems.append("network_mode: host is forbidden")

    if service.get("restart") != "always":
        problems.append("restart must be always")

    healthcheck = service.get("healthcheck")
    if not isinstance(healthcheck, dict) or not healthcheck.get("test"):
        problems.append("healthcheck with a test is missing")
    elif healthcheck.get("disable") is True or healthcheck["test"] in ("NONE", ["NONE"]):
        problems.append("healthcheck must not be disabled")

    limits = ((service.get("deploy") or {}).get("resources") or {}).get("limits")
    if not isinstance(limits, dict):
        problems.append("deploy.resources.limits is missing")
    else:
        for key in ("cpus", "memory"):
            if not limits.get(key):
                problems.append(f"deploy.resources.limits.{key} is missing")

    return problems


def main(path):
    try:
        with open(path, encoding="utf-8") as handle:
            compose = yaml.safe_load(handle)
    except OSError as error:
        unusable(f"cannot read {path}: {error.strerror}")
    except yaml.YAMLError as error:
        unusable(f"{path} is not valid YAML: {error}")

    services = compose.get("services") if isinstance(compose, dict) else None
    if not isinstance(services, dict) or not services:
        unusable(f"{path} declares no services")

    violations = 0
    for name, service in services.items():
        if not isinstance(service, dict):
            unusable(f"{path}: service {name} is not a mapping")
        for problem in check_service(name, service):
            print(f"{name}: {problem}")
            violations += 1

    if violations:
        print(f"validate-compose-policy: {violations} violation(s) in {path}", file=sys.stderr)
        sys.exit(1)
    print(f"validate-compose-policy: {path} complies ({len(services)} services)")


main(sys.argv[1])
PY

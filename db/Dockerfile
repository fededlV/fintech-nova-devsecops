FROM mariadb:11.8.9-ubi9
LABEL com.fintechnova.grupo=grupo16

USER 0

COPY init-scripts/ /docker-entrypoint-initdb.d/

# gosu is only used by the entrypoint to drop from root to mysql. This image
# always starts as mysql, and the bundled gosu (Go 1.24.6) fails the scan gate.
#
# The entrypoint waits a fixed 30 attempts (~48 s) for its temporary init
# server. On the shared staging VM that was not enough: init aborted and the
# restart skipped it, leaving a volume with no databases. Raise the wait to
# 180 attempts and fail the build if the upstream loop ever changes.
#
# The same layer applies every OS security update published after the upstream
# base image was built, so a patched CVE never waits for a new base tag. CI
# passes the build date in SECURITY_PATCH_DATE: a new value invalidates the
# layer cache of the shared daemon, so packages are refreshed once a day.
# The mariadb repo stays disabled here: the server version only changes with a
# deliberate bump of the pinned base tag (C-35), never as a side effect.
ARG SECURITY_PATCH_DATE=unset
RUN microdnf -y upgrade --disablerepo=mariadb \
    && microdnf clean all \
    && sed -i 's/\r$//' /docker-entrypoint-initdb.d/*.sh \
    && chmod +x /docker-entrypoint-initdb.d/*.sh \
    && rm -f /usr/local/bin/gosu \
    && grep -q 'for i in {30\.\.0}; do' /usr/local/bin/docker-entrypoint.sh \
    && sed -i 's/for i in {30\.\.0}; do/for i in {180..0}; do/' /usr/local/bin/docker-entrypoint.sh \
    && grep -q 'for i in {180\.\.0}; do' /usr/local/bin/docker-entrypoint.sh \
    && ! grep -q '{30\.\.0}' /usr/local/bin/docker-entrypoint.sh

USER mysql

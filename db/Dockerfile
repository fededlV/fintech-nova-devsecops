FROM mariadb:11.8.9-ubi9
LABEL com.fintechnova.grupo=grupo16

USER 0

COPY init-scripts/ /docker-entrypoint-initdb.d/

# gosu is only used by the entrypoint to drop from root to mysql. This image
# always starts as mysql, and the bundled gosu (Go 1.24.6) fails the scan gate.
RUN sed -i 's/\r$//' /docker-entrypoint-initdb.d/*.sh \
    && chmod +x /docker-entrypoint-initdb.d/*.sh \
    && rm -f /usr/local/bin/gosu

USER mysql

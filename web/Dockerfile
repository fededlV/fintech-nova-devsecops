FROM node:24-alpine AS build
WORKDIR /app
COPY package*.json ./
RUN npm ci
COPY . .
RUN npm run build

FROM nginx:1.30-alpine
LABEL com.fintechnova.grupo=grupo16
# Apply every OS security update published after the upstream base image was
# built, so a patched CVE never waits for a new base tag. CI passes the build
# date in SECURITY_PATCH_DATE: a new value invalidates the layer cache of the
# shared daemon, so packages are refreshed at least once a day.
ARG SECURITY_PATCH_DATE=unset
RUN apk upgrade --no-cache \
    && apk add --no-cache openssl \
    && sed -i -e '/^user /d' -e 's#^pid .*#pid /tmp/nginx.pid;#' /etc/nginx/nginx.conf \
    && mkdir -p /etc/nginx/ssl \
    && chown -R nginx:nginx /etc/nginx/ssl /var/cache/nginx
COPY --from=build /app/dist /usr/share/nginx/html
COPY nginx/nginx.conf /etc/nginx/conf.d/default.conf
COPY entrypoint.sh /entrypoint.sh
RUN chmod 755 /entrypoint.sh
USER nginx
EXPOSE 443
CMD ["/entrypoint.sh"]

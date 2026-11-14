# 1. Etapa de dependencias: instala solo las dependencias de producción.
FROM node:24-alpine AS deps
WORKDIR /usr/src/app
COPY package*.json ./
RUN npm ci --omit=dev

# 2. Etapa runtime: imagen base oficial, ligera y segura.
FROM node:24-alpine
LABEL com.fintechnova.grupo=grupo16

# 3. Definimos que estamos en el ambiente de producción.
ENV NODE_ENV=production

# Apply every OS security update published after the upstream base image was
# built, so a patched CVE never waits for a new base tag. CI passes the build
# date in SECURITY_PATCH_DATE: a new value invalidates the layer cache of the
# shared daemon, so packages are refreshed at least once a day.
ARG SECURITY_PATCH_DATE=unset

# 4. Quitamos los gestores de paquetes (npm, npx, corepack, yarn): la app no los
#    usa en runtime y el npm incluido en la base trae dependencias vulnerables.
RUN apk upgrade --no-cache \
    && rm -rf /usr/local/lib/node_modules/npm /usr/local/lib/node_modules/corepack \
    /usr/local/bin/npm /usr/local/bin/npx /usr/local/bin/corepack \
    /usr/local/bin/yarn /usr/local/bin/yarnpkg /opt/yarn-*

# 5. Establecemos el directorio de trabajo dentro del contenedor.
WORKDIR /usr/src/app

# 6. Copiamos las dependencias ya instaladas y el código de la aplicación.
COPY --from=deps --chown=node:node /usr/src/app/node_modules ./node_modules
COPY --chown=node:node package.json ./
COPY --chown=node:node src/ ./src/

# 7. Cambiamos al usuario sin privilegios para mejorar la seguridad.
USER node

# 8. Exponemos el puerto en el que escuchará la aplicación por defecto.
EXPOSE 8080

# 9. Levantamos la aplicación directamente con node (sin npm).
CMD ["node", "src/server.js"]

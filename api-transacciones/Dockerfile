# Stage1: compilar
FROM golang:1.27-alpine AS build
WORKDIR /app
COPY go.mod go.sum ./
RUN go mod download
COPY . .
RUN CGO_ENABLED=0 go build -o api-transacciones .

# Stage 2: imagen final minima, sin privilegios
FROM alpine:3.24
LABEL com.fintechnova.grupo=grupo16
# Apply every OS security update published after the upstream base image was
# built, so a patched CVE never waits for a new base tag. CI passes the build
# date in SECURITY_PATCH_DATE: a new value invalidates the layer cache of the
# shared daemon, so packages are refreshed at least once a day.
ARG SECURITY_PATCH_DATE=unset
RUN apk upgrade --no-cache \
    && apk add --no-cache ca-certificates \
    && addgroup -S appgroup \
    && adduser -S appuser -G appgroup
WORKDIR /app
COPY --from=build /app/api-transacciones .
USER appuser
EXPOSE 8080
CMD ["./api-transacciones"]

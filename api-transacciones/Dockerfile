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
RUN apk add --no-cache ca-certificates \
    && addgroup -S appgroup \
    && adduser -S appuser -G appgroup
WORKDIR /app
COPY --from=build /app/api-transacciones .
USER appuser
EXPOSE 8080
CMD ["./api-transacciones"]

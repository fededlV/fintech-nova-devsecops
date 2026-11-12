# Stage 1: compilar con Maven
FROM maven:3.9-eclipse-temurin-21 AS build
WORKDIR /app
COPY pom.xml ./
RUN mvn dependency:resolve
COPY src ./src
RUN mvn package -DskipTests

# Stage 2: imagen final con solo el JRE, sin privilegios
FROM eclipse-temurin:21-jre-alpine
LABEL com.fintechnova.grupo=grupo16
RUN addgroup -S appgroup \
    && adduser -S appuser -G appgroup
WORKDIR /app
COPY --from=build /app/target/api-facturas.jar .
USER appuser
EXPOSE 8080
CMD ["java", "-Xmx256m", "-jar", "api-facturas.jar"]

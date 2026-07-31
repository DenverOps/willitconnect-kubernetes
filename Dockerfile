# syntax=docker/dockerfile:1

# --- Build stage -------------------------------------------------------
# Builds the frontend (webpack) and the Spring Boot jar in one pass via
# the Gradle wrapper, matching the project's documented `./gradlew assemble`
# workflow. The Gradle node plugin downloads its own Node.js toolchain, so
# no separate Node base image is needed here.
FROM eclipse-temurin:25-jdk-noble AS builder

WORKDIR /app

COPY . .

RUN --mount=type=cache,target=/root/.gradle \
    --mount=type=cache,target=/root/.npm \
    ./gradlew assemble --no-daemon

# --- Runtime stage -------------------------------------------------------
FROM eclipse-temurin:25-jre-noble AS runtime

RUN groupadd --system willitconnect && \
    useradd --system --gid willitconnect --no-create-home willitconnect

WORKDIR /app

COPY --from=builder /app/build/libs/willitconnect-*.jar /app/app.jar

USER willitconnect

EXPOSE 8080

# Container health is checked via Kubernetes liveness/readiness probes
# against /actuator/health (see the Helm chart), not a Docker HEALTHCHECK.
ENTRYPOINT ["java", "-XX:+ExitOnOutOfMemoryError", "-jar", "/app/app.jar"]

# Packages the jar the pipeline already built and tested: build once, ship that exact artifact.
#   docker build --build-arg GIT_COMMIT=$(git rev-parse --short HEAD) --build-arg APP_VERSION=1.0.0 -t shipyard-service app
FROM eclipse-temurin:21-jre-alpine

ARG GIT_COMMIT=unknown
ARG APP_VERSION=dev

LABEL org.opencontainers.image.title="shipyard-service" \
      org.opencontainers.image.revision="${GIT_COMMIT}" \
      org.opencontainers.image.version="${APP_VERSION}" \
      org.opencontainers.image.source="https://github.com/ARDAVAN39/shipyard"

ENV GIT_COMMIT=${GIT_COMMIT} \
    APP_VERSION=${APP_VERSION} \
    JAVA_TOOL_OPTIONS="-XX:MaxRAMPercentage=75"

RUN addgroup -S app && adduser -S app -G app
USER app
WORKDIR /app
COPY target/shipyard-service.jar app.jar

EXPOSE 8080
ENTRYPOINT ["java", "-jar", "app.jar"]

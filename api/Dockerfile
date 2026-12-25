FROM eclipse-temurin:21-jdk AS build
WORKDIR /src
COPY gradlew settings.gradle.kts build.gradle.kts gradle.properties ./
COPY gradle gradle
COPY src/main src/main
RUN bash ./gradlew --no-daemon installDist

FROM eclipse-temurin:21-jre
RUN useradd --system darniya
COPY --from=build /src/build/install/darniya-api /app
USER darniya
EXPOSE 8080
CMD ["/app/bin/darniya-api"]

FROM eclipse-temurin:25-jdk AS build
WORKDIR /src
COPY .mvn .mvn
COPY mvnw pom.xml ./
RUN ./mvnw -q -B dependency:go-offline
COPY src src
RUN ./mvnw -q -B package -DskipTests

FROM eclipse-temurin:25-jre
RUN useradd -r -u 1001 macon && mkdir /data && chown macon /data
USER macon
WORKDIR /app
COPY --from=build /src/target/backend-0.0.1-SNAPSHOT.jar app.jar
ENV STORAGE_DIR=/data
EXPOSE 8080
ENTRYPOINT ["java", "-jar", "app.jar"]

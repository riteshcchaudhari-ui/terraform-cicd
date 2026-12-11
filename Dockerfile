FROM maven:3.8.3-openjdk-17 AS build

WORKDIR /src

COPY . /src/

RUN mvn clean install -DskipTests=true

FROM eclipse-temurin:17-jre-alpine AS deployer

COPY --from=build /src/target/*.jar /src/target/bankapp.jar

EXPOSE 8080

CMD ["java", "-jar", "/src/target/bankapp.jar"]
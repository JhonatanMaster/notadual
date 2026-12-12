# syntax=docker/dockerfile:1
#
# Imagem do backend do NotaDual. O contexto do build e a raiz do repositorio, porque a imagem leva os XSD
# oficiais da pasta schemas. Exemplo, a partir da raiz
#   docker build -f backend/Dockerfile -t notadual-backend .
#
# Dois estagios. O primeiro compila com Maven e JDK. O segundo leva so o JRE e o jar, sem codigo fonte,
# sem Maven e sem o cache de dependencias, o que deixa a imagem menor e com menos coisa para atacar.

# ========== Build
FROM maven:3.10.0-eclipse-temurin-27 AS build
WORKDIR /build

# Os pom.xml entram antes do codigo e as dependencias sao baixadas nesta etapa, para o Docker
# reaproveitar a camada enquanto os pom.xml nao mudarem. O go offline ignora os modulos do proprio
# reator, e algum plugin que ele nao preveja ainda e baixado no package, pelo mesmo cache
COPY backend/pom.xml backend/pom.xml
COPY backend/sefaz-cliente/pom.xml backend/sefaz-cliente/pom.xml
COPY backend/app/pom.xml backend/app/pom.xml
RUN --mount=type=cache,target=/root/.m2 \
    mvn -B -q -f backend/pom.xml dependency:go-offline

COPY backend/sefaz-cliente/src backend/sefaz-cliente/src
COPY backend/app/src backend/app/src
COPY schemas/PL_010h schemas/PL_010h

# Os testes rodam no CI. Aqui so empacota, com cache do repositorio Maven entre builds
RUN --mount=type=cache,target=/root/.m2 \
    mvn -B -q -f backend/pom.xml -DskipTests package

# ========== Execucao
FROM eclipse-temurin:21-jre-noble

# Usuario sem privilegio e com UID fixo, para o dono do certificado montado por volume ser previsivel
RUN groupadd --system --gid 10001 notadual \
    && useradd --system --uid 10001 --gid notadual --no-create-home --shell /usr/sbin/nologin notadual

WORKDIR /app
COPY --from=build --chown=root:root /build/backend/app/target/notadual-app.jar /app/app.jar
COPY --from=build --chown=root:root /build/schemas/PL_010h /app/schemas/PL_010h

ENV SPRING_PROFILES_ACTIVE=prod \
    NOTADUAL_SCHEMAS_PASTA=/app/schemas/PL_010h \
    TZ=America/Sao_Paulo

USER notadual
EXPOSE 8080

HEALTHCHECK --interval=30s --timeout=5s --start-period=60s --retries=3 \
    CMD curl -fsS http://127.0.0.1:8080/actuator/health || exit 1

# Heap limitado pela memoria do container e queda imediata em falta de memoria, para o Docker reiniciar.
# Ajustes extras entram por JDK_JAVA_OPTIONS sem reconstruir a imagem
ENTRYPOINT ["java", "-XX:MaxRAMPercentage=75", "-XX:+ExitOnOutOfMemoryError", \
            "-Dfile.encoding=UTF-8", "-Duser.timezone=America/Sao_Paulo", \
            "-jar", "/app/app.jar"]

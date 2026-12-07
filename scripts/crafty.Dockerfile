FROM eclipse-temurin:25-jdk-noble AS java25
RUN apt-get update && apt-get install -y --no-install-recommends python3-yaml \
    && rm -rf /var/lib/apt/lists/*
FROM registry.gitlab.com/crafty-controller/crafty-4:4.11.1
COPY --from=java25 /opt/java/openjdk /opt/smp/java
COPY --from=java25 /usr/lib/python3/dist-packages/yaml /opt/smp/python/yaml
COPY --chmod=755 scripts/start-paper.sh /opt/smp/start-paper.sh
COPY scripts/configure-geyser.py /opt/smp/configure-geyser.py

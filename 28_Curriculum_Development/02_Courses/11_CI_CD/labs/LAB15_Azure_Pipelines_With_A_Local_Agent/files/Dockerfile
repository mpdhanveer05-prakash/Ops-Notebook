# Self-hosted Azure Pipelines agent in a container (pattern from Microsoft's Docker agent guide, simplified).
# The agent package itself is downloaded at start-up so the container always gets the version the organisation expects.
FROM ubuntu:24.04
ENV TARGETARCH=linux-x64
RUN apt-get update && apt-get install -y --no-install-recommends ca-certificates curl git jq libicu74 unzip zip \
    && rm -rf /var/lib/apt/lists/*
WORKDIR /azp
COPY start.sh ./
RUN chmod +x start.sh && useradd -m -d /home/agent agent && chown -R agent:agent /azp /home/agent
USER agent
ENTRYPOINT ["./start.sh"]

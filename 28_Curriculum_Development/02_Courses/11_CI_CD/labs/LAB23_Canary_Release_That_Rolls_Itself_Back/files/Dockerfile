# orders-api stand-in image for the C11 labs. A "version" is a build: the failure switches are
# baked in at build time so a bad release is just another image.
FROM python:3.12-slim
ARG VERSION=dev
ARG DROP_READINESS=
ARG BAD_CONFIG_KEY=
ARG INVENTORY_LATENCY_MS=
ARG READY_DELAY_S=
ENV VERSION=${VERSION} DROP_READINESS=${DROP_READINESS} BAD_CONFIG_KEY=${BAD_CONFIG_KEY} \
    INVENTORY_LATENCY_MS=${INVENTORY_LATENCY_MS} READY_DELAY_S=${READY_DELAY_S} DRAIN_S=3
WORKDIR /app
COPY orders_api.py .
USER nobody
EXPOSE 3000
STOPSIGNAL SIGTERM
CMD ["python", "-u", "orders_api.py"]

FROM node:26-alpine AS base
LABEL org.opencontainers.image.authors="brewbase <dev@example.invalid>"
ENV APP_HOME=/app
WORKDIR /app
COPY package.json $APP_HOME/
RUN echo "installing"
CMD ["node", "server.js"]

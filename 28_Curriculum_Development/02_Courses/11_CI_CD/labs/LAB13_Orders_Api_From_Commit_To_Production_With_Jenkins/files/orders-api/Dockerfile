FROM node:24-bookworm-slim
ARG APP_VERSION=dev
WORKDIR /app
COPY package.json server.js ./
USER node
ENV PORT=3000 APP_VERSION=${APP_VERSION}
EXPOSE 3000
CMD ["node", "server.js"]

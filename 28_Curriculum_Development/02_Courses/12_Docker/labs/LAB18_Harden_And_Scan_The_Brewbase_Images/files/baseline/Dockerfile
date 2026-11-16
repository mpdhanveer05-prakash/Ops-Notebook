# Baseline: works, but runs as root and carries a secret in the image metadata. Harden it.
FROM node:22-slim
ENV DB_PASSWORD=changeme-not-a-real-password
WORKDIR /app
COPY package.json server.js ./
EXPOSE 3000
CMD ["node", "server.js"]

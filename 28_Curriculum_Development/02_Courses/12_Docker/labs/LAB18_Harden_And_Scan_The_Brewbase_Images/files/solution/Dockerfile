# Hardened: numeric non-root user, minimal contents, no secret in the image.
FROM node:22-slim
WORKDIR /app
COPY --chown=10001:10001 package.json server.js ./
USER 10001:10001
EXPOSE 3000
CMD ["node", "server.js"]

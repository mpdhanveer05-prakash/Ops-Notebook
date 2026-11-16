FROM node:26-alpine as base
MAINTAINER brewbase <dev@example.invalid>
ENV APP_HOME /app
WORKDIR app
COPY package.json $APP_DIR/
RUN echo "installing for $TARGET_ENV"
CMD node server.js

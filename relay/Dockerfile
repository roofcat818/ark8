FROM node:22-alpine
WORKDIR /app
COPY package.json package-lock.json ./
COPY packages/protocol/package.json ./packages/protocol/package.json
COPY relay/package.json ./relay/package.json
RUN npm install
COPY packages/protocol ./packages/protocol
COPY relay ./relay
ENV RELAY_HOST=0.0.0.0
ENV RELAY_PORT=8443
ENV RELAY_DATA_DIR=/data
EXPOSE 8443
WORKDIR /app/relay
CMD ["npx", "tsx", "src/index.ts"]

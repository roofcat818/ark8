# KODE zero-log RAM-only relay. No volumes, no disk persistence.
FROM node:22-alpine AS build
WORKDIR /app
COPY package.json package-lock.json* ./
RUN npm install
COPY tsconfig.json ./
COPY src ./src
RUN npx tsc -p tsconfig.json

FROM node:22-alpine
WORKDIR /app
ENV NODE_ENV=production
ENV PORT=8080
ENV KODE_RELAY_PORT=8080
ENV KODE_RELAY_HOST=0.0.0.0
COPY package.json package-lock.json* ./
RUN npm install --omit=dev && npm cache clean --force
COPY --from=build /app/dist ./dist
USER node
EXPOSE 8080
# Intentionally no VOLUME: envelopes live only in process RAM.
CMD ["node", "dist/index.js"]

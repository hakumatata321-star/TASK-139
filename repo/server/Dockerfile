FROM node:20-alpine AS builder
WORKDIR /app
RUN echo "=== [Server/builder] Installing dependencies ==="
COPY package.json ./
RUN npm install
RUN echo "=== [Server/builder] Compiling TypeScript ==="
COPY tsconfig.json ./
COPY src/ ./src/
RUN npm run build
RUN echo "=== [Server/builder] Build complete ==="

FROM node:20-alpine AS tester
WORKDIR /app
RUN echo "=== [Server/tester] Installing dependencies ==="
COPY package.json ./
RUN npm install
COPY tsconfig.json ./
COPY src/ ./src/
COPY tests/ ./tests/
RUN echo "=== [Server/tester] Compiling TypeScript ==="
RUN npm run build
RUN echo "=== [Server/tester] Ready — tests will run on container start ==="
CMD ["npm", "test"]

FROM node:20-alpine AS production
WORKDIR /app
RUN echo "=== [Server/production] Installing production dependencies ==="
RUN addgroup -S meridian && adduser -S meridian -G meridian
COPY package.json ./
RUN npm install --omit=dev && npm cache clean --force
COPY --from=builder /app/dist ./dist
COPY entrypoint.sh ./entrypoint.sh
RUN chmod +x ./entrypoint.sh && \
    mkdir -p /app/data /app/uploads && \
    chown -R meridian:meridian /app
RUN echo "=== [Server/production] Image ready ==="
USER meridian
EXPOSE 3001
HEALTHCHECK --interval=30s --timeout=10s --start-period=15s --retries=3 \
  CMD wget -qO- http://localhost:3001/health || exit 1
ENTRYPOINT ["./entrypoint.sh"]
CMD ["node", "dist/index.js"]

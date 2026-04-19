FROM node:20-alpine AS builder
WORKDIR /app
RUN echo "=== [UI/builder] Installing dependencies ==="
COPY package.json ./
RUN npm install
RUN echo "=== [UI/builder] Building React app ==="
COPY . .
RUN npm run build
RUN echo "=== [UI/builder] Build complete ==="

FROM nginx:alpine AS production
RUN echo "=== [UI/production] Copying built assets to nginx ==="
COPY --from=builder /app/dist /usr/share/nginx/html
COPY nginx.conf /etc/nginx/conf.d/default.conf
RUN echo "=== [UI/production] Image ready ==="
EXPOSE 3002
HEALTHCHECK --interval=30s --timeout=5s CMD wget -qO- http://localhost:3002/ || exit 1
CMD ["nginx", "-g", "daemon off;"]

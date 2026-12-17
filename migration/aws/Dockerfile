FROM node:24-bookworm-slim AS build
WORKDIR /app
ENV NEXT_TELEMETRY_DISABLED=1
RUN npm install --global pnpm@11.25.0
COPY package.json pnpm-lock.yaml pnpm-workspace.yaml ./
RUN pnpm install --frozen-lockfile
COPY . .
COPY migration/aws/next.mjs ./next.config.mjs
RUN node migration/aws/patch.mjs && rm next.config.ts && mkdir -p public && pnpm exec next build --webpack
FROM node:24-bookworm-slim
WORKDIR /app
ENV NODE_ENV=production PORT=3000 HOSTNAME=0.0.0.0 NEXT_TELEMETRY_DISABLED=1
COPY --from=build --chown=node:node /app/.next/standalone ./
COPY --from=build --chown=node:node /app/.next/static ./.next/static
COPY --from=build --chown=node:node /app/public ./public
COPY migration/aws/runtime/ /opt/prism/
RUN npm install --prefix /opt/prism --omit=dev --ignore-scripts && npm cache clean --force
ADD https://truststore.pki.rds.amazonaws.com/global/global-bundle.pem /opt/prism/rds.pem
RUN chmod 444 /opt/prism/rds.pem
USER node
EXPOSE 3000
CMD ["node","--import=/opt/prism/register.mjs","server.js"]

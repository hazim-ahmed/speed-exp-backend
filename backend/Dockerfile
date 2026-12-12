FROM node:22-alpine

# Install Chromium and Arabic-capable fonts for PDF generation
RUN apk add --no-cache \
    chromium \
    nss \
    freetype \
    harfbuzz \
    ca-certificates \
    ttf-freefont \
    fontconfig \
    font-noto-arabic

ENV PUPPETEER_SKIP_CHROMIUM_DOWNLOAD=true
ENV CHROMIUM_PATH=/usr/bin/chromium-browser

WORKDIR /app

COPY package*.json ./
RUN npm ci

COPY tsconfig.json ./
COPY src ./src
RUN npm run build

RUN mkdir -p /app/storage/attachments

EXPOSE 3000

CMD ["sh", "-c", "npm run migrate && if [ -n \"$ADMIN_PASSWORD\" ]; then npm run seed:admin || echo 'Admin seed skipped'; fi && npm run start"]

FROM node:20-alpine

WORKDIR /app

COPY package*.json ./
RUN npm ci --production

COPY . .

RUN npx prisma generate --schema=src/db/prisma/schema.prisma

EXPOSE 8080

CMD ["node", "src/index.js"]

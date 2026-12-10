FROM node:22-alpine

WORKDIR /app

COPY package.json ./
COPY src ./src

# El pipeline pasa aquí el hash del commit, así /version dice
# exactamente de qué código salió la imagen.
ARG COMMIT=desconocido
ENV APP_COMMIT=$COMMIT

USER node

ENV PORT=3000
EXPOSE 3000

CMD ["node", "src/index.js"]

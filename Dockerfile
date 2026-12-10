FROM node:25-alpine

# La app no tiene dependencias y arranca directo con node, así que npm, npx,
# corepack y yarn sobran en la imagen final. Los quito porque el escaneo de
# vulnerabilidades encontró un montón de avisos dentro del propio npm (tar,
# cross-spawn...). Lo que no está en la imagen no se puede explotar.
RUN rm -rf /usr/local/lib/node_modules /usr/local/bin/npm /usr/local/bin/npx \
           /usr/local/bin/corepack /opt/yarn-* /usr/local/bin/yarn /usr/local/bin/yarnpkg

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

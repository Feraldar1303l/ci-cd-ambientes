// La app es lo de menos aquí; lo que se prueba es el pipeline que la despliega.
// Solo necesita decir qué versión es y en qué ambiente está corriendo.
const http = require('node:http');
const { version } = require('../package.json');

function responder(res, codigo, cuerpo) {
  res.writeHead(codigo, { 'Content-Type': 'application/json; charset=utf-8' });
  res.end(JSON.stringify(cuerpo));
}

function crearServidor() {
  return http.createServer((req, res) => {
    const url = new URL(req.url, 'http://localhost');

    if (url.pathname === '/health') {
      // Truco para probar el rollback: con esta variable la app arranca,
      // pero dice que está mal. Se lee en cada petición (no al inicio)
      // para poder probarlo también en los tests.
      if (process.env.SIMULAR_FALLA) {
        return responder(res, 500, { estado: 'roto (falla simulada)' });
      }
      return responder(res, 200, { estado: 'ok' });
    }

    // Con esto se ve a simple vista qué quedó desplegado y dónde
    if (url.pathname === '/version') {
      return responder(res, 200, {
        version,
        entorno: process.env.APP_ENV || 'local',
        commit: process.env.APP_COMMIT || 'local',
      });
    }

    responder(res, 404, { error: 'no existe esa ruta' });
  });
}

module.exports = { crearServidor };

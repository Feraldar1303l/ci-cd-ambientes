const test = require('node:test');
const assert = require('node:assert');
const { crearServidor } = require('../src/app');
const { version } = require('../package.json');

let servidor;
let base;

test.before(async () => {
  servidor = crearServidor();
  await new Promise((ok) => servidor.listen(0, ok)); // puerto libre cualquiera
  base = `http://localhost:${servidor.address().port}`;
});

test.after(() => servidor.close());

// Por si algún test falla a medias y deja la variable puesta
test.afterEach(() => {
  delete process.env.SIMULAR_FALLA;
  delete process.env.APP_ENV;
});

test('/health responde ok', async () => {
  const res = await fetch(`${base}/health`);
  assert.strictEqual(res.status, 200);
});

test('/health responde 500 cuando se simula una falla', async () => {
  process.env.SIMULAR_FALLA = '1';
  const res = await fetch(`${base}/health`);
  assert.strictEqual(res.status, 500);
});

test('/version trae la versión y el ambiente', async () => {
  process.env.APP_ENV = 'staging';
  const res = await fetch(`${base}/version`);
  const datos = await res.json();
  assert.strictEqual(datos.version, version);
  assert.strictEqual(datos.entorno, 'staging');
});

test('una ruta rara da 404', async () => {
  const res = await fetch(`${base}/nada`);
  assert.strictEqual(res.status, 404);
});

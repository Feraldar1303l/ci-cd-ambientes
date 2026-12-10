# ci-cd-ambientes

Esta es la segunda parte de [ci-cd-basico](https://github.com/Feraldar1303l/ci-cd-basico). Allá el pipeline solo probaba el código y publicaba una imagen. Aquí le agrego lo que sí se hace en un equipo de verdad: pasar por un ambiente de pruebas antes de producción, pedir que alguien apruebe el salto, revisar que la imagen no traiga vulnerabilidades y volver atrás solo si un despliegue sale mal.

La app es una API diminuta (`/health` y `/version`). No importa; lo que hay que mirar es el pipeline.

## El recorrido de un cambio

```
Pull request ──► CI (pruebas + imagen + escaneo + rollback)

Merge a main ──► CI ──► publicar imagen ──► staging ──► [ aprobación ] ──► producción
                                              solo                          manual
```

Un cambio pasa por esto:

1. **Pull request.** Corre el CI y nada más. No se publica ni se despliega nada.
2. **Merge a `main`.** Arranca el pipeline completo. Lo primero que hace es volver a correr el CI.
3. **Publicar.** Construye la imagen y la sube a `ghcr.io` con la etiqueta del commit, por ejemplo `sha-abc1234`.
4. **Staging.** Despliega esa imagen sin preguntarle a nadie.
5. **Producción.** El job se queda en pausa hasta que alguien lo apruebe en la interfaz de GitHub. Cuando lo aprueban, despliega **la misma imagen** que ya estuvo en staging.

## Las ideas que quería practicar

**Construir una vez, desplegar muchas.** La imagen se arma en el paso de publicar y ya no se vuelve a tocar. Si en producción se reconstruyera, nadie garantiza que sea igual a lo que se probó en staging. Por eso `staging` y `produccion` reciben la imagen como dato, no el código.

**Aprobación manual.** Se logra con los *Environments* de GitHub: cada job declara `environment: production` y, si ese ambiente tiene revisores obligatorios, el job espera. El código del workflow no cambia; la regla vive en la configuración del repo (ver más abajo).

**Rollback automático.** Está en `scripts/deploy.sh`. Antes de arrancar la versión nueva, no borra la vieja: la apaga y la deja apartada con otro nombre. Si la nueva no contesta bien en `/health` después de 10 intentos, tira la nueva y vuelve a levantar la apartada. El job termina en rojo para que se note, pero la gente sigue usando la versión buena.

**Probar el rollback antes de necesitarlo.** El CI hace un despliegue normal y luego otro con `SIMULAR_FALLA=1`, que hace que la app responda 500 en `/health`. Comprueba que el script falle y que lo que quedó corriendo sea la versión sana. Un rollback que nadie probó es una esperanza, no un rollback.

**Escaneo de la imagen.** Con [Grype](https://github.com/anchore/grype) busca vulnerabilidades conocidas y tumba el CI si hay alguna de severidad alta que ya tenga arreglo. Para la acción usé un hash de commit en vez de una versión (`@11983a5...` en lugar de `@v7`). Es por lo que le pasó a `trivy-action` en marzo de 2026: reescribieron sus etiquetas con código malicioso. Una etiqueta se puede mover, un hash no.

**Dependabot.** El archivo `.github/dependabot.yml` hace que se abran PR cuando salgan versiones nuevas de las acciones o de la imagen base de Docker.

## Configurar los ambientes

El workflow ya trae `environment: staging` y `environment: production`, pero la regla de aprobación se configura en GitHub, no en el código. Pasos:

1. En el repo: **Settings → Environments**.
2. Crear `staging` (sin reglas).
3. Crear `production` y activar **Required reviewers**, agregando a quien deba aprobar.

Se puede hacer por terminal si prefieres (cambia `ID_DE_USUARIO` por tu id numérico, el de `gh api user -q .id`):

```bash
gh api -X PUT repos/USUARIO/ci-cd-ambientes/environments/staging
gh api -X PUT repos/USUARIO/ci-cd-ambientes/environments/production \
  --input - <<'JSON'
{ "reviewers": [ { "type": "User", "id": ID_DE_USUARIO } ] }
JSON
```

Ojo: en cuentas gratuitas, las reglas de aprobación solo funcionan en repos **públicos**. En un repo privado hace falta un plan de pago.

## Dónde se despliega de verdad

Por defecto, **en el propio runner de GitHub**, en un contenedor que se borra al terminar el job. Lo llamo modo demo: ejercita todo el recorrido y el script de despliegue completo, pero no deja nada vivo, porque no tengo un servidor al que apuntar.

Para desplegar a una máquina real (cualquiera con Docker y acceso SSH), en cada ambiente hay que definir:

| Tipo | Nombre | Qué es |
|---|---|---|
| Variable | `DEPLOY_HOST` | IP o nombre del servidor |
| Variable | `DEPLOY_USER` | Usuario SSH |
| Secreto | `DEPLOY_SSH_KEY` | Llave privada de ese usuario |

Con eso, la acción `.github/actions/desplegar` apunta `DOCKER_HOST` al servidor y `deploy.sh` ejecuta todo allá. Puedes usar un servidor para staging y otro para producción, porque las variables se guardan por ambiente.

> Esta parte del SSH **no la he probado contra un servidor real**. El modo demo sí está probado en el CI. Si lo vas a usar de verdad, haz primero la prueba con staging.

## Probar el script en tu máquina

Necesitas Docker corriendo:

```bash
docker build -t app:local .
./scripts/deploy.sh staging app:local 8081
curl localhost:8081/version

# Ahora uno que sale mal. Debe fallar y dejar la versión anterior viva:
SIMULAR_FALLA=1 ./scripts/deploy.sh staging app:local 8081
curl localhost:8081/health
```

Las pruebas de la app, que no necesitan Docker:

```bash
npm test
```

## Lo que quedó fuera

- No hay *blue/green* ni *canary*. El cambio de versión tiene unos segundos de corte entre apagar la vieja y que la nueva esté sana. Con un balanceador enfrente se podría evitar.
- El rollback es de un solo paso: vuelve a la versión inmediata anterior, nada más.
- Las migraciones de base de datos no se contemplan. Es la parte difícil del rollback en la vida real, porque el código puede volver atrás pero los datos no.
- No avisa a nadie cuando algo falla (Slack, correo). GitHub manda su notificación normal y ya.

## Estructura

```
src/                         la app
test/                        pruebas de la app
scripts/deploy.sh            despliegue con rollback
Dockerfile
.github/
  workflows/ci.yml           pruebas, imagen, escaneo, prueba de rollback
  workflows/pipeline.yml     publicar -> staging -> producción
  actions/desplegar/         paso reutilizable que usan staging y producción
  dependabot.yml
```

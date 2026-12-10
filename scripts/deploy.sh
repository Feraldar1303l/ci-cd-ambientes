#!/usr/bin/env bash
#
# Despliega una imagen en un ambiente y, si no queda sana, regresa a lo que había.
#
# Uso:    scripts/deploy.sh <ambiente> <imagen> <puerto>
# Ejemplo: scripts/deploy.sh staging ghcr.io/usuario/ci-cd-ambientes:sha-abc1234 8081
#
# Funciona contra el Docker que tengas a mano. Si defines DOCKER_HOST
# (por ejemplo ssh://usuario@servidor) lo hace en esa máquina en vez de la local.
# Si defines SIMULAR_FALLA=1 la app arranca "enferma": sirve para probar el rollback.

set -euo pipefail

AMBIENTE="${1:?Falta el ambiente (staging o production)}"
IMAGEN="${2:?Falta la imagen}"
PUERTO="${3:?Falta el puerto}"

NOMBRE="app-${AMBIENTE}"
APARTADO="${NOMBRE}-anterior"

# Descargo la imagen primero. Si no existe o no hay permiso, que falle
# ahora y no después de haber apagado lo que ya funcionaba.
if ! docker image inspect "$IMAGEN" >/dev/null 2>&1; then
  docker pull "$IMAGEN"
fi

# Si ya hay una versión corriendo, no la borro: la apago y la dejo
# apartada con otro nombre. Es lo que nos permite volver atrás.
hay_anterior=0
if docker inspect "$NOMBRE" >/dev/null 2>&1; then
  echo "Ya hay una versión corriendo en $AMBIENTE, la aparto por si hay que regresar."
  docker rm -f "$APARTADO" >/dev/null 2>&1 || true
  docker stop "$NOMBRE" >/dev/null
  docker rename "$NOMBRE" "$APARTADO"
  hay_anterior=1
fi

variables=(-e "APP_ENV=$AMBIENTE")
if [ -n "${SIMULAR_FALLA:-}" ]; then
  variables+=(-e "SIMULAR_FALLA=$SIMULAR_FALLA")
fi

echo "Arrancando $IMAGEN en $AMBIENTE (puerto $PUERTO)..."
docker run -d --name "$NOMBRE" -p "$PUERTO:3000" --restart unless-stopped \
  "${variables[@]}" "$IMAGEN" >/dev/null

# Le pregunta a la app si está sana, hasta 10 intentos.
# Uso docker exec para no depender de que el puerto sea alcanzable desde
# afuera (cuando el servidor es remoto casi nunca lo es).
esperar_sana() {
  local contenedor="$1"
  for intento in $(seq 1 10); do
    if docker exec "$contenedor" wget -qO- http://localhost:3000/health >/dev/null 2>&1; then
      return 0
    fi
    echo "  todavía no responde bien (intento $intento de 10)"
    sleep 1
  done
  return 1
}

sana=0
if esperar_sana "$NOMBRE"; then
  sana=1
fi

if [ "$sana" -eq 1 ]; then
  echo "La nueva versión quedó sana."
  # Ya no hace falta la anterior
  docker rm -f "$APARTADO" >/dev/null 2>&1 || true
  docker exec "$NOMBRE" wget -qO- http://localhost:3000/version
  echo
  exit 0
fi

# Algo salió mal. Primero los logs, que es lo que uno va a querer ver.
echo "La nueva versión NO quedó sana. Esto dijo el contenedor:"
docker logs "$NOMBRE" 2>&1 | tail -n 20 || true
docker rm -f "$NOMBRE" >/dev/null

if [ "$hay_anterior" -eq 1 ]; then
  echo "Regresando a la versión anterior..."
  docker rename "$APARTADO" "$NOMBRE"
  docker start "$NOMBRE" >/dev/null
  # No doy por hecho que volvió bien: lo compruebo igual que con la nueva.
  if esperar_sana "$NOMBRE"; then
    echo "Listo, la versión anterior sigue en pie."
  else
    echo "OJO: la versión anterior tampoco responde. Hay que revisar a mano."
  fi
else
  echo "No había nada antes, así que no hay a qué regresar."
fi

exit 1

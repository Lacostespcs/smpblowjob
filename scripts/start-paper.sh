#!/usr/bin/env bash
set -euo pipefail

if ! grep -qE '^[[:space:]]*eula[[:space:]]*=[[:space:]]*true[[:space:]]*$' eula.txt 2>/dev/null; then
  echo 'Aceite a EULA do Minecraft pelo Crafty antes de iniciar o Paper.' >&2
  exit 1
fi
# Os arquivos persistentes são relidos em toda inicialização pelo Crafty.
python3 /opt/smp/configure-geyser.py "${PWD}" /opt/smp/runtime
runtime=/opt/smp/runtime
pvp=$(cat "$runtime/pvp-enabled")
radius=$(cat "$runtime/spawn-radius")
revision=$(cat "$runtime/revision")
exec /opt/smp/java/bin/java "$@" "-Dsmp.pvp.enabled=$pvp" \
  "-Dsmp.spawn.radius=$radius" "-Dsmp.revision=$revision" -jar paper.jar nogui

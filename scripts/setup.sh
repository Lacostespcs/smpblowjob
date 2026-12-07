#!/usr/bin/env bash
set -euo pipefail
set +x
cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.."

die() { printf '%s\n' "$*" >&2; exit 1; }

# Valores operacionais simples em .env. Segredos vêm do ambiente do Codespace.
env_value() {
  local existing=${!1-}
  if [[ -n $existing ]]; then
    printf '%s' "$existing"
  elif [[ -f .env ]]; then
    awk -v key="$1" 'index($0, key "=") == 1 {sub(/^[^=]*=/, ""); sub(/\r$/, ""); value=$0} END {print value}' .env
  fi
}

data=$(env_value SMP_DATA_DIR)
data=${data:-/workspaces/smp-minecraft-data}
[[ $data =~ ^/workspaces/[a-zA-Z0-9/_-]+$ && $data != /workspaces/ ]] ||
  die 'SMP_DATA_DIR precisa ser um diretório dedicado sob /workspaces.'
data=$(realpath -m -- "$data")
[[ $data == /workspaces/* && $data != "$(pwd -P)" && $data != "$(pwd -P)"/* ]] ||
  die 'Use um diretório de dados sob /workspaces e fora do checkout.'
export SMP_DATA_DIR=$data

pvp=$(env_value SMP_PVP_ENABLED)
pvp=${pvp:-false}
[[ $pvp == true || $pvp == false ]] || die 'SMP_PVP_ENABLED precisa ser true ou false.'
radius=$(env_value SMP_SPAWN_RADIUS)
radius=${radius:-32}
[[ $radius =~ ^[1-9][0-9]{0,2}$ ]] || die 'SMP_SPAWN_RADIUS precisa estar entre 1 e 999.'

command -v docker >/dev/null && docker compose version >/dev/null ||
  die 'Abra ou reconstrua o Codespace usando o devcontainer com Docker Compose.'
compose=(docker compose)
"${compose[@]}" config --quiet
docker info >/dev/null 2>&1 || die 'O daemon Docker não está acessível neste ambiente.'

mkdir -p "$data"/{crafty/{config,logs,servers},backups,import,playit/state}
install -d -m 700 "$data/private"
mkdir -p "$data/private/runtime"
exec 9>"$data/.setup.lock"
flock -n 9 || die 'Já existe uma execução do setup para estes dados.'

managed_server() {
  # Crafty gera o ID e copia o conteúdo do ZIP para /crafty/servers/<UUID>.
  local marker
  for marker in "$data"/crafty/servers/*/smp-versions.txt; do
    [[ -f $marker ]] && printf '%s\n' "${marker%/*}"
  done
  return 0
}

changed=false
store_value() {
  local target=$1 value=$2 mode=$3 temporary
  if [[ -f $target ]] && cmp -s "$target" <(printf '%s\n' "$value"); then
    return
  fi
  temporary=$(mktemp "${target}.XXXXXXXX")
  printf '%s\n' "$value" > "$temporary"
  chmod "$mode" "$temporary"
  mv -f -- "$temporary" "$target"
  changed=true
}

runtime=$data/private/runtime
store_value "$runtime/pvp-enabled" "$pvp" 644
store_value "$runtime/spawn-radius" "$radius" 644
if [[ -n ${PLAYIT_NETHERNET_TOKEN:-} ]]; then
  store_value "$runtime/nethernet-token" "$PLAYIT_NETHERNET_TOKEN" 644
fi
if $changed || [[ ! -f $runtime/revision ]]; then
  store_value "$runtime/revision" "$(cat /proc/sys/kernel/random/uuid)" 644
fi

changed=false
if [[ -n ${PLAYIT_SECRET_KEY:-} ]]; then
  store_value "$data/private/playit-secret" "$PLAYIT_SECRET_KEY" 644
fi

"${compose[@]}" up -d --build crafty
panel=https://127.0.0.1:8443
ready=false
for ((attempt=0; attempt<60; attempt++)); do
  if curl -kfsSL --max-time 3 -o /dev/null "$panel/"; then
    ready=true
    break
  fi
  sleep 2
done
$ready || die 'Crafty não respondeu em HTTPS. Consulte docker compose logs crafty.'
java_info=$("${compose[@]}" exec -T crafty /opt/smp/java/bin/java -version 2>&1)
[[ $java_info == *'version "25.'* ]] || die 'O Java dentro do Crafty não é o Java 25 esperado.'
printf '%s\n' "${java_info%%$'\n'*}"
if [[ -n ${CODESPACE_NAME:-} && -n ${GITHUB_CODESPACES_PORT_FORWARDING_DOMAIN:-} ]]; then
  printf 'Crafty: https://%s-8443.%s (porta privada)\n' "$CODESPACE_NAME" "$GITHUB_CODESPACES_PORT_FORWARDING_DOMAIN"
else
  printf 'Crafty: %s\n' "$panel"
fi

mapfile -t servers < <(managed_server)
(( ${#servers[@]} <= 1 )) || die 'Mais de um SMP foi importado. Confira os servidores no Crafty antes de prosseguir.'
if (( ${#servers[@]} == 0 )) || [[ -f $data/private/import-pending ]]; then
  if [[ ! -f $data/import/smp.zip ]]; then
    staging=$(mktemp -d "$data/import/.prepare.XXXXXXXX")
    trap 'rm -rf -- "$staging"' EXIT
    python3 scripts/prepare-server.py "$staging"
    build=/crafty/import/${staging##*/}/build
    libs="$build/*:$build/../SMP/plugins/*"
    "${compose[@]}" exec -T -u "$(id -u):$(id -g)" crafty /opt/smp/java/bin/javac \
      -encoding UTF-8 -cp "$libs" -d "$build/classes" "$build/source/HourlyPvp.java"
    "${compose[@]}" exec -T -u "$(id -u):$(id -g)" crafty /opt/smp/java/bin/jar \
      --create --file "$build/../SMP/plugins/SmpPvp.jar" -C "$build/classes" . -C "$build/source" plugin.yml
    (cd "$staging" && python3 -m zipfile -c smp.zip SMP)
    mv -- "$staging/smp.zip" "$data/import/smp.zip"
    rm -rf -- "$staging"
    trap - EXIT
  fi
  # Mantém a mesma importação se o setup for interrompido antes do PATCH.
  touch "$data/private/import-pending"
  "${compose[@]}" exec -T -u 0 crafty mkdir -p /crafty/import/upload
  if ! "${compose[@]}" exec -T -u 0 crafty test -f /crafty/import/upload/smp-codespaces.zip; then
    "${compose[@]}" exec -T -u 0 crafty install -o crafty -g root -m 600 \
      /crafty/import/smp.zip /crafty/import/upload/smp-codespaces.zip
  fi
  if server_id=$(python3 scripts/import-crafty.py "$data"); then
    rm -- "$data/private/import-pending"
    printf 'SMP registrado pelo Crafty (%s). Abra Terminal → Start e aceite a EULA.\n' "$server_id"
  else
    printf 'Veja se o SMP já aparece no Crafty. Se não aparecer, use o Upload ZIP do README.\n'
  fi
elif [[ -n ${CRAFTY_API_TOKEN:-} ]]; then
  server=${servers[0]}
  if grep -Eq '^[[:space:]]*eula[[:space:]]*=[[:space:]]*true[[:space:]]*$' "$server/eula.txt"; then
    api() {
      printf 'Authorization: Bearer %s\n' "$CRAFTY_API_TOKEN" |
        curl -kfSs --max-time 15 --header @- "$@"
    }
    server_id=${server##*/}
    server_json=$(api "$panel/api/v2/servers/$server_id")
    python3 -c 'import json,sys; sys.exit(not json.load(sys.stdin)["data"]["execution_command"].startswith("/opt/smp/start-paper.sh "))' <<< "$server_json" ||
      die 'Configure o Server Execution Command no painel antes de usar a inicialização via API.'
    if ! "${compose[@]}" exec -T crafty pgrep -f -- "[-]Dsmp.revision=$(cat "$runtime/revision")" >/dev/null; then
      action=start_server
      if "${compose[@]}" exec -T crafty pgrep -f -- '[-]Dsmp.revision=' >/dev/null; then
        action=restart_server
      fi
      api -X POST "$panel/api/v2/servers/$server_id/action/$action" >/dev/null
      printf 'Crafty recebeu a solicitação de %s. Acompanhe no console do painel.\n' "$action"
    fi
  else
    printf 'Aceite a EULA na primeira inicialização pelo painel.\n'
  fi
else
  printf 'Servidor já importado. Alterações de configuração entram no próximo Start ou Restart pelo Crafty.\n'
fi

if [[ -s $data/private/playit-secret ]]; then
  agent_args=()
  key_hash=$(sha256sum "$data/private/playit-secret")
  key_hash=${key_hash%% *}
  if [[ ! -f $data/private/playit-applied ]] ||
     [[ $(cat "$data/private/playit-applied") != "$key_hash" ]]; then
    agent_args+=(--force-recreate)
  fi
  "${compose[@]}" --profile playit up -d --no-deps "${agent_args[@]}" playit
  store_value "$data/private/playit-applied" "$key_hash" 600
else
  printf '%s\n' 'Vincule o agente Docker no Playit: https://playit.gg/account/setup/wizard/new-account/docker/docker-name'
  printf '%s\n' 'Salve a chave em PLAYIT_SECRET_KEY nos Codespaces Secrets e execute o setup novamente.'
fi

java_address=$(env_value PLAYIT_JAVA_ADDRESS)
bedrock_address=$(env_value PLAYIT_BEDROCK_ADDRESS)
printf 'Java: %s\n' "${java_address:-veja o endereço no túnel Minecraft Java do Playit}"
printf 'Bedrock: %s (porta 19132)\n' "${bedrock_address:-veja o endereço no túnel Minecraft Bedrock (NetherNet) do Playit}"
if [[ ! -s $runtime/nethernet-token ]]; then
  printf '%s\n' 'Para ativar o Bedrock externo, cadastre PLAYIT_NETHERNET_TOKEN com o token do túnel, conforme o README.'
fi

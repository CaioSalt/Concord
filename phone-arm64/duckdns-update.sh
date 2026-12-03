#!/bin/bash
# Concord - atualizar DuckDNS com o IP atual do celular
# Uso: duckdns-update.sh                # atualiza apenas se mudou (cache)
#      duckdns-update.sh --force        # forca mesmo sem mudanca
#
# Token: preencha em config/duckdns.env (crie a partir de duckdns.env.example)
#   DOMAIN='speekflow'          # subdomínio speekflow.duckdns.org (externo, mantido)
#   TOKEN='<seu token>'         # obtido em https://www.duckdns.org/account.jsp
#
set -euo pipefail

if [ -f /root/concord/config/duckdns.env ]; then
  # shellcheck disable=SC1091
  . /root/concord/config/duckdns.env
fi

: "${DOMAIN:=speekflow}"
: "${TOKEN:?Preencha config/duckdns.env com DOMAIN e TOKEN}"

RUN_DIR=/root/concord/run
LOG_DIR=/root/concord/log
CACHE_FILE=$RUN_DIR/ddns.cache
LOG_FILE=$LOG_DIR/ddns.log
mkdir -p "$RUN_DIR" "$LOG_DIR"

log() { echo "[$(date '+%Y-%m-%d %H:%M:%S')] $*" | tee -a "$LOG_FILE"; }

FORCE=0
case "${1:-}" in
  --force) FORCE=1 ;;
  "") ;;
  *) echo "uso: $0 [--force]" >&2; exit 1 ;;
esac

log "caso atual ipify.org..."
NEW4=$(curl -4 -s -m 15 https://api.ipify.org || true)
NEW6=$(curl -6 -s -m 15 https://api6.ipify.org || true)
NEW="$NEW4"
if [ -z "$NEW" ]; then NEW="$NEW6"; fi
log "ipv4=$NEW4 ipv6=$NEW6 escolha=$NEW"

# --- sincronizar node_ip do LiveKit com o IP publico atual (IPv4) ---
# O port forward do roteador manda UDP 50000-50100 e TCP 7881 para o celular;
# o LiveKit anuncia node_ip para os clientes. Se o IP mudar, voz/video quebram.
sync_livekit_node_ip() {
  LIVEKIT_YML=/root/concord/config/livekit.yml
  # use_external_ip=true (recomendado desde nov/2026): o LiveKit descobre o IP
  # publico via STUN a cada start, entao nao ha node_ip para sincronizar.
  if grep -qE '^\s*use_external_ip:\s*true' "$LIVEKIT_YML" 2>/dev/null; then
    log "livekit.yml usa STUN (use_external_ip) - nada a sincronizar."
    return 0
  fi
  if [[ "$NEW" =~ ^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$ ]] && [ -f "$LIVEKIT_YML" ]; then
    CUR_NODE_IP=$(grep -aoE 'node_ip:[[:space:]]*[0-9.]+' "$LIVEKIT_YML" | grep -aoE '[0-9.]+' | tail -1 || true)
    if [ "$CUR_NODE_IP" != "$NEW" ]; then
      sed -i -E "s/(node_ip:[[:space:]]*)[0-9.]+/\1$NEW/" "$LIVEKIT_YML"
      log "livekit.yml: node_ip ${CUR_NODE_IP} -> $NEW"
      # arranque supervisionado (o LiveKit as vezes trava ao iniciar no proot)
      bash /root/concord/livekit.sh reiniciar && log "livekit reiniciado com o novo IP" \
        || log "ERRO: livekit nao subiu com o novo IP (o vigia tenta de novo)"
    fi
  fi
}

OLD6_CACHE=$(awk '{print $2}' "$CACHE_FILE" 2>/dev/null || true)
if [ "$FORCE" = 0 ] && [ "$NEW" = "$(awk '{print $1}' "$CACHE_FILE" 2>/dev/null)" ] && [ "$NEW6" = "$OLD6_CACHE" ] && [ -n "$NEW" ]; then
  log "IP sem mudanca (v4=$NEW v6=$NEW6) - nada a fazer."
  sync_livekit_node_ip
  exit 0
fi

log "atualizando duckdns -> v4=$NEW v6=${NEW6:-<sem ipv6>}..."
PARAMS="domains=${DOMAIN}&token=${TOKEN}&ip=${NEW}&verbose=true"
if [ -n "$NEW6" ]; then PARAMS="${PARAMS}&ipv6=${NEW6}"; fi
RESP=$(curl -s -m 20 "https://www.duckdns.org/update?${PARAMS}")
log "resposta: $RESP"

if [[ "$RESP" == OK* ]]; then
  printf '%s %s\n' "$NEW" "$NEW6" > "$CACHE_FILE"
  log "cache atualizado para $NEW $NEW6"
  sync_livekit_node_ip
else
  log "ERRO na atualizacao do DuckDNS"
  exit 1
fi

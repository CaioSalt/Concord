#!/bin/bash
# Concord - publica o link atual do tunnel (trycloudflare) no registro TXT do
# DuckDNS. A pagina fixa (GitHub Pages) e os apps leem esse TXT via DNS-over-HTTPS
# e abrem o link do momento, entao ninguem precisa saber o link novo apos reboot.
# Uso: publicar-link.sh            (so atualiza se o link mudou)
#      publicar-link.sh --force
# Chamado pelo start-all.sh (passo 7) e pelo cron (/etc/cron.d/concord-link).
set -uo pipefail
[ -f /root/concord/config/duckdns.env ] && . /root/concord/config/duckdns.env
: "${DOMAIN:=speekflow}"
: "${TOKEN:?Preencha config/duckdns.env com DOMAIN e TOKEN}"

RUN_DIR=/root/concord/run; LOG_DIR=/root/concord/log
mkdir -p "$RUN_DIR" "$LOG_DIR"
CACHE=$RUN_DIR/link.cache
log() { echo "[$(date '+%Y-%m-%d %H:%M:%S')] $*" >> "$LOG_DIR/link.log"; echo "$*"; }

URL=$(grep -aoE 'https://[a-z0-9-]+\.trycloudflare\.com' /root/logs/cloudflared.log 2>/dev/null | tail -1)
if [ -z "$URL" ] || ! pgrep -x cloudflared >/dev/null; then
  log "sem tunnel ativo - nada publicado"; exit 1
fi
if [ "${1:-}" != "--force" ] && [ "$URL" = "$(cat "$CACHE" 2>/dev/null)" ]; then
  exit 0
fi

RESP=$(curl -s -m 20 -G "https://www.duckdns.org/update" \
  --data-urlencode "domains=$DOMAIN" --data-urlencode "token=$TOKEN" \
  --data-urlencode "txt=$URL" --data-urlencode "verbose=true")
if [[ "$RESP" == OK* ]]; then
  echo "$URL" > "$CACHE"
  log "TXT de $DOMAIN.duckdns.org -> $URL"
else
  log "ERRO ao publicar no DuckDNS: $(echo "$RESP" | head -1)"; exit 1
fi

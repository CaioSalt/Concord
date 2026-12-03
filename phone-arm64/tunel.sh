#!/bin/bash
# Concord - tunnel Cloudflare (trycloudflare) do acesso externo.
#
#   tunel.sh iniciar   sobe o tunnel (se nao estiver rodando) e aplica a URL
#                      nas configs + bundle EXT. Usado pelo start-all.sh.
#   tunel.sh vigia     chamado pelo cron a cada 2 min: se o tunnel morreu ou
#                      nao responde 2 vezes seguidas, sobe outro, reinicia os
#                      servicos que leem a URL e publica o link novo no DuckDNS.
#
# Historico: em nov/2026 o cloudflared se auto-atualizou, desligou para
# reiniciar e ninguem o ligou de novo - o acesso externo ficou fora por 1 dia.
# Por isso: --no-autoupdate + este vigia.
cd /root/concord || exit 1
export PATH=/root/concord/bin/usr-local-bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
export LD_LIBRARY_PATH=/root/concord/bin/lib
set -a; . config/secrets.env; set +a
LOG=/root/logs
VLOG=/root/concord/log/tunel.log
mkdir -p $LOG /root/concord/log /root/concord/run

vlog() { echo "[$(date '+%Y-%m-%d %H:%M:%S')] $*" | tee -a $VLOG; }
tunnel_url() { grep -aoE 'https://[a-z0-9-]+\.trycloudflare\.com' $LOG/cloudflared.log 2>/dev/null | tail -1; }

# Sobe o cloudflared (ate 6 tentativas: trycloudflare as vezes responde 429;
# QUIC trava apos o boot -> http2; so vale com "Registered tunnel connection")
start_tunnel() {
  pgrep -x cloudflared > /dev/null && return 0
  for t in 1 2 3 4 5 6; do
    : > $LOG/cloudflared.log
    # 9>&- : o filho NAO pode herdar a trava do vigia (fd 9), senao segura o
    # flock para sempre e o vigia nunca mais roda (bug de dez/2026)
    nohup /root/concord/bin/cloudflared tunnel --no-autoupdate --protocol http2 \
      --url http://127.0.0.1:8443 > $LOG/cloudflared.log 2>&1 9>&- &
    for i in $(seq 1 60); do
      grep -qa 'Registered tunnel connection' $LOG/cloudflared.log && break
      pgrep -x cloudflared > /dev/null || break
      sleep 1
    done
    if grep -qa 'Registered tunnel connection' $LOG/cloudflared.log; then
      vlog "tunnel conectado (tentativa $t): $(tunnel_url)"
      return 0
    fi
    vlog "tunnel falhou (tentativa $t): $(grep -aoE 'status [0-9]+' $LOG/cloudflared.log | tail -1) - nova tentativa em $((t*20))s"
    pkill -x cloudflared 2>/dev/null; sleep 1; pkill -9 -x cloudflared 2>/dev/null
    sleep $((t*20))
  done
  return 1
}

# Grava a URL atual nas configs e refaz o bundle EXT
apply_url() {
  local url host
  url=$(tunnel_url)
  [ -n "$url" ] || { vlog "AVISO: URL do tunnel nao encontrada"; return 1; }
  host=${url#https://}
  local files="/root/concord/config/Revolt.toml /root/concord/config/stoat.json /root/concord/config/.env.ext /Revolt.toml /stoat.json"
  sed -i "s|[a-z0-9-]*\.trycloudflare\.com|${host}|g" $files 2>/dev/null
  sed -i "s|https://speekflow\.duckdns\.org:8443|${url}|g" $files 2>/dev/null
  sed -i "s|wss://speekflow\.duckdns\.org:8443|wss://${host}|g" /root/concord/config/Revolt.toml /root/concord/config/.env.ext /Revolt.toml 2>/dev/null
  ( set -a; . /root/concord/config/.env.ext; set +a
    cd /root/concord/web
    rm -rf dist_ext && cp -a dist dist_ext
    node inject.js dist_ext dist_injected_ext.new > /dev/null
    sh /root/concord/rebrand-phone.sh /root/concord/web/dist_injected_ext.new > /dev/null
    rm -rf dist_injected_ext.old
    [ -d dist_injected_ext ] && mv dist_injected_ext dist_injected_ext.old
    mv dist_injected_ext.new dist_injected_ext
    rm -rf dist_injected_ext.old )
  vlog "configs e bundle EXT apontando para $url"
}

# Servicos que leem a URL publica do Revolt.toml
restart_app_services() {
  for svc in api events autumn january gifbox pushd; do
    pkill -x $svc 2>/dev/null
  done
  sleep 2
  for svc in api events autumn january gifbox pushd; do
    nohup ./bin/$svc > $LOG/$svc.log 2>&1 9>&- &
  done
  vlog "servicos do app reiniciados"
}

healthy() {
  pgrep -x cloudflared > /dev/null || return 1
  local url; url=$(tunnel_url)
  [ -n "$url" ] || return 1
  curl -s -m 15 -o /dev/null -w '%{http_code}' "$url/api/" | grep -q '^200$'
}

case "${1:-}" in
  iniciar)
    start_tunnel && apply_url
    ;;
  vigia)
    exec 9> /root/concord/run/tunel.lock
    flock -n 9 || exit 0                              # ja tem um vigia rodando
    # boot em andamento (marcador do start-all.sh; ignora se tiver +15 min)
    [ -n "$(find /root/concord/run/booting -mmin -15 2>/dev/null)" ] && exit 0
    FAILS_FILE=/root/concord/run/tunel.fails
    # LiveKit (voz): religa se a porta 7880 nao responde (independe do tunnel)
    bash /root/concord/livekit.sh verificar 9>&-
    # API fora tambem por dentro (ex.: Atlas recusando o IP novo): o problema
    # nao e o tunnel - so tenta religar a API, sem gastar o limite da Cloudflare
    if ! curl -s -m 10 -o /dev/null -w '%{http_code}' http://127.0.0.1:8080/api/ | grep -q '^200$'; then
      rm -f $FAILS_FILE
      if ! (echo > /dev/tcp/127.0.0.1/14702) 2>/dev/null; then
        vlog "API parada (ver /root/logs/api.log) - religando"
        nohup ./bin/api > $LOG/api.log 2>&1 9>&- &
      fi
      exit 0
    fi
    if healthy; then
      rm -f $FAILS_FILE
      exit 0
    fi
    FAILS=$(( $(cat $FAILS_FILE 2>/dev/null || echo 0) + 1 ))
    echo $FAILS > $FAILS_FILE
    vlog "tunnel sem resposta ($FAILS/2)"
    [ $FAILS -lt 2 ] && exit 0
    vlog "reiniciando o tunnel"
    pkill -x cloudflared 2>/dev/null; sleep 1; pkill -9 -x cloudflared 2>/dev/null
    if start_tunnel && apply_url; then
      restart_app_services
      sleep 5
      for i in 1 2 3; do bash /root/concord/publicar-link.sh --force 9>&- && break; sleep 10; done
      rm -f $FAILS_FILE
      vlog "acesso externo restaurado: $(tunnel_url)"
    else
      vlog "ERRO: nao consegui subir o tunnel (tento de novo no proximo ciclo)"
    fi
    ;;
  *)
    echo "uso: $0 iniciar|vigia"; exit 1 ;;
esac

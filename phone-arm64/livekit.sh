#!/bin/bash
# Concord - LiveKit (voz e video) com arranque supervisionado.
#
#   livekit.sh reiniciar   mata o LiveKit atual e sobe de novo, supervisionado
#   livekit.sh verificar   so religa se a porta 7880 nao estiver respondendo
#
# No proot/Android o LiveKit as vezes trava na criacao do transport (netlink
# EINVAL) e fica parado sem abrir a porta 7880. Por isso: espera a porta,
# e se nao abrir em ~24s mata e tenta de novo (ate 8 vezes).
# Usado por start-all.sh, duckdns-update.sh (IP mudou) e tunel.sh vigia.
cd /root/concord || exit 1
export PATH=/root/concord/bin/usr-local-bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
export LD_LIBRARY_PATH=/root/concord/bin/lib
LOG=/root/logs
VLOG=/root/concord/log/livekit-vigia.log
mkdir -p $LOG /root/concord/log

vlog() { echo "[$(date '+%Y-%m-%d %H:%M:%S')] $*" | tee -a $VLOG; }
port_open() { (echo > /dev/tcp/127.0.0.1/7880) 2>/dev/null; }

start_supervised() {
  for t in 1 2 3 4 5 6 7 8; do
    pkill -x livekit 2>/dev/null; sleep 1; pkill -9 -x livekit 2>/dev/null
    : > $LOG/livekit.log
    # 9>&- : nao herdar a trava do vigia (tunel.sh)
    nohup ./bin/livekit --config config/livekit.yml > $LOG/livekit.log 2>&1 9>&- &
    for i in $(seq 1 12); do
      sleep 2
      if port_open; then vlog "LiveKit no ar (tentativa $t)"; return 0; fi
      pgrep -x livekit > /dev/null || break   # morreu: tenta de novo
    done
    vlog "LiveKit travado/morreu (tentativa $t) - tentando de novo"
  done
  vlog "ERRO: LiveKit nao subiu apos 8 tentativas (ver $LOG/livekit.log)"
  return 1
}

case "${1:-}" in
  reiniciar) start_supervised ;;
  verificar)
    port_open && exit 0
    # da um tempo se acabou de ser iniciado por outro script
    sleep 20; port_open && exit 0
    vlog "porta 7880 sem resposta - religando o LiveKit"
    start_supervised
    ;;
  *) echo "uso: $0 reiniciar|verificar"; exit 1 ;;
esac

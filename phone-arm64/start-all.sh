#!/bin/bash
# Concord - ligar todos os servicos (dentro do Ubuntu proot)
# - [1-5] servicos base (mongo externo via Atlas, valkey, rabbit, silo, livekit)
# - [6] cloudflared quick tunnel (sem dominio - *.trycloudflare.com aleatorio)
# - [7] redescobrir URL do tunnel + reescrever config + rebuild EXT bundle
# - [8] API e demais servicos
# - [9] Caddy (LAN :8080 + HTTPS :8443)
# - [10] verificacao
#
# IMPORTANTE: execute com a sessao proot PERSISTENTE:
#   proot-distro login ubuntu -- /bin/bash -c "/root/concord/start-all.sh; exec sleep infinity"
# (ou /root/start-concord.sh da Termux home)
cd /root/concord
mkdir -p /root/logs
export PATH=/root/concord/bin/usr-local-bin:$PATH
export LD_LIBRARY_PATH=/root/concord/bin/lib:$LD_LIBRARY_PATH
set -a; . config/secrets.env; set +a
LOG=/root/logs
port_open() { (echo >/dev/tcp/127.0.0.1/$1) 2>/dev/null; }

echo "[1/10] MongoDB (Atlas, via config/Revolt.toml)..."
if grep -qE 'mongodb(\+srv)?://(127\.0\.0\.1|localhost)' config/Revolt.toml; then
  echo "  ATENCAO: a string mongodb em config/Revolt.toml aponta para localhost."
  echo "  O mongo NAO roda no celular; aponte para o MongoDB Atlas."
  exit 1
fi
echo "  string de conexao encontrada (Atlas)"

echo "[2/10] Valkey (compativel Redis)..."
port_open 6379 || valkey-server --daemonize yes --bind 127.0.0.1 --port 6379 --ignore-warnings ARM64-COW-BUG --logfile $LOG/valkey.log
for i in $(seq 1 30); do port_open 6379 && break; sleep 1; done

echo "[3/10] RabbitMQ (pode levar 30s)..."
port_open 5672 || su -s /bin/bash rabbitmq -c 'RABBITMQ_FEATURE_FLAGS=classic_mirrored_queue_version rabbitmq-server -detached'
for i in $(seq 1 60); do port_open 5672 && break; sleep 1; done
su -s /bin/bash rabbitmq -c 'rabbitmqctl list_users' 2>/dev/null | grep -q rabbituser || su -s /bin/bash rabbitmq -c 'rabbitmqctl add_user rabbituser rabbitpass'
su -s /bin/bash rabbitmq -c 'rabbitmqctl set_permissions -p / rabbituser ".*" ".*" ".*"' 2>/dev/null || true

echo "[4/10] Silo (armazenamento de arquivos)..."
port_open 9000 || MINIO_ROOT_USER=minioautumn MINIO_ROOT_PASSWORD=minioautumn MINIO_DOMAIN=minio nohup ./bin/silo server /root/data/minio > $LOG/silo.log 2>&1 &
for i in $(seq 1 30); do port_open 9000 && break; sleep 1; done
./bin/mc alias set minio http://minio:9000 minioautumn minioautumn >/dev/null 2>&1 || true
./bin/mc mb --ignore-existing minio/revolt-uploads >/dev/null 2>&1 || true

echo "[5/10] LiveKit (voz e video)..."
# IP publico da Claro e dinamico: sincroniza node_ip a cada start
# (STUN nao funciona neste provedor, ver livekit.yml).
PUB4=$(curl -4 -s -m8 https://api.ipify.org || curl -4 -s -m8 https://ifconfig.me)
if echo "$PUB4" | grep -qE '^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$'; then
  OLD4=$(grep -oE 'node_ip: *[0-9.]+' config/livekit.yml | awk '{print $2}')
  if [ "$OLD4" != "$PUB4" ]; then
    sed -i "s/node_ip: .*/node_ip: $PUB4/" config/livekit.yml
    echo "  node_ip atualizado: $OLD4 -> $PUB4"
    echo "  ATENCAO: IP publico mudou - libere $PUB4 no MongoDB Atlas (Network Access) se a API falhar."
    pkill -x livekit 2>/dev/null; sleep 1
  fi
else
  echo "  AVISO: nao consegui descobrir o IPv4 publico (node_ip mantido)"
fi
if ! port_open 7880; then
  # Em alguns boots o LiveKit morre/trava na criacao do transport (netlink
  # EINVAL no proot/Android, ligado ao estado da rota IPv6 do wlan0).
  # Supervisiona: reinicia se morrer; mata e refaz se ficar travado.
  rm -f $LOG/livekit.log
  nohup ./bin/livekit --config config/livekit.yml > $LOG/livekit.log 2>&1 &
  LK_OK=0
  for i in $(seq 1 40); do
    sleep 2
    if port_open 7880; then LK_OK=1; break; fi
    if ! pgrep -x livekit > /dev/null; then
      echo "  LiveKit morreu (tentativa $((i/5+1))) - reiniciando..."
      rm -f $LOG/livekit.log
      nohup ./bin/livekit --config config/livekit.yml > $LOG/livekit.log 2>&1 &
    elif [ $i -ge 12 ]; then
      echo "  LiveKit travado (i=$i) - matando e tentando de novo..."
      pkill -9 -x livekit; sleep 1
      rm -f $LOG/livekit.log
      nohup ./bin/livekit --config config/livekit.yml > $LOG/livekit.log 2>&1 &
    fi
  done
  [ "$LK_OK" = 1 ] || echo "  ATENCAO: LiveKit nao subiu - ver $LOG/livekit.log"
fi

echo "[6/10] Cloudflare Tunnel (trycloudflare - Claro bloqueia entrada TCP, tunnel e a saida via HTTPS de saida)..."
pgrep -x cloudflared > /dev/null || {
  # trycloudflare as vezes responde 429 (rate limit) e o cloudflared sai.
  # Logo apos o boot o QUIC (UDP 7844) pode travar sem nunca conectar
  # (URL criada mas 530 no navegador) -> forca http2 (TCP 443) e so considera
  # sucesso quando aparece "Registered tunnel connection".
  # Tenta ate 6 vezes com espera crescente.
  for t in 1 2 3 4 5 6; do
    : > $LOG/cloudflared.log
    nohup /root/concord/bin/cloudflared tunnel --protocol http2 --url http://127.0.0.1:8443 > $LOG/cloudflared.log 2>&1 &
    for i in $(seq 1 60); do
      grep -qa 'Registered tunnel connection' $LOG/cloudflared.log && break
      pgrep -x cloudflared > /dev/null || break
      sleep 1
    done
    grep -qa 'Registered tunnel connection' $LOG/cloudflared.log && { echo "  Tunnel conectado (tentativa $t)"; break; }
    echo "  Tunnel falhou (tentativa $t): $(grep -aoE 'status [0-9]+' $LOG/cloudflared.log | tail -1) - nova tentativa em $((t*20))s"
    pkill -x cloudflared 2>/dev/null
    sleep 1; pkill -9 -x cloudflared 2>/dev/null
    sleep $((t*20))
  done
}

echo "[7/10] Redescobrindo URL do tunnel e rebuildando EXT..."
NEW_URL=""
for i in $(seq 1 30); do
  NEW_URL=$(grep -aoE 'https://[a-z0-9-]+\.trycloudflare\.com' $LOG/cloudflared.log | tail -1)
  [ -n "$NEW_URL" ] && break
  sleep 1
done
if [ -z "$NEW_URL" ]; then
  echo "  AVISO: URL do tunnel nao foi descoberta ainda - usando o bundle EXT antigo."
else
  echo "  Tunnel URL: $NEW_URL"
  HOST=${NEW_URL#https://}
  # reescrever config para a nova URL
  sed -i "s|[a-z0-9-]*\.trycloudflare\.com|${HOST}|g" /root/concord/config/Revolt.toml /root/concord/config/stoat.json /root/concord/config/.env.ext /Revolt.toml /stoat.json
  sed -i "s|https://speekflow\.duckdns\.org:8443|${NEW_URL}|g" /root/concord/config/Revolt.toml /root/concord/config/stoat.json /root/concord/config/.env.ext /Revolt.toml /stoat.json
  sed -i "s|wss://speekflow\.duckdns\.org:8443|wss://${HOST}|g" /root/concord/config/Revolt.toml /root/concord/config/.env.ext /Revolt.toml
  # rebuild do bundle EXT com a nova URL
  rm -rf /root/concord/web/dist_ext /root/concord/web/dist_injected_ext
  mkdir -p /root/concord/web/dist_ext
  cp -a /root/concord/web/dist/. /root/concord/web/dist_ext/
  set -a; . /root/concord/config/.env.ext; set +a
  cd /root/concord/web && node inject.js dist_ext dist_injected_ext
  cd ../.. && sh /root/concord/rebrand-phone.sh /root/concord/web/dist_injected_ext >/dev/null
  echo "  EXT bundle atualizado para a URL do tunnel."
fi
cd /root/concord
# bundle LAN: garante o nome Concord (idempotente)
[ -d /root/concord/web/dist_injected_lan ] && sh /root/concord/rebrand-phone.sh /root/concord/web/dist_injected_lan >/dev/null

echo "[8/10] Servicos do Concord (api, eventos, arquivos)..."
port_open 14702 || nohup ./bin/api > $LOG/api.log 2>&1 &
port_open 14703 || nohup ./bin/events > $LOG/events.log 2>&1 &
port_open 14704 || nohup ./bin/autumn > $LOG/autumn.log 2>&1 &
port_open 14705 || nohup ./bin/january > $LOG/january.log 2>&1 &
port_open 14706 || nohup ./bin/gifbox > $LOG/gifbox.log 2>&1 &
port_open 8500 || nohup ./bin/voice-ingress > $LOG/voice-ingress.log 2>&1 &
pkill -x crond 2>/dev/null; pkill -x pushd 2>/dev/null
nohup ./bin/crond > $LOG/crond.log 2>&1 &
nohup ./bin/pushd > $LOG/pushd.log 2>&1 &
# cron do sistema (necessario para: DuckDNS a cada 5 min, certbot-renew, etc.)
# Sem isto, nada atualiza o DuckDNS - o arquivo /etc/cron.d/duckdns fica orfao (sem ninguem executando).
pgrep -x cron >/dev/null || nohup /usr/sbin/cron > $LOG/cron.log 2>&1 &

echo "[9/10] Caddy (LAN :8080 + EXT :8443 HTTP)..."
port_open 8080 || (cd /root/concord/config && caddy start --config Caddyfile > $LOG/caddy.log 2>&1)

echo "[10/10] Verificando servicos..."
sleep 5
# publica o link do tunnel no TXT do DuckDNS (pagina fixa + apps leem dali)
# e garante o cron que republica se o tunnel reconectar com outro link
echo '*/5 * * * * root /root/concord/publicar-link.sh > /dev/null 2>&1' > /etc/cron.d/concord-link
for i in 1 2 3; do bash /root/concord/publicar-link.sh --force && break; sleep 10; done
bash /root/concord/status.sh
echo ""
EXT_URL=$(grep -aoE 'https://[a-z0-9-]+\.trycloudflare\.com' $LOG/cloudflared.log | tail -1)
echo "EXT via tunnel (URL muda a cada restart): ${EXT_URL:-<aguardando>}"
echo "LAN (rede local): http://192.168.0.54:8080"
echo "Desligar tudo: proot-distro login ubuntu -- /root/concord/stop-all.sh"

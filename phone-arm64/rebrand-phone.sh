#!/bin/sh
# Rebrand de textos: Stoat / SpeekFlow (nome antigo) -> Concord (roda apos inject.js)
# uso: rebrand-phone.sh [dist_dir]
set -e
DIR=${1:-/root/concord/web/dist_injected}
cd "$DIR"
COUNT=0
for f in $(grep -rlE 'Stoat|SpeekFlow' . 2>/dev/null); do
    sed -i 's/Stoat/Concord/g; s/SpeekFlow/Concord/g' "$f"
    COUNT=$((COUNT+1))
done
echo "Rebrand concluido: $COUNT arquivos em $DIR."

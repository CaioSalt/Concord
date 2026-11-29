#!/bin/sh
# Rebrand: Stoat -> Concord (roda no inicio do container, apos inject.js)
set -e
cd /app/dist_injected

echo "Substituindo nome 'Stoat' -> 'Concord'..."
COUNT=0
for f in $(grep -rl 'Stoat' . 2>/dev/null); do
    sed -i 's/Stoat/Concord/g' "$f"
    COUNT=$((COUNT+1))
done
echo "$COUNT arquivos atualizados."

echo "Trocando wordmark.svg..."
cp /tmp/Concord-wordmark.svg assets/web/wordmark.svg

echo "Rebrand concluido."

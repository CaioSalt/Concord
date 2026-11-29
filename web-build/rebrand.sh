#!/bin/sh
# Rebrand de textos: Stoat -> Concord (roda apos inject.js no start)
set -e
cd /app/dist_injected

echo "Substituindo nome 'Stoat' -> 'Concord'..."
COUNT=0
for f in $(grep -rl 'Stoat' . 2>/dev/null); do
    sed -i 's/Stoat/Concord/g' "$f"
    COUNT=$((COUNT+1))
done
echo "$COUNT arquivos atualizados."
echo "Rebrand concluido."

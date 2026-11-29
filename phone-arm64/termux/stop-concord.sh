#!/data/data/com.termux/files/usr/bin/bash
# Concord - desligar
export HOME=/data/data/com.termux/files/home
export PREFIX=/data/data/com.termux/files/usr
export PATH=$PREFIX/bin:/system/bin
echo "Parando servicos do app..."
proot-distro login ubuntu -- /bin/bash /root/concord/stop-all.sh 2>&1
echo "Derrubando sessao proot persistente..."
for p in $(pgrep -f 'exec sleep infinity'); do kill -9 "$p" 2>/dev/null && echo "kill $p"; done
pkill -9 -f 'dist_injected' 2>/dev/null
sleep 2
echo "Pronto."

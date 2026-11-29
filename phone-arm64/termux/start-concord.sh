#!/data/data/com.termux/files/usr/bin/bash
# Concord - ligar (sessao proot persistente, desacoplada)
export HOME=/data/data/com.termux/files/home
export PREFIX=/data/data/com.termux/files/usr
export PATH=$PREFIX/bin:/system/bin
for p in $(pgrep -f 'start-all.sh; exec sleep infinity'; pgrep -x proot); do
    cmd=$(cat /proc/$p/cmdline 2>/dev/null | tr '\0' ' ')
    case "$cmd" in *'exec sleep infinity'*) echo "ja rodando (pid $p)"; exit 0;; esac
done
rm -f $HOME/concord-run.log
nohup setsid proot-distro login ubuntu -- /bin/bash -c "/root/concord/start-all.sh; exec sleep infinity" > $HOME/concord-run.log 2>&1 < /dev/null &
echo "start enviado (pid $!). Aguarde ~60s e use: status-concord"

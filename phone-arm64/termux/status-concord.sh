#!/data/data/com.termux/files/usr/bin/bash
# Concord - status rapido
export HOME=/data/data/com.termux/files/home
export PREFIX=/data/data/com.termux/files/usr
export PATH=$PREFIX/bin:/system/bin
proot-distro login ubuntu -- /bin/bash /root/concord/status.sh 2>&1
echo "--- log do start (ultimas linhas) ---"
tail -5 $HOME/concord-run.log 2>&1

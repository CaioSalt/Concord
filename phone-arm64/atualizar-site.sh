#!/bin/bash
# Concord - instala um build novo do site (cliente web) no celular.
# Uso (dentro do Ubuntu proot): atualizar-site.sh /caminho/webdist.tgz
#  - guarda o build atual em web/dist.anterior (para voltar se precisar)
#  - gera de novo os sites LAN e EXT (inject + rebrand), sem reiniciar servicos
set -euo pipefail
TGZ=${1:?uso: atualizar-site.sh webdist.tgz}
W=/root/concord/web
C=/root/concord/config

rm -rf $W/dist.new && mkdir -p $W/dist.new
tar -xzf "$TGZ" -C $W/dist.new
[ -f $W/dist.new/index.html ] || { echo "ERRO: build invalido"; exit 1; }

rm -rf $W/dist.anterior
mv $W/dist $W/dist.anterior
mv $W/dist.new $W/dist
echo "build novo instalado (anterior em web/dist.anterior)"

build_site() { # $1 = lan|ext
  local env=$C/.env.$1
  [ -f "$env" ] || { echo "  sem $env - pulando $1"; return; }
  ( set -a; . "$env"; set +a
    cd $W
    rm -rf dist_$1 && cp -a dist dist_$1
    node inject.js dist_$1 dist_injected_$1.new >/dev/null
    sh /root/concord/rebrand-phone.sh $W/dist_injected_$1.new >/dev/null
    rm -rf dist_injected_$1.old
    [ -d dist_injected_$1 ] && mv dist_injected_$1 dist_injected_$1.old
    mv dist_injected_$1.new dist_injected_$1
    rm -rf dist_injected_$1.old )
  echo "  site $1 atualizado"
}
build_site lan
build_site ext
echo "pronto"

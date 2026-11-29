#!/bin/sh
# Rebrand do bundle web (roda apos inject.js):
#  - textos Stoat / SpeekFlow (nome antigo) -> Concord
#  - link "Codigo-fonte" (configuracoes) e icone GitHub do login -> repo do Concord
#    (exigencia da AGPL-3.0: o codigo modificado fica disponivel aos usuarios)
#  - recalcula as revisoes do service worker (Workbox), senao o navegador de
#    quem ja abriu o app continua servindo os arquivos antigos do cache
# uso: rebrand-phone.sh [dist_dir]
set -e
DIR=${1:-/root/concord/web/dist_injected}
REPO=https://github.com/CaioSalt/Concord
cd "$DIR"
COUNT=0
for f in $(grep -rlE 'Stoat|SpeekFlow|github\.com/stoatchat["`]|github\.com/stoatchat ' . 2>/dev/null); do
    sed -i -E 's/Stoat/Concord/g; s/SpeekFlow/Concord/g; s#https://github\.com/stoatchat(["` ])#'"$REPO"'\1#g' "$f"
    COUNT=$((COUNT+1))
done
echo "Rebrand concluido: $COUNT arquivos em $DIR."

if [ -f serviceWorker.js ] && command -v node >/dev/null 2>&1; then
  node -e '
    const fs = require("fs"), crypto = require("crypto");
    const sw = fs.readFileSync("serviceWorker.js", "utf8");
    let n = 0;
    const out = sw.replace(/\{"revision":(null|"[^"]*"),"url":"([^"]+)"\}/g, (m, rev, url) => {
      let h;
      try { h = crypto.createHash("md5").update(fs.readFileSync(url)).digest("hex"); } catch { return m; }
      if (rev === JSON.stringify(h)) return m;
      n++; return `{"revision":"${h}","url":"${url}"}`;
    });
    if (n) fs.writeFileSync("serviceWorker.js", out);
    console.log(`Service worker: ${n} revisoes atualizadas.`);
  '
fi

// Descobre o endereco atual do servidor do Concord.
// O celular publica o link do tunnel no registro TXT de speekflow.duckdns.org
// (phone-arm64/publicar-link.sh); aqui lemos esse TXT via DNS-over-HTTPS.
const { net } = require("electron");

const NAME = "speekflow.duckdns.org";
const VALID = /^https:\/\/[a-z0-9-]+\.trycloudflare\.com$/;
const RESOLVERS = [
  `https://dns.google/resolve?name=${NAME}&type=TXT`,
  `https://cloudflare-dns.com/dns-query?name=${NAME}&type=TXT`,
];

async function resolveServer() {
  for (const url of RESOLVERS) {
    try {
      const res = await net.fetch(url, {
        headers: { accept: "application/dns-json" },
        cache: "no-store",
      });
      const data = await res.json();
      for (const ans of data.Answer || []) {
        const value = String(ans.data).replace(/["\\]/g, "").trim();
        if (VALID.test(value)) return value;
      }
    } catch {
      // tenta o proximo resolvedor
    }
  }
  return null;
}

// O servidor responde de verdade? (o tunnel antigo some quando o celular reinicia)
async function isAlive(serverUrl) {
  try {
    const res = await net.fetch(`${serverUrl}/api/`, { cache: "no-store" });
    return res.ok;
  } catch {
    return false;
  }
}

module.exports = { resolveServer, isAlive, VALID };

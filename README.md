<div align="center">

# Concord

Chat com servidores, canais, voz e vídeo, inspirado no Discord e hospedado por conta própria, até mesmo em um celular Android.

</div>

O Concord é uma versão modificada do **[Stoat](https://stoat.chat)** (antigo Revolt), uma plataforma de chat de código aberto. Este repositório tem tudo o que é preciso para rodar uma instância própria: o site, a configuração dos serviços e os scripts para hospedar num celular Android com Termux.

## Como usar

- **Navegador (endereço fixo):** https://caiosalt.github.io/Concord/ encontra o servidor e abre o Concord. Para abrir um convite direto, use `https://caiosalt.github.io/Concord/#/invite/CODIGO`.
- **Windows:** https://caiosalt.github.io/Concord/baixar.html (instalador `.zip`/`.exe` da última [Release](https://github.com/CaioSalt/Concord/releases), com instruções caso o navegador bloqueie).
- **Android:** app em preparação. Por enquanto, use a página acima no navegador do celular ("Adicionar à tela inicial").

O servidor roda num celular e o endereço público muda a cada reinício. O celular publica o endereço atual no registro TXT de `speekflow.duckdns.org` ([phone-arm64/publicar-link.sh](phone-arm64/publicar-link.sh)). A página e os apps leem esse registro e se conectam sozinhos.

| Pasta | O que é |
| --- | --- |
| [docs/](docs/) | Página fixa (GitHub Pages) que redireciona para o servidor atual |
| [desktop/](desktop/) | App de Windows (Electron): barra de título própria, bandeja, iniciar com o Windows, compartilhar tela |
| [android/](android/) | App Android (WebView): microfone e câmera para chamadas, envio de arquivos |
| [phone-arm64/](phone-arm64/) | Servidor rodando no celular (Termux + Ubuntu proot) |

## Publicar uma versão nova

- **Site (tudo o que aparece dentro do app):** compile o `web-build` e instale no celular com [phone-arm64/atualizar-site.sh](phone-arm64/atualizar-site.sh). Quem estiver usando recebe ao fechar e abrir o Concord.
- **App de Windows:** suba o número da versão com uma tag. O GitHub compila e publica a Release sozinho:

  ```
  git tag -a v1.0.3 -m "o que mudou"
  git push origin v1.0.3
  ```

  Quem tem o app a partir da v1.0.2 recebe a atualização sozinho: o Concord baixa em segundo plano e pergunta se pode reiniciar (ou instala ao fechar). Na bandeja tem **Procurar atualizações**.

## Créditos

O Concord só existe por causa do trabalho da equipe e da comunidade do **Stoat / Revolt**. Todo o crédito pelo app em si (servidor, site, voz e vídeo) é deles:

| Parte | Projeto original | Licença |
| --- | --- | --- |
| Base deste repositório (configuração self-hosted) | [stoatchat/self-hosted](https://github.com/stoatchat/self-hosted) | AGPL-3.0 |
| Site (cliente web, em `web-build/`) | [stoatchat/for-web](https://github.com/stoatchat/for-web) | AGPL-3.0 |
| Servidor (API, eventos, arquivos, proxy, gifbox, crond, pushd) | [stoatchat/stoatchat](https://github.com/stoatchat/stoatchat) | AGPL-3.0 |

Os programas do servidor usados no celular foram compilados para ARM64 a partir do **stoatchat v0.16.2**. O código-fonte deles é o do projeto original, nessa versão.

Também são usados: [LiveKit](https://github.com/livekit/livekit) (voz e vídeo), [Caddy](https://github.com/caddyserver/caddy), [Valkey](https://github.com/valkey-io/valkey), [RabbitMQ](https://github.com/rabbitmq/rabbitmq-server), Silo (derivado do [MinIO](https://github.com/minio/minio)), [cloudflared](https://github.com/cloudflare/cloudflared) e [Termux](https://github.com/termux/termux-app), cada um com a sua licença.

O README original do Stoat self-hosted, com o guia de instalação via Docker, está em [README.upstream.md](README.upstream.md).

## O que o Concord muda

- **Nome e visual:** Stoat → Concord nos textos e no logo ([branding/](branding/), [phone-arm64/rebrand-phone.sh](phone-arm64/rebrand-phone.sh)).
- **Link de código-fonte:** o item "Código-fonte" das configurações e o ícone do GitHub na tela de login apontam para este repositório.
- **Hospedagem em celular** ([phone-arm64/](phone-arm64/)): roda tudo num Android com Termux e Ubuntu (proot), sem root:
  - inicia sozinho quando o celular liga;
  - mantém o Termux ativo para o Android não fechar o servidor;
  - acesso externo por túnel da Cloudflare, para operadoras que bloqueiam conexões de entrada;
  - atualiza sozinho o IP do LiveKit quando o IP público muda.
- **E-mail** ([phone-arm64/configurar-email.ps1](phone-arm64/configurar-email.ps1)): recuperação de senha e verificação de conta via Gmail.

Detalhes de funcionamento e recuperação: [phone-arm64/AUTO-RESTART.md](phone-arm64/AUTO-RESTART.md).

## Licença

Assim como o projeto original, o Concord é distribuído sob a **GNU Affero General Public License v3.0** ([LICENSE](LICENSE)).

Pela AGPL, quem usa o Concord pela rede tem direito ao código-fonte da versão que está rodando. Ele está neste repositório, e o próprio app tem um link para cá, em **Configurações → Código-fonte**.

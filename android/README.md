# Concord para Android

App Android (WebView) que encontra o servidor atual do Concord pelo registro TXT
de `speekflow.duckdns.org` e abre o site, com microfone/câmera para chamadas,
envio de arquivos e links externos no navegador.

É compilado pelo GitHub Actions ([.github/workflows/apps.yml](../.github/workflows/apps.yml)),
então não precisa de Android Studio no PC. O APK sai na página de Releases.

## Assinatura fixa (opcional, recomendado)

Sem configuração, cada build é assinado com uma chave temporária. O app funciona,
mas para **atualizar** é preciso desinstalar a versão anterior.

Para atualizar por cima, crie uma chave uma vez (precisa do Java/keytool):

```
keytool -genkeypair -v -keystore concord.jks -alias concord -keyalg RSA -keysize 2048 -validity 10000
```

e cadastre em *Settings → Secrets and variables → Actions* do repositório:

| Secret | Valor |
| --- | --- |
| `ANDROID_KEYSTORE_BASE64` | conteúdo de `concord.jks` em base64 |
| `ANDROID_KEYSTORE_PASSWORD` | senha do keystore |
| `ANDROID_KEY_ALIAS` | `concord` |
| `ANDROID_KEY_PASSWORD` | senha da chave |

Guarde o `concord.jks` fora do git. Se perder, os próximos APKs não atualizam por cima.

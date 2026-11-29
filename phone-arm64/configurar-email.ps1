#!/usr/bin/env pwsh
<#
  configurar-email.ps1 - liga o envio de e-mail do Concord (recuperar senha,
  verificar conta) usando uma conta Gmail com "senha de app".

  Pre-requisitos:
    1. Verificacao em 2 etapas ligada na conta Google.
    2. Senha de app criada em https://myaccount.google.com/apppasswords
       (16 letras; os espacos podem ser colados junto, o script remove).
    3. Celular conectado no ADB.

  Uso:  .\configurar-email.ps1
  A senha e digitada aqui, escondida, e vai direto para o celular via adb
  (nao fica salva no PC nem no git).
#>
$ErrorActionPreference = 'Stop'
$OutputEncoding = New-Object System.Text.UTF8Encoding $false
$Adb     = Join-Path $PSScriptRoot '..\adb\platform-tools\adb.exe'
$TermuxB = '/data/data/com.termux/files/usr/bin/bash'

$state = (& $Adb get-state 2>$null)
if ($state -ne 'device') { Write-Host "Celular nao conectado no ADB (estado: '$state'). Reconecte o cabo e aceite a depuracao USB."; exit 1 }

$email = (Read-Host 'Gmail que vai enviar os e-mails (ex: concord.app@gmail.com)').Trim()
if ($email -notmatch '^[^@\s"]+@[^@\s"]+\.[^@\s"]+$') { Write-Host 'E-mail invalido.'; exit 1 }
$sec   = Read-Host 'Senha de app (16 letras)' -AsSecureString
$bstr  = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($sec)
try { $pass = [Runtime.InteropServices.Marshal]::PtrToStringBSTR($bstr) -replace '\s', '' }
finally { [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($bstr) }
if ($pass -notmatch '^[A-Za-z0-9]{16}$') { Write-Host 'A senha de app deve ter 16 letras (sem contar espacos).'; exit 1 }

# Script executado dentro do Termux. Valores passam como variaveis no stdin.
$remote = @"
true
export HOME=/data/data/com.termux/files/home PREFIX=/data/data/com.termux/files/usr
export PATH=`$PREFIX/bin:/system/bin
RF=`$PREFIX/var/lib/proot-distro/containers/ubuntu/rootfs
SMTP_USER='$email'
SMTP_PASS='$pass'
BLOCK=`$(printf '[api.smtp]\nhost = "smtp.gmail.com"\nusername = "%s"\npassword = "%s"\nfrom_address = "Concord <%s>"\nport = 465\nuse_tls = true\nuse_starttls = false\n' "`$SMTP_USER" "`$SMTP_PASS" "`$SMTP_USER")
unset SMTP_PASS
N=0
for f in `$RF/root/concord/config/Revolt.toml `$RF/Revolt.toml `$RF/root/concord/Revolt.toml; do
  [ -f "`$f" ] && [ ! -L "`$f" ] || continue
  # remove bloco [api.smtp] antigo (ate a proxima tabela) e adiciona o novo
  awk 'BEGIN{s=0} /^\[api\.smtp\]/{s=1;next} s&&/^\[/{s=0} !s' "`$f" > "`$f.tmp"
  printf '\n%s\n' "`$BLOCK" >> "`$f.tmp"
  cat "`$f.tmp" > "`$f"; rm -f "`$f.tmp"; chmod 600 "`$f"
  N=`$((N+1)); echo "  configurado: `${f#`$RF}"
done
[ `$N -gt 0 ] || { echo 'ERRO: nenhum Revolt.toml encontrado'; exit 1; }
echo 'Reiniciando a API...'
proot-distro login ubuntu -- /bin/bash -c 'pkill -x api; sleep 2'
nohup setsid proot-distro login ubuntu -- /bin/bash -c 'cd /root/concord; export PATH=/root/concord/bin/usr-local-bin:`$PATH LD_LIBRARY_PATH=/root/concord/bin/lib; set -a; . config/secrets.env; set +a; exec ./bin/api > /root/logs/api.log 2>&1' > /dev/null 2>&1 < /dev/null &
for i in `$(seq 1 30); do sleep 3; curl -s -m3 http://127.0.0.1:8080/api/ | grep -q '"email":true' && { echo 'OK: e-mail ligado na API.'; exit 0; }; done
echo 'AVISO: a API nao confirmou "email":true. Ultimas linhas do log:'
proot-distro login ubuntu -- /bin/bash -c 'tail -5 /root/logs/api.log'
"@

Write-Host 'Enviando configuracao para o celular...'
# (a 1a linha "true" absorve o BOM do PowerShell; ignore "true: command not found")
$remote | & $Adb shell "run-as com.termux $TermuxB -s"
Remove-Variable pass, remote -ErrorAction SilentlyContinue

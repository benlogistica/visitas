# =============================================================================
#  auto_publicar.ps1  -  Sprint 9.32.500
# =============================================================================
#  Fica rodando escondido. Quando aparece o arquivo "publicar.pedido" nesta
#  pasta (o Claude cria quando termina e testa uma versao), roda o
#  commit_rapido.bat sozinho e grava o resultado em "publicar.status".
#
#  - So publica quando existe o pedido: nada sobe no meio de um trabalho.
#  - O commit_rapido continua validando o index.html antes de subir.
#  - Log completo em %LOCALAPPDATA%\BN-AutoPublicar\auto_publicar.log
#
#  Instalar:    instalar_auto_publicar.bat   (uma vez so)
#  Desinstalar: desinstalar_auto_publicar.bat
# =============================================================================

$ErrorActionPreference = 'Continue'
$pasta  = Split-Path -Parent $MyInvocation.MyCommand.Path
$pedido = Join-Path $pasta 'publicar.pedido'
$status = Join-Path $pasta 'publicar.status'
$logDir = Join-Path $env:LOCALAPPDATA 'BN-AutoPublicar'
New-Item -ItemType Directory -Force -Path $logDir | Out-Null
$log = Join-Path $logDir 'auto_publicar.log'

# Um so por vez: se ja tem um rodando, este sai.
$novo = $false
$trava = New-Object System.Threading.Mutex($true, 'BN_AutoPublicar_Unico', [ref]$novo)
if (-not $novo) { exit 0 }

"[$(Get-Date -Format s)] vigia iniciado em $pasta" | Add-Content $log

while ($true) {
    try {
        if (Test-Path $pedido) {
            Start-Sleep -Seconds 3                     # deixa terminar de gravar os arquivos
            Remove-Item $pedido -Force -ErrorAction SilentlyContinue
            Set-Location $pasta
            "[$(Get-Date -Format s)] pedido recebido, publicando..." | Add-Content $log
            # "< nul": se der erro, o "pause" do commit_rapido nao fica esperando tecla
            $saida  = & cmd.exe /c "commit_rapido.bat < nul 2>&1"
            $codigo = $LASTEXITCODE
            $saida | Add-Content $log
            $versao = ''
            $linha = Select-String -Path (Join-Path $pasta 'index.html') -Pattern "APP_VERSION: '([^']+)'" | Select-Object -First 1
            if ($linha) { $versao = $linha.Matches[0].Groups[1].Value }
            $res = if ($codigo -eq 0) { 'ok' } else { 'erro' }
            $fim = ($saida | Select-Object -Last 12) -join "`r`n"
            "$res|$versao|$(Get-Date -Format s)|$codigo`r`n$fim" | Set-Content $status -Encoding UTF8
            "[$(Get-Date -Format s)] resultado: $res ($versao)" | Add-Content $log
        }
    } catch {
        "[$(Get-Date -Format s)] falha: $_" | Add-Content $log
    }
    Start-Sleep -Seconds 10
}

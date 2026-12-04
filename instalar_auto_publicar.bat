@echo off
REM ===========================================================================
REM  instalar_auto_publicar.bat  -  Sprint 9.32.500  (rodar UMA vez)
REM ===========================================================================
REM  Liga a publicacao automatica: o vigia (auto_publicar.ps1) passa a rodar
REM  escondido sempre que voce entrar no Windows. Quando o Claude terminar e
REM  testar uma versao, ele deixa um pedido na pasta e o vigia roda o
REM  commit_rapido sozinho.
REM  Para desligar: desinstalar_auto_publicar.bat
REM ===========================================================================
setlocal
cd /d "%~dp0"
title Instalar publicacao automatica - B^&N Logistica

echo.
echo  Instalando a publicacao automatica...
echo.

schtasks /Create /TN "BN Auto Publicar" /SC ONLOGON /RL LIMITED /F ^
  /TR "powershell.exe -NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File \"%~dp0auto_publicar.ps1\"" >nul
if errorlevel 1 (
    echo  [ERRO] Nao consegui criar a tarefa no Agendador do Windows.
    echo         Tente clicar com o botao direito e "Executar como administrador".
    pause
    exit /b 1
)

REM Comeca a rodar agora, sem precisar sair e entrar no Windows
start "" /min powershell.exe -NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File "%~dp0auto_publicar.ps1"

echo  [OK] Pronto. A publicacao automatica esta ligada.
echo.
echo       - Roda escondida e liga sozinha toda vez que voce entra no Windows.
echo       - So publica quando o Claude deixa o pedido (depois de testar).
echo       - O commit_rapido.bat continua funcionando normal, se quiser usar.
echo.
echo  Fechando...
timeout /t 8 >nul
exit /b 0

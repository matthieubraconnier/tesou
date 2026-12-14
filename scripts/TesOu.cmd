@echo off
setlocal
title TesOu - Sauvegarde de la signature
echo TesOu - Preparation locale de la signature Android
echo.
echo Utilisez votre PC personnel et un support externe chiffre.
echo Preparez votre gestionnaire de mots de passe.
echo Desactivez l'historique et la synchronisation du presse-papiers.
echo Aucun envoi vers GitHub ne sera effectue.
echo.
choice /C ON /N /M "Preparer ou reprendre la sauvegarde ? [O/N] "
if errorlevel 2 exit /b 0
if not errorlevel 1 exit /b 1
"%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -STA -ExecutionPolicy RemoteSigned -File "%~dp0Prepare-TesOu.ps1" -ChooseBackup
if errorlevel 1 (
  echo Preparation interrompue. Conservez le dossier TesOu-Signature.
  echo Si Windows bloque le script, ne desactivez pas ses protections.
  pause
  exit /b 1
)
echo Sauvegarde locale terminee. Conservez la copie et le mot de passe separement.
pause

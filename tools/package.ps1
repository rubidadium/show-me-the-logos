param([Parameter(Mandatory=$true)][string]$Binary, [Parameter(Mandatory=$true)][string]$OutputDir)
$ErrorActionPreference = 'Stop'
$source = [IO.File]::ReadAllText((Join-Path $PSScriptRoot '..\installer\Setup.ps1'))
$notice = [IO.File]::ReadAllText((Join-Path $PSScriptRoot '..\VISE-LICENSE.txt'))
$source = "<#`r`nIncludes VISE SDK/thread-coordination code under this notice:`r`n"+$notice+"`r`n#>`r`n"+$source
$null = New-Item -ItemType Directory -Path $OutputDir -Force
foreach ($action in @('Install','Uninstall')) {
    $header = @'
@echo off
setlocal EnableExtensions DisableDelayedExpansion
title Show Me The Logos - ACTION
set "SMTL_SCRIPT=%~f0"
set "SMTL_ACTION=ACTION"
set "PSModulePath="
"%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -ExecutionPolicy Bypass -Command "$ErrorActionPreference='Stop'; try { $s=[IO.File]::ReadAllText($env:SMTL_SCRIPT); $m='#__SMTL_'+'PS_START__'; $i=$s.IndexOf($m); if($i -lt 0){throw 'Setup payload is missing.'}; . ([scriptblock]::Create($s.Substring($i+$m.Length))); Invoke-SmtlSetup -Action $env:SMTL_ACTION -PackageDir ([IO.Path]::GetDirectoryName($env:SMTL_SCRIPT)) -TargetPath $env:SMTL_TARGET; exit 0 } catch { Write-Host ('ERROR: '+$_.Exception.Message) -ForegroundColor Red; exit 1 }"
set "SMTL_EXIT=%ERRORLEVEL%"
echo.
if not "%SMTL_NO_PAUSE%"=="1" pause
exit /b %SMTL_EXIT%
#__SMTL_PS_START__
'@
    [IO.File]::WriteAllText((Join-Path $OutputDir "$action.cmd"),
        ($header.Replace('ACTION',$action)+"`r`n"+$source).Replace("`r`n","`n").Replace("`n","`r`n"),[Text.Encoding]::ASCII)
}
Copy-Item -LiteralPath $Binary -Destination (Join-Path $OutputDir 'show-me-the-logos.asi') -Force
Compress-Archive -LiteralPath $OutputDir -DestinationPath ($OutputDir+'.zip') -Force
Write-Host "Package ready: $OutputDir"

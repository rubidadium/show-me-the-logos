# Explicit integration test: writes only a newly created project/build fixture.
# Uses the actual latest VISE download and official installer, never a real runner.
param([switch]$Online)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
$project=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
. (Join-Path $project 'installer\Setup.ps1')
$root=Join-Path $project ('build\setup-integration-'+[guid]::NewGuid().ToString('N'))
$null=[IO.Directory]::CreateDirectory($root)
try {
    $release=Get-Content -LiteralPath (Join-Path $project 'build\vise-latest-release.json') -Raw | ConvertFrom-Json
    $asset=@($release.assets | Where-Object name -Match '^VISE-Runner-Bundle-.+-windows-x64\.zip$')[0]
    $archive=Join-Path $project 'build\VISE-latest-windows-x64.zip'
    if ($Online) {
        $latest=Get-LatestViseRelease
        $archive=Join-Path $root 'download.zip'
        Receive-ViseBundle $latest.Url $archive $latest.Size
        if ((Get-FileHash -LiteralPath $archive).Hash -ine $latest.Hash) { throw 'Online digest mismatch' }
        Write-Host "PASS: live release query, streaming download, progress, SHA-256 ($($latest.Version))."
    } elseif ((Get-FileHash -LiteralPath $archive).Hash -ine $asset.digest.Substring(7)) { throw 'Cached bundle digest mismatch' }
    $bundle=Expand-ViseBundle $archive (Join-Path $root 'extracted')
    $target=Join-Path $root "release [fixture] & O'Brien 100%"
    $null=[IO.Directory]::CreateDirectory($target)
    [IO.File]::WriteAllText((Join-Path $target 'vodka.exe'),'fixture: never executed')
    [IO.File]::WriteAllText((Join-Path $target 'xinput1_4.dll'),'preexisting unrelated proxy')
    $null=[IO.Directory]::CreateDirectory((Join-Path $target 'plugins'))
    [IO.File]::WriteAllText((Join-Path $target 'plugins\other.asi'),'keep other mod')
    Invoke-OfficialViseInstaller $bundle $target
    if ((Get-ViseState $target) -ne 'Installed') { throw 'Official installer did not finish' }
    if ([IO.File]::ReadAllText((Join-Path $target 'plugins\other.asi')) -ne 'keep other mod') { throw 'Other mod was changed' }
    $proxyBackups=@(Get-ChildItem -LiteralPath $target -Filter 'xinput1_4.dll.pre-vise.bak*')
    if (!$proxyBackups.Count -or [IO.File]::ReadAllText($proxyBackups[0].FullName) -ne 'preexisting unrelated proxy') { throw 'Proxy backup missing' }
    Write-Host 'PASS: real official VISE install into fixture; spaces, brackets, apostrophe, ampersand, percent; existing proxy backup and other mod preserved.'
    # Use the generated CMD launchers, not just their source functions.
    $package=Join-Path $project 'dist\show-me-the-logos-0.1.1-dev'
    $wrapperPackage=Join-Path $root "package [cmd] & O'Brien 100%"
    $null=[IO.Directory]::CreateDirectory($wrapperPackage)
    Copy-Item -LiteralPath (Join-Path $package 'Install.cmd'),(Join-Path $package 'Uninstall.cmd'),(Join-Path $package 'show-me-the-logos.asi') -Destination $wrapperPackage
    function Run-Wrapper([string]$File,[string]$TargetPath,[int]$ExpectedExit=0) {
        $info=New-Object Diagnostics.ProcessStartInfo
        $info.FileName=$env:ComSpec; $info.Arguments='/d /c '+$File; $info.WorkingDirectory=$wrapperPackage
        $info.UseShellExecute=$false; $info.CreateNoWindow=$true; $info.RedirectStandardOutput=$true; $info.RedirectStandardError=$true
        $info.EnvironmentVariables['SMTL_TARGET']=$TargetPath
        $info.EnvironmentVariables['SMTL_NO_PAUSE']='1'
        $proc=New-Object Diagnostics.Process; $proc.StartInfo=$info; $null=$proc.Start()
        try {
            $stdout=$proc.StandardOutput.ReadToEndAsync(); $stderr=$proc.StandardError.ReadToEndAsync()
            if (!$proc.WaitForExit(30000)) { $proc.Kill(); throw 'CMD wrapper timed out' }
            $out=$stdout.Result; $err=$stderr.Result
            if ($proc.ExitCode -ne $ExpectedExit) { throw "CMD wrapper failed ($($proc.ExitCode)): $out $err" }
            Write-Host $out
        } finally { $proc.Dispose() }
    }
    Run-Wrapper 'Install.cmd' (Join-Path $root 'missing folder') 1
    # Never stop a player's game for a test. A running VODKA correctly blocks setup.
    if (@(Get-Process -Name vodka -ErrorAction SilentlyContinue).Count) {
        Run-Wrapper 'Install.cmd' $target 1
        Write-Host 'PASS: packaged CMD refuses while VODKA is running; install/uninstall wrappers need a later closed-runner test.'
    } else {
        Run-Wrapper 'Install.cmd' $target
        $installed=Join-Path (Get-PluginFolder $target) 'show-me-the-logos.asi'
        if (!(Test-Path -LiteralPath $installed)) { throw 'Packaged installer did not copy the plugin' }
        Run-Wrapper 'Uninstall.cmd' $target
        if (Test-Path -LiteralPath $installed) { throw 'Packaged uninstaller left plugin installed' }
        if ((Get-ViseState $target) -ne 'Installed') { throw 'Packaged uninstaller removed VISE' }
        Write-Host 'PASS: actual Install.cmd and Uninstall.cmd, standalone three-file package, special characters, VISE preserved.'
    }
    Write-Host 'PASS: setup integration completed without launching a runner or touching an installed game.'
} finally {
    $resolved=[IO.Path]::GetFullPath($root)
    $allowed=[IO.Path]::GetFullPath((Join-Path $project 'build')).TrimEnd('\')+'\'
    if (!$resolved.StartsWith($allowed,[StringComparison]::OrdinalIgnoreCase) -or [IO.Path]::GetFileName($resolved) -notmatch '^setup-integration-[0-9a-f]{32}$') { throw 'Refusing unsafe fixture cleanup' }
    Remove-Item -LiteralPath $resolved -Recurse -Force
}

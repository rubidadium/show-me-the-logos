# Source for the PowerShell payload embedded in Install.cmd and Uninstall.cmd.
# Windows PowerShell 5.1; no downloaded helper scripts or Python dependency.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$script:PluginName = 'show-me-the-logos.asi'
$script:LegacyName = 'DistrictNotificationReplay.asi'
$script:LegacyHashes = @('99848ed0bf0d3cb307d1692cf7441b414c5853cb05fbb501b383226355bebcdd')

function Resolve-VodkaFolder([string]$RawPath) {
    if ([string]::IsNullOrWhiteSpace($RawPath)) { return $null }
    $path = $RawPath.Trim()
    if ($path.StartsWith('& ')) { $path = $path.Substring(2).Trim() }
    if ($path.Length -ge 2 -and (($path[0] -eq '"' -and $path[-1] -eq '"') -or
        ($path[0] -eq "'" -and $path[-1] -eq "'"))) { $path = $path.Substring(1,$path.Length-2) }
    try {
        $path = [IO.Path]::GetFullPath($path)
        if ([IO.File]::Exists($path) -and [IO.Path]::GetFileName($path) -ieq 'vodka.exe') { $path = [IO.Path]::GetDirectoryName($path) }
        if ([IO.Directory]::Exists($path) -and [IO.File]::Exists((Join-Path $path 'vodka.exe'))) { return $path }
    } catch { }
    return $null
}
function Find-VodkaFolders([string]$PackageDir) {
    $candidates = New-Object 'Collections.Generic.List[string]'
    foreach ($base in @($PackageDir,[IO.Path]::GetDirectoryName($PackageDir),(Get-Location).Path)) {
        if ($base) { $candidates.Add($base) }
    }
    foreach ($base in @($env:LOCALAPPDATA,$env:APPDATA)) {
        if (!$base) { continue }
        $launcher = Join-Path $base 'AmericasLauncher'
        $sources = @((Join-Path $launcher 'sources'))
        try {
            $cfg = Get-Content -LiteralPath (Join-Path $launcher 'config.json') -Raw | ConvertFrom-Json
            if ($cfg.PSObject.Properties['CustomRunnersDir'] -and $cfg.CustomRunnersDir) {
                $sources += Join-Path ([string]$cfg.CustomRunnersDir) 'sources'
            }
        } catch { }
        foreach ($root in $sources) {
            $candidates.Add((Join-Path $root 'vodka\target\release'))
            $candidates.Add((Join-Path $root 'vodka\target\x86_64-pc-windows-msvc\release'))
        }
    }
    if ($env:APPDATA) {
        try {
            $cfg = Get-Content -LiteralPath (Join-Path $env:APPDATA 'app.skuza.vodka\launcher-config.json') -Raw | ConvertFrom-Json
            $candidates.Add([string]$cfg.paths.larpExe)
        } catch { }
    }
    foreach ($p in @(Get-Process -Name vodka -ErrorAction SilentlyContinue)) {
        try { if ($p.Path) { $candidates.Add($p.Path) } } catch { }
    }
    @($candidates | ForEach-Object { Resolve-VodkaFolder $_ } | Where-Object { $_ } | Sort-Object -Unique)
}
function Select-VodkaFolder([string]$PackageDir,[string]$TargetPath) {
    if ($TargetPath) {
        $folder = Resolve-VodkaFolder $TargetPath
        if (!$folder) { throw 'The selected folder must contain vodka.exe.' }
        return $folder
    }
    $found = @(Find-VodkaFolders $PackageDir)
    if ($found.Count -eq 1) { Write-Host "Found VODKA: $($found[0])"; return $found[0] }
    if ($found.Count -gt 1) {
        Write-Host 'Multiple VODKA installations were found:'
        for ($i=0;$i -lt $found.Count;$i++) { Write-Host "  $($i+1). $($found[$i])" }
        $choice = Read-Host 'Enter a number, or press Enter to supply a folder'
        $number = 0
        if ([int]::TryParse($choice,[ref]$number) -and $number -ge 1 -and $number -le $found.Count) { return $found[$number-1] }
    }
    while ($true) {
        Write-Host 'Drag your VODKA release folder (the one containing vodka.exe) into this window.'
        $raw = Read-Host 'Press Enter after the path, or enter Q to cancel'
        if ($raw -ieq 'q' -or [string]::IsNullOrWhiteSpace($raw)) { throw 'Setup cancelled.' }
        $folder = Resolve-VodkaFolder $raw
        if ($folder) { return $folder }
        Write-Host 'vodka.exe was not found there. Please choose its folder.' -ForegroundColor Yellow
    }
}
function Assert-VodkaClosed {
    if (@(Get-Process -Name vodka -ErrorAction SilentlyContinue).Count) {
        throw 'Close VODKA and the game completely, then run this script again. Do not use Plugin reload.'
    }
}
function Get-ConfiguredFolder([string]$Target,[string]$Key,[string]$Default) {
    $value = $Default; $section = ''
    $ini = Join-Path $Target 'vise.ini'
    if ([IO.File]::Exists($ini)) {
        foreach ($line in [IO.File]::ReadAllLines($ini)) {
            if ($line -match '^\s*\[([^]]+)\]') { $section = $Matches[1]; continue }
            if ($section -ieq 'vise' -and $line -match ('^\s*'+[regex]::Escape($Key)+'\s*=\s*(.*)$')) {
                $value = $Matches[1].Trim()
                if ($value.StartsWith('"') -or $value.StartsWith("'")) {
                    $quote = $value[0]; $end = $value.IndexOf($quote,1)
                    if ($end -lt 1) { throw "Invalid $Key in vise.ini." }
                    $value = $value.Substring(1,$end-1)
                } else { $value = ($value -split '[;#]',2)[0].Trim() }
            }
        }
    }
    if (!$value) { throw "VISE $Key is empty." }
    if (![IO.Path]::IsPathRooted($value)) { $value = Join-Path $Target $value }
    return [IO.Path]::GetFullPath($value)
}
function Get-PluginFolder([string]$Target) { Get-ConfiguredFolder $Target 'plugins_dir' 'plugins' }
function Get-ViseState([string]$Target) {
    $core = [IO.File]::Exists((Join-Path $Target 'vise_core.dll'))
    $proxy = [IO.File]::Exists((Join-Path $Target 'xinput1_4.dll'))
    $profiles = Get-ConfiguredFolder $Target 'profiles_dir' 'profiles'
    $profile = [IO.File]::Exists((Join-Path $profiles '1.0.2.1.json'))
    $natives = [IO.File]::Exists((Join-Path $profiles 'natives.1.0.2.1.json'))
    if ($core -and $proxy -and $profile -and $natives) { return 'Installed' }
    if ($core -or [IO.File]::Exists((Join-Path $Target 'vise-bundle.json')) -or
        [IO.File]::Exists((Join-Path $Target 'vise_core.dll.off'))) { return 'Incomplete' }
    return 'Missing'
}
function Get-LatestViseRelease {
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
    $release = Invoke-RestMethod -Uri 'https://api.github.com/repos/letilav0/VISE/releases/latest' -TimeoutSec 30 -Headers @{
        'User-Agent'='Show-Me-The-Logos-Setup'; 'Accept'='application/vnd.github+json'
    }
    $assets = @($release.assets | Where-Object { $_.name -match '^VISE-Runner-Bundle-[0-9][A-Za-z0-9._-]*-windows-x64\.zip$' })
    if ($assets.Count -ne 1) { throw 'The latest VISE release has no unique Windows x64 runner bundle. Use the official VISE installer manually.' }
    $asset = $assets[0]
    if ($asset.browser_download_url -notmatch '^https://github\.com/letilav0/VISE/releases/download/[^/]+/[^/]+\.zip$' -or
        !$asset.PSObject.Properties['digest'] -or $asset.digest -notmatch '^sha256:[0-9a-fA-F]{64}$') {
        throw 'The official release has no usable download URL or SHA-256 digest. No files have been installed.'
    }
    [pscustomobject]@{ Version=$release.tag_name; Url=$asset.browser_download_url; Hash=$asset.digest.Substring(7); Size=[long]$asset.size }
}
function Receive-ViseBundle([string]$Url,[string]$Destination,[long]$Size) {
    $request = [Net.HttpWebRequest]::Create($Url)
    $request.UserAgent = 'Show-Me-The-Logos-Setup'; $request.Timeout=30000; $request.ReadWriteTimeout=30000
    $response=$null; $inputStream=$null; $outputStream=$null
    try {
        $response=$request.GetResponse()
        if ($response.ResponseUri.Scheme -ne 'https') { throw 'VISE download redirected away from HTTPS.' }
        $length = $response.ContentLength
        if ($length -le 0) { $length=$Size }
        $inputStream=$response.GetResponseStream()
        $outputStream=[IO.File]::Create($Destination)
        $buffer=New-Object byte[] 65536; $received=0L
        while (($count=$inputStream.Read($buffer,0,$buffer.Length)) -gt 0) {
            $outputStream.Write($buffer,0,$count); $received+=$count
            $percent = if ($length -gt 0) { [Math]::Min(100,[int](100.0*$received/$length)) } else { -1 }
            Write-Progress -Id 1 -Activity 'Downloading latest VISE' -Status ("{0:N1} MB downloaded" -f ($received/1MB)) -PercentComplete $percent
            if ($received -gt 512MB) { throw 'VISE bundle exceeds the supported download size.' }
        }
        if ($Size -gt 0 -and $received -ne $Size) { throw 'VISE download is incomplete; please retry.' }
    } finally {
        if ($outputStream) { $outputStream.Dispose() }; if ($inputStream) { $inputStream.Dispose() }; if ($response) { $response.Dispose() }
        Write-Progress -Id 1 -Activity 'Downloading latest VISE' -Completed
    }
}
function Expand-ViseBundle([string]$Archive,[string]$Destination) {
    Add-Type -AssemblyName System.IO.Compression
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $null=[IO.Directory]::CreateDirectory($Destination)
    $root=[IO.Path]::GetFullPath($Destination).TrimEnd('\')+'\'
    $zip=[IO.Compression.ZipFile]::OpenRead($Archive)
    $seen=New-Object 'Collections.Generic.HashSet[string]' ([StringComparer]::OrdinalIgnoreCase)
    try {
        $total=0L
        foreach ($entry in $zip.Entries) {
            $name=$entry.FullName.Replace('/','\')
            $total+=$entry.Length
            if ($total -gt 512MB -or $zip.Entries.Count -gt 10000 -or $name.Contains(':') -or
                [IO.Path]::IsPathRooted($name) -or $name -match '(^|\\)\.\.(\\|$)' -or
                (($entry.ExternalAttributes -shr 16) -band 0xf000) -eq 0xa000) { throw 'Unsafe or unsupported VISE archive entry.' }
            $dest=[IO.Path]::GetFullPath((Join-Path $Destination $name))
            if (!$dest.StartsWith($root,[StringComparison]::OrdinalIgnoreCase) -or !$seen.Add($dest)) { throw 'Unsafe or duplicate VISE archive path.' }
            if ($name.EndsWith('\')) { $null=[IO.Directory]::CreateDirectory($dest); continue }
            $null=[IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($dest))
            [IO.Compression.ZipFileExtensions]::ExtractToFile($entry,$dest,$false)
        }
    } finally { $zip.Dispose() }
    $manifests=@(Get-ChildItem -LiteralPath $Destination -Filter vise-bundle.json -Recurse -File)
    if ($manifests.Count -ne 1) { throw 'VISE bundle layout is not recognized.' }
    $bundle=$manifests[0].DirectoryName
    $manifest=Get-Content -LiteralPath $manifests[0].FullName -Raw | ConvertFrom-Json
    if ($manifest.schema -ne 'vise.bundle_manifest.v1' -or $manifest.platform -ne 'windows-x64' -or
        $manifest.target_build -ne '1.0.2.1' -or $manifest.core_library -ne 'vise_core.dll' -or $manifest.entry_proxy -ne 'xinput1_4.dll') {
        throw 'Latest VISE bundle does not support this game/build layout.'
    }
    foreach ($file in @('Install-VISE.cmd','vise_core.dll','xinput1_4.dll','SHA256SUMS.txt')) {
        if (![IO.File]::Exists((Join-Path $bundle $file))) { throw "VISE bundle is missing $file." }
    }
    return $bundle
}
function Invoke-OfficialViseInstaller([string]$Bundle,[string]$Target) {
    # Invoke the verified official CMD's PowerShell payload in an isolated process.
    # Paths travel in environment variables, never as interpolated shell code.
    $bootstrap = @'
$ErrorActionPreference='Stop'
try {
    $src=[IO.File]::ReadAllText($env:VISE_SCRIPT_PATH)
    $marker='#__VISE_'+'PS_START__'
    $index=$src.IndexOf($marker)
    if($index -lt 0){throw 'Official VISE installer format is not supported.'}
    & ([scriptblock]::Create($src.Substring($index+$marker.Length)))
} catch { Write-Error $_; exit 1 }
'@
    $variables=@{VISE_SCRIPT_PATH=(Join-Path $Bundle 'Install-VISE.cmd'); VISE_BUNDLE_DIR=($Bundle+'\');
        VISE_ARG1='/install'; VISE_ARG2=$Target; VISE_ARG3='--no-trainer'; VISE_NONINTERACTIVE='1'; PSModulePath=''}
    foreach ($i in 4..8) { $variables["VISE_ARG$i"]='' }
    $saved=@{}
    try {
        foreach ($key in $variables.Keys) { $saved[$key]=[Environment]::GetEnvironmentVariable($key,'Process'); [Environment]::SetEnvironmentVariable($key,$variables[$key],'Process') }
        $encoded=[Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($bootstrap))
        $exe=Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
        $process=New-Object Diagnostics.Process
        $process.StartInfo.FileName=$exe
        $process.StartInfo.Arguments='-NoProfile -ExecutionPolicy Bypass -OutputFormat Text -EncodedCommand '+$encoded
        $process.StartInfo.UseShellExecute=$false
        try {
            $null=$process.Start()
            while (!$process.WaitForExit(200)) { Write-Progress -Id 2 -Activity 'Installing VISE' -Status 'Running official VISE installer' -PercentComplete -1 }
            if ($process.ExitCode -ne 0) { throw "Official VISE installation failed (exit $($process.ExitCode)). Plugin was not installed." }
        } finally { $process.Dispose(); Write-Progress -Id 2 -Activity 'Installing VISE' -Completed }
    } finally { foreach ($key in $saved.Keys) { [Environment]::SetEnvironmentVariable($key,$saved[$key],'Process') } }
}
function Ensure-Vise([string]$Target) {
    $state=Get-ViseState $Target
    if ($state -eq 'Installed') { Write-Host 'VISE is already installed. Keeping the existing version and settings.'; return }
    if ($state -eq 'Incomplete') { throw 'An incomplete or disabled VISE installation was found. Repair/enable it with the official VISE installer first; this setup will not overwrite it.' }
    Write-Host 'VISE is not installed. Checking the latest official Windows x64 release...'
    $release=Get-LatestViseRelease
    Write-Host "Downloading VISE $($release.Version)..."
    $tempRoot=Join-Path ([IO.Path]::GetTempPath()) ('show-me-the-logos-'+[guid]::NewGuid().ToString('N'))
    $null=[IO.Directory]::CreateDirectory($tempRoot)
    try {
        $archive=Join-Path $tempRoot 'VISE.zip'
        Receive-ViseBundle $release.Url $archive $release.Size
        if ((Get-FileHash -LiteralPath $archive -Algorithm SHA256).Hash -ine $release.Hash) { throw 'VISE download SHA-256 mismatch. Nothing will be executed.' }
        Write-Host 'VISE download verified. Extracting...'
        $bundle=Expand-ViseBundle $archive (Join-Path $tempRoot 'bundle')
        Assert-VodkaClosed
        Write-Host "Installing VISE $($release.Version) using its official installer (trainer not included)..."
        Invoke-OfficialViseInstaller $bundle $Target
        if ((Get-ViseState $Target) -ne 'Installed') { throw 'VISE installation did not produce a complete loader. Plugin was not installed.' }
        Write-Host 'VISE installation complete.' -ForegroundColor Green
    } finally {
        # Only this invocation's exact, freshly created temporary directory.
        $resolved=[IO.Path]::GetFullPath($tempRoot)
        $tempBase=[IO.Path]::GetFullPath([IO.Path]::GetTempPath()).TrimEnd('\')+'\'
        if ($resolved.StartsWith($tempBase,[StringComparison]::OrdinalIgnoreCase) -and [IO.Path]::GetFileName($resolved) -match '^show-me-the-logos-[0-9a-f]{32}$') {
            Remove-Item -LiteralPath $resolved -Recurse -Force
        }
    }
}
function Install-LogosPlugin([string]$Source,[string]$PluginFolder) {
    $null=[IO.Directory]::CreateDirectory($PluginFolder)
    $destination=Join-Path $PluginFolder $script:PluginName
    $legacy=Join-Path $PluginFolder $script:LegacyName
    if ([IO.File]::Exists($legacy)) {
        $hash=(Get-FileHash -LiteralPath $legacy -Algorithm SHA256).Hash.ToLowerInvariant()
        if ($script:LegacyHashes -notcontains $hash) { throw "An unrecognized legacy copy exists: $legacy. Move it out of the plugins folder first to avoid duplicate hooks." }
    }
    $stage=Join-Path $PluginFolder ('.show-me-the-logos-'+[guid]::NewGuid().ToString('N')+'.tmp')
    $rollback=$stage+'.rollback'; $published=$false; $committed=$false
    try {
        Copy-Item -LiteralPath $Source -Destination $stage
        if ((Get-FileHash -LiteralPath $Source).Hash -ne (Get-FileHash -LiteralPath $stage).Hash) { throw 'Plugin copy verification failed.' }
        if ([IO.File]::Exists($destination)) { [IO.File]::Replace($stage,$destination,$rollback) }
        else { [IO.File]::Move($stage,$destination) }
        $published=$true
        if ([IO.File]::Exists($legacy)) {
            $backup=$legacy+'.before-show-me-the-logos.bak'; $n=1
            while ([IO.File]::Exists($backup)) { $backup=$legacy+".before-show-me-the-logos.$n.bak"; $n++ }
            [IO.File]::Move($legacy,$backup)
            Write-Host "Old development filename moved aside: $backup"
        }
        $committed=$true
        return $destination
    } finally {
        if ($published -and !$committed) {
            if ([IO.File]::Exists($rollback)) { [IO.File]::Replace($rollback,$destination,[System.Management.Automation.Language.NullString]::Value) }
            else { Remove-Item -LiteralPath $destination -Force }
        }
        if ([IO.File]::Exists($stage)) { Remove-Item -LiteralPath $stage -Force }
        if ([IO.File]::Exists($rollback)) { Remove-Item -LiteralPath $rollback -Force }
    }
}
function Uninstall-LogosPlugin([string]$PluginFolder) {
    $path=Join-Path $PluginFolder $script:PluginName
    if ([IO.File]::Exists($path)) { Remove-Item -LiteralPath $path -Force; Write-Host "Uninstalled Show Me The Logos from: $path" -ForegroundColor Green }
    else { Write-Host "Show Me The Logos is not installed at: $path" }
    Write-Host 'VISE, other mods, settings, saves and any backup files were kept.'
}
function Invoke-SmtlSetup {
    param([ValidateSet('Install','Uninstall')][string]$Action,[string]$PackageDir,[string]$TargetPath)
    Write-Host "Show Me The Logos - $Action (VODKA, Windows x64)" -ForegroundColor Cyan
    if (![Environment]::Is64BitOperatingSystem) { throw 'Windows x64 is required.' }
    $source=Join-Path $PackageDir $script:PluginName
    if ($Action -eq 'Install' -and ![IO.File]::Exists($source)) { throw "Keep Install.cmd beside $($script:PluginName)." }
    $target=Select-VodkaFolder $PackageDir $TargetPath
    Assert-VodkaClosed
    Write-Host "Selected VODKA folder: $target"
    if ($Action -eq 'Uninstall') { Uninstall-LogosPlugin (Get-PluginFolder $target); return }
    Ensure-Vise $target
    Assert-VodkaClosed
    $destination=Install-LogosPlugin $source (Get-PluginFolder $target)
    Write-Host "Installed Show Me The Logos successfully: $destination" -ForegroundColor Green
    Write-Host 'Launch the game normally. Restart completely when changing this plugin; do not use Plugin reload.'
}

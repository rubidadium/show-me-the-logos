$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
$project=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
. (Join-Path $project 'installer\Setup.ps1')
function Check($Condition,[string]$Message) { if (!$Condition) { throw "FAIL: $Message" } }
function Expect-Failure([scriptblock]$Block,[string]$Match) {
    $failed=$false
    try { & $Block } catch { $failed=$true; Check ($_.Exception.Message -like "*$Match*") "Expected '$Match', got: $($_.Exception.Message)" }
    Check $failed "Expected failure: $Match"
}
$root=Join-Path $project ('build\setup-tests-'+[guid]::NewGuid().ToString('N'))
$null=[IO.Directory]::CreateDirectory($root)
function New-Runner([string]$Name) {
    $folder=Join-Path $root $Name; $null=[IO.Directory]::CreateDirectory($folder)
    [IO.File]::WriteAllText((Join-Path $folder 'vodka.exe'),'fixture: never executed')
    return $folder
}
function New-Vise([string]$Folder) {
    $null=[IO.Directory]::CreateDirectory((Join-Path $Folder 'profiles'))
    foreach($rel in @('vise_core.dll','xinput1_4.dll','profiles\1.0.2.1.json','profiles\natives.1.0.2.1.json')) {
        [IO.File]::WriteAllText((Join-Path $Folder $rel),'existing VISE fixture')
    }
}
function New-Zip([string]$Path,[hashtable]$Files) {
    Add-Type -AssemblyName System.IO.Compression
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $zip=[IO.Compression.ZipFile]::Open($Path,[IO.Compression.ZipArchiveMode]::Create)
    try {
        foreach($name in $Files.Keys) {
            $entry=$zip.CreateEntry($name); $writer=New-Object IO.StreamWriter($entry.Open())
            try { $writer.Write([string]$Files[$name]) } finally { $writer.Dispose() }
        }
    } finally { $zip.Dispose() }
}
$savedLocal=$env:LOCALAPPDATA; $savedRoaming=$env:APPDATA
try {
    # No test may infer or write a real runner directory.
    $env:LOCALAPPDATA=Join-Path $root 'Local'; $env:APPDATA=Join-Path $root 'Roaming'
    function Get-Process { param($Name,$ErrorAction) return @() }
    $folder=New-Runner "release [test] & 100% O'Brien"
    Check ((Resolve-VodkaFolder ('"'+$folder+'"')) -eq $folder) 'quoted folder with special characters'
    Check ((Resolve-VodkaFolder (Join-Path $folder 'vodka.exe')) -eq $folder) 'exe drag/drop'
    Check (!(Resolve-VodkaFolder (Join-Path $root 'missing'))) 'reject missing executable'
    $auto=New-Runner 'Local\AmericasLauncher\sources\vodka\target\release'
    Check (@(Find-VodkaFolders $root) -contains $auto) 'AmericasLauncher auto detection'
    $launcher=Join-Path $env:APPDATA 'app.skuza.vodka'; $null=[IO.Directory]::CreateDirectory($launcher)
    @{paths=@{larpExe=(Join-Path $folder 'vodka.exe')}} | ConvertTo-Json | Set-Content -LiteralPath (Join-Path $launcher 'launcher-config.json')
    Check (@(Find-VodkaFolders $root) -contains $folder) 'VODKA launcher config detection'
    $script:answers=New-Object 'Collections.Generic.Queue[string]'
    function Read-Host { param($Prompt) if (!$script:answers.Count) { throw 'Unexpected prompt' }; return $script:answers.Dequeue() }
    $findFunction=${function:Find-VodkaFolders}
    function Find-VodkaFolders { param($PackageDir) return @() }
    $script:answers.Enqueue((Join-Path $root 'invalid')); $script:answers.Enqueue('"'+$folder+'"')
    Check ((Select-VodkaFolder $root '') -eq $folder) 'fallback retries invalid drag/drop'
    function Find-VodkaFolders { param($PackageDir) return @($folder,$auto) }
    $script:answers.Enqueue('2'); Check ((Select-VodkaFolder $root '') -eq $auto) 'multiple-install selection'
    Set-Item Function:Find-VodkaFolders $findFunction
    Check ((Get-ViseState $folder) -eq 'Missing') 'missing VISE'
    New-Vise $folder
    Check ((Get-ViseState $folder) -eq 'Installed') 'existing VISE'
    $partial=New-Runner 'partial'; [IO.File]::WriteAllText((Join-Path $partial 'vise_core.dll'),'keep')
    Expect-Failure { Ensure-Vise $partial } 'incomplete or disabled'
    [IO.File]::WriteAllText((Join-Path $folder 'vise.ini'),"[vise]`r`nplugins_dir = `"mods [mine] & music`" # comment`r`n")
    $plugins=Join-Path $folder 'mods [mine] & music'
    Check ((Get-PluginFolder $folder) -eq $plugins) 'honor plugins_dir'
    $package=Join-Path $root 'package'; $null=[IO.Directory]::CreateDirectory($package)
    $source=Join-Path $package 'show-me-the-logos.asi'; [IO.File]::WriteAllText($source,'new plugin payload')
    $null=[IO.Directory]::CreateDirectory($plugins)
    $other=Join-Path $plugins 'gta6-custom-radio.asi'; [IO.File]::WriteAllText($other,'other mod')
    $coreHash=(Get-FileHash -LiteralPath (Join-Path $folder 'vise_core.dll')).Hash
    $iniHash=(Get-FileHash -LiteralPath (Join-Path $folder 'vise.ini')).Hash
    $latestFunction=${function:Get-LatestViseRelease}
    function Get-LatestViseRelease { throw 'Unexpected network call' }
    Invoke-SmtlSetup -Action Install -PackageDir $package -TargetPath $folder
    $installed=Join-Path $plugins 'show-me-the-logos.asi'
    Check ([IO.File]::ReadAllText($installed) -eq 'new plugin payload') 'plugin copied'
    Check ((Get-FileHash -LiteralPath (Join-Path $folder 'vise_core.dll')).Hash -eq $coreHash) 'keep VISE version'
    Check ((Get-FileHash -LiteralPath (Join-Path $folder 'vise.ini')).Hash -eq $iniHash) 'keep VISE settings'
    [IO.File]::WriteAllText($source,'updated plugin payload')
    Invoke-SmtlSetup -Action Install -PackageDir $package -TargetPath $folder
    Check ([IO.File]::ReadAllText($installed) -eq 'updated plugin payload') 'atomic update'
    $legacy=Join-Path $plugins 'DistrictNotificationReplay.asi'; [IO.File]::WriteAllText($legacy,'unrecognized file')
    Expect-Failure { Install-LogosPlugin $source $plugins } 'unrecognized legacy'
    Check ([IO.File]::ReadAllText($installed) -eq 'updated plugin payload') 'legacy refusal keeps installed plugin'
    $script:LegacyHashes+=((Get-FileHash -LiteralPath $legacy).Hash.ToLowerInvariant())
    $null=Install-LogosPlugin $source $plugins
    Check (![IO.File]::Exists($legacy)) 'known legacy no longer loads'
    Check ([IO.File]::Exists($legacy+'.before-show-me-the-logos.bak')) 'known legacy backup retained'
    # If legacy migration is blocked, restore an existing plugin update exactly.
    [IO.File]::WriteAllText($legacy,'unrecognized file')
    [IO.File]::WriteAllText($source,'next update')
    $lock=[IO.File]::Open($legacy,[IO.FileMode]::Open,[IO.FileAccess]::Read,[IO.FileShare]::Read)
    try { Expect-Failure { Install-LogosPlugin $source $plugins } 'Exception' } finally { $lock.Dispose() }
    Check ([IO.File]::ReadAllText($installed) -eq 'updated plugin payload') 'failed migration rolls back overwritten plugin'
    Check ([IO.File]::Exists($legacy)) 'failed migration preserves legacy file'
    Remove-Item -LiteralPath $legacy -Force
    Invoke-SmtlSetup -Action Uninstall -PackageDir $package -TargetPath $folder
    Check (![IO.File]::Exists($installed)) 'uninstall plugin'
    Check ([IO.File]::ReadAllText($other) -eq 'other mod') 'uninstall preserves other mods'
    Check ((Get-ViseState $folder) -eq 'Installed') 'uninstall preserves VISE'
    Invoke-SmtlSetup -Action Uninstall -PackageDir $package -TargetPath $folder
    # Running-game refusal before network or file writes.
    function Get-Process { param($Name,$ErrorAction) return @([pscustomobject]@{Name='vodka'}) }
    Expect-Failure { Invoke-SmtlSetup -Action Install -PackageDir $package -TargetPath $folder } 'Close VODKA'
    Check (![IO.File]::Exists($installed)) 'running-game refusal before copy'
    function Get-Process { param($Name,$ErrorAction) return @() }
    # Archive integrity, safe extraction, and fresh-install workflow with mocked transport.
    $archive=Join-Path $root 'valid.zip'
    $manifest=@{schema='vise.bundle_manifest.v1';platform='windows-x64';target_build='1.0.2.1';core_library='vise_core.dll';entry_proxy='xinput1_4.dll'} | ConvertTo-Json
    New-Zip $archive @{'bundle/vise-bundle.json'=$manifest;'bundle/Install-VISE.cmd'='fixture';'bundle/vise_core.dll'='fixture';'bundle/xinput1_4.dll'='fixture';'bundle/SHA256SUMS.txt'='fixture'}
    $expectedHash=(Get-FileHash -LiteralPath $archive).Hash
    $script:fixtureArchive=$archive
    function Get-LatestViseRelease { [pscustomobject]@{Version='fixture';Url='https://example.invalid/never-requested';Hash=$expectedHash;Size=1} }
    function Receive-ViseBundle { param($Url,$Destination,$Size) Copy-Item -LiteralPath $script:fixtureArchive -Destination $Destination }
    $script:officialCalls=0
    function Invoke-OfficialViseInstaller { param($Bundle,$Target) $script:officialCalls++; New-Vise $Target }
    $fresh=New-Runner 'fresh'; Invoke-SmtlSetup -Action Install -PackageDir $package -TargetPath $fresh
    Check ($script:officialCalls -eq 1 -and [IO.File]::Exists((Join-Path $fresh 'plugins\show-me-the-logos.asi'))) 'fresh VISE then plugin'
    $bad=New-Runner 'bad hash'; $expectedHash='0'*64
    Expect-Failure { Invoke-SmtlSetup -Action Install -PackageDir $package -TargetPath $bad } 'SHA-256 mismatch'
    Check ($script:officialCalls -eq 1 -and !(Test-Path -LiteralPath (Join-Path $bad 'plugins'))) 'hash failure does not execute/install'
    $expectedHash=(Get-FileHash -LiteralPath $archive).Hash
    function Get-LatestViseRelease { throw 'fixture network failure' }
    Expect-Failure { Invoke-SmtlSetup -Action Install -PackageDir $package -TargetPath $bad } 'network failure'
    function Get-LatestViseRelease { [pscustomobject]@{Version='fixture';Url='https://example.invalid/never-requested';Hash=$expectedHash;Size=1} }
    function Invoke-OfficialViseInstaller { param($Bundle,$Target) throw 'fixture installer failure' }
    Expect-Failure { Invoke-SmtlSetup -Action Install -PackageDir $package -TargetPath $bad } 'installer failure'
    Check (!(Test-Path -LiteralPath (Join-Path $bad 'plugins'))) 'installer failure prevents plugin copy'
    foreach($name in @('../escaped.txt','C:/escaped.txt','/absolute.txt','bundle/../../escaped.txt')) {
        $badZip=Join-Path $root ([guid]::NewGuid().ToString('N')+'.zip'); New-Zip $badZip @{$name='bad'}
        Expect-Failure { Expand-ViseBundle $badZip (Join-Path $root ([guid]::NewGuid().ToString('N'))) } 'Unsafe'
    }
    $dup=Join-Path $root 'duplicate.zip'
    $zip=[IO.Compression.ZipFile]::Open($dup,[IO.Compression.ZipArchiveMode]::Create)
    try { $null=$zip.CreateEntry('bundle/ONE'); $null=$zip.CreateEntry('bundle/one') } finally { $zip.Dispose() }
    Expect-Failure { Expand-ViseBundle $dup (Join-Path $root 'duplicate-output') } 'duplicate'
    # A direct malformed archive is refused before any installer can execute.
    $corrupt=Join-Path $root 'corrupt.zip'; [IO.File]::WriteAllText($corrupt,'not a zip')
    Expect-Failure { Expand-ViseBundle $corrupt (Join-Path $root 'corrupt-output') } 'Exception'
    Write-Host 'PASS: discovery, drag/drop, custom plugins, existing/fresh VISE, update/uninstall, preservation, running refusal, hash/network/install failures, archive traversal.'
} finally {
    $env:LOCALAPPDATA=$savedLocal; $env:APPDATA=$savedRoaming
    $resolved=[IO.Path]::GetFullPath($root)
    $allowed=[IO.Path]::GetFullPath((Join-Path $project 'build')).TrimEnd('\')+'\'
    if (!$resolved.StartsWith($allowed,[StringComparison]::OrdinalIgnoreCase) -or [IO.Path]::GetFileName($resolved) -notmatch '^setup-tests-[0-9a-f]{32}$') { throw 'Refusing unsafe fixture cleanup' }
    Remove-Item -LiteralPath $resolved -Recurse -Force
}

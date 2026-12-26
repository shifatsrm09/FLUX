# Exit 0 for bundled files, 10 for a verified newer installer, 20 for an invalid package.
param([Parameter(Mandatory)][version]$BundledVersion)
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$repo = 'shifatsrm09/FLUX'
try {
    $release = Invoke-RestMethod -Uri "https://api.github.com/repos/$repo/releases/latest" -TimeoutSec 8 -Headers @{
        'User-Agent' = "FLUX-Setup/$BundledVersion"
        Accept = 'application/vnd.github+json'
    }
} catch {
    # The installer remains usable without network access.
    exit 0
}
if ($release.tag_name -cnotmatch '^v([0-9]+\.[0-9]+\.[0-9]+)$') { exit 0 }
$version = $Matches[1]
if ([version]$version -le $BundledVersion) { exit 0 }

$name = "FLUX-$version-Setup.exe"
$asset = $release.assets | Where-Object { $_.name -ceq $name } | Select-Object -First 1
if (!$asset) { exit 0 }
$url = "https://github.com/$repo/releases/download/v$version/$name"
if ($asset.browser_download_url -cne $url -or $asset.digest -notmatch '^sha256:([0-9a-f]{64})$') { exit 20 }
$expected = $Matches[1]
$path = Join-Path $PSScriptRoot 'latest.exe'
try {
    [IO.File]::WriteAllText((Join-Path $PSScriptRoot 'progress.txt'), "15|DOWNLOADING FLUX $version")
    Invoke-WebRequest -UseBasicParsing -Uri $url -OutFile $path -TimeoutSec 300
} catch {
    exit 0
}
if ((Get-Item -LiteralPath $path).Length -ne $asset.size -or
    (Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash -ne $expected -or
    (Get-Item -LiteralPath $path).VersionInfo.FileVersion -ne "$version.0") { exit 20 }
exit 10

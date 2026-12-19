# Run with -Preview or supply both identity values from Partner Center.
[CmdletBinding(DefaultParameterSetName='Store')]
param(
    [Parameter(Mandatory,ParameterSetName='Preview')][switch]$Preview,
    [Parameter(Mandatory,ParameterSetName='Store')][string]$IdentityName,
    [Parameter(Mandatory,ParameterSetName='Store')][string]$Publisher,
    [string]$PublisherDisplayName = 'CFAT',
    [string]$OutputPath,
    [hashtable]$ProgressState = @{},
    [string]$Qt = 'C:\Qt\6.8.0\msvc2022_64'
)
$ErrorActionPreference = 'Stop'
function Invoke-CheckedTool($Program, [string[]]$Arguments) {
    if ($ProgressState.Log) { $ErrorActionPreference = 'Continue' }
    & $Program @Arguments
    if ($LASTEXITCODE -ne 0) { throw "$Program failed ($LASTEXITCODE)" }
}
$root = (Resolve-Path "$PSScriptRoot\..\..").Path
$build = "$root\build\msix-build"
$sdk = Get-ChildItem "${env:ProgramFiles(x86)}\Windows Kits\10\bin\10.*\x64\makeappx.exe" |
    Sort-Object { [version]$_.Directory.Parent.Name } -Descending | Select-Object -First 1
$crt = Get-ChildItem "${env:ProgramFiles(x86)}\Microsoft Visual Studio\2022\*\VC\Redist\MSVC\14.*\x64\Microsoft.VC143.CRT" |
    Sort-Object { [version]$_.Parent.Parent.Name } -Descending | Select-Object -First 1
if (!$sdk -or !$crt) { throw 'Install the Windows SDK and VS 2022 C++ redistributable tools.' }
Invoke-CheckedTool cmake @('-S',$root,'-B',$build,'-G','Visual Studio 17 2022','-A','x64',"-DCMAKE_PREFIX_PATH=$Qt",'-DFLUX_STORE_BUILD=ON')
$ProgressState.Step = 8
Invoke-CheckedTool cmake @('--build',$build,'--target','FLUX','--config','Release')
$ProgressState.Step = 9
$version = (Select-String '^CMAKE_PROJECT_VERSION:STATIC=(.+)$' "$build\CMakeCache.txt").Matches[0].Groups[1].Value
$stage = Join-Path $env:TEMP "flux-msix-$([guid]::NewGuid())"
New-Item -ItemType Directory "$stage\Assets" | Out-Null
try {
    [xml]$xml = Get-Content "$PSScriptRoot\AppxManifest.xml" -Raw
    $xml.Package.Identity.Version = "$version.0"
    $suffix = 'preview'
    if (!$Preview) {
        $xml.Package.Identity.Name = $IdentityName
        $xml.Package.Identity.Publisher = $Publisher
        $xml.Package.Properties.PublisherDisplayName = $PublisherDisplayName
        $suffix = 'store'
    }
    $xml.Save("$stage\AppxManifest.xml")
    foreach ($item in 'FLUX.exe','resources','libvlc.dll','libvlccore.dll') {
        Copy-Item "$build\Release\$item" $stage -Recurse
    }
    foreach ($item in 'plugins','lua','COPYING.txt') {
        Copy-Item "$env:ProgramFiles\VideoLAN\VLC\$item" $stage -Recurse
    }
    Copy-Item "$($crt.FullName)\*.dll" $stage
    Invoke-CheckedTool "$Qt\bin\windeployqt.exe" @('--release','--no-compiler-runtime','--no-translations','--qmldir',"$root\qml","$stage\FLUX.exe")
    $ProgressState.Step = 10
    foreach ($size in 44,50,150) {
        $name = if ($size -eq 50) { 'StoreLogo' } else { "Square$size" }
        Invoke-CheckedTool ffmpeg @('-v','error','-i',"$root\resources\v2.png",'-vf',"scale=${size}:${size}:flags=lanczos,setsar=1",'-pix_fmt','rgba','-frames:v','1',"$stage\Assets\$name.png")
    }
    foreach ($file in 'platforms\qwindows.dll','Qt6Quick.dll','plugins\codec\libavcodec_plugin.dll','msvcp140.dll','resources\media_library.json') {
        if (!(Test-Path "$stage\$file")) { throw "Missing $file" }
    }
    if (!$OutputPath) {
        $OutputPath = "$root\dist\FLUX-Desktop-$version-x64-$suffix.msix"
    }
    $out = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($OutputPath)
    New-Item -ItemType Directory (Split-Path $out -Parent) -Force | Out-Null
    $ProgressState.Step = 11
    Invoke-CheckedTool $sdk.FullName @('pack','/d',$stage,'/p',$out,'/o','/h','SHA256')
    if (Get-Command Get-FileHash -ErrorAction SilentlyContinue) {
        Get-FileHash $out
    } else {
        Get-Item -LiteralPath $out
    }
} finally {
    if ((Split-Path $stage -Parent) -eq $env:TEMP.TrimEnd('\') -and (Split-Path $stage -Leaf) -match '^flux-msix-[0-9a-f-]{36}$') {
        Remove-Item -LiteralPath $stage -Recurse -Force
    }
}

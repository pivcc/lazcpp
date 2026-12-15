param(
    [Parameter(Mandatory = $true, Position = 0)]
    [string]$LfmPath,
    [Parameter(Position = 1)]
    [string]$OutDir = '',
    [switch]$Rebuild
)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot

if (-not (Test-Path -LiteralPath $LfmPath)) { throw "LFM file not found: $LfmPath" }
$resolvedLfm = (Resolve-Path -LiteralPath $LfmPath).Path

if (-not $OutDir) {
    $OutDir = Join-Path $root 'build\lfm-inspect'
} elseif (-not [System.IO.Path]::IsPathRooted($OutDir)) {
    $OutDir = Join-Path $root $OutDir
}

if (-not (Test-Path -LiteralPath (Join-Path $root 'build\sdk\lazcppConfig.cmake'))) {
    throw "SDK not built yet. Run '.\build.bat -Arch x64' first."
}

$studioBuild = Join-Path $root 'build\scada-studio'
$studioExe = Join-Path $studioBuild 'Release\lazcpp_scada_studio.exe'

if ($Rebuild -or -not (Test-Path -LiteralPath $studioExe)) {
    Write-Host 'Building scada-studio inspector...'
    & cmake -S (Join-Path $root 'examples\scada-studio') -B $studioBuild -A x64
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
    & cmake --build $studioBuild --config Release
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
} else {
    # Always sync the freshest built x64 lazcpp.dll so zero-rebuild checks reflect recent DLL presets/pruning.
    $latestDll = Join-Path $root 'build\sdk\x64\lazcpp.dll'
    if (Test-Path -LiteralPath $latestDll) {
        Copy-Item -LiteralPath $latestDll -Destination (Join-Path (Split-Path -Parent $studioExe) 'lazcpp.dll') -Force
    }
}

New-Item -ItemType Directory -Path $OutDir -Force | Out-Null
& $studioExe --lfm $resolvedLfm --inspect $OutDir
exit $LASTEXITCODE

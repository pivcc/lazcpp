param(
    [string]$Version = ''
)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
if (-not $Version) {
    $verFile = Join-Path $root 'VERSION'
    if (-not (Test-Path -LiteralPath $verFile)) {
        throw "VERSION file not found at $verFile; pass -Version explicitly."
    }
    $Version = (Get-Content -LiteralPath $verFile -Raw).Trim()
    if (-not $Version) {
        throw "VERSION file at $verFile is empty; pass -Version explicitly."
    }
}
$sdkDir = Join-Path $root 'build\sdk'
if (-not (Test-Path -LiteralPath (Join-Path $sdkDir 'lazcppConfig.cmake'))) {
    throw 'build\sdk not found. Run .\build.bat -Arch all first.'
}

$stageDir = Join-Path $root "build\stage\lazcpp-v$Version"
if (Test-Path -LiteralPath $stageDir) { Remove-Item -LiteralPath $stageDir -Recurse -Force }
New-Item -ItemType Directory -Path $stageDir -Force | Out-Null

Copy-Item -LiteralPath (Join-Path $sdkDir 'include') -Destination (Join-Path $stageDir 'include') -Recurse -Force
Copy-Item -LiteralPath (Join-Path $sdkDir 'lazcppConfig.cmake') -Destination $stageDir -Force
Copy-Item -LiteralPath (Join-Path $sdkDir 'lazcpp_app.manifest') -Destination $stageDir -Force
if (Test-Path -LiteralPath (Join-Path $sdkDir 'lazcpp_app.rc')) {
    Copy-Item -LiteralPath (Join-Path $sdkDir 'lazcpp_app.rc') -Destination $stageDir -Force
}
$lfm2hppSrc = Join-Path $sdkDir 'scripts\lfm2hpp.py'
if (-not (Test-Path -LiteralPath $lfm2hppSrc)) {
    $lfm2hppSrc = Join-Path $root 'scripts\lfm2hpp.py'
}
if (-not (Test-Path -LiteralPath $lfm2hppSrc)) {
    throw "scripts\lfm2hpp.py not found in $sdkDir or $root"
}
$stageScripts = Join-Path $stageDir 'scripts'
New-Item -ItemType Directory -Path $stageScripts -Force | Out-Null
Copy-Item -LiteralPath $lfm2hppSrc -Destination (Join-Path $stageScripts 'lfm2hpp.py') -Force
foreach ($a in @('x64', 'x86')) {
    $srcA = Join-Path $sdkDir $a
    if (Test-Path -LiteralPath $srcA) {
        Copy-Item -LiteralPath $srcA -Destination (Join-Path $stageDir $a) -Recurse -Force
    }
}
Copy-Item -LiteralPath (Join-Path $root 'doc') -Destination (Join-Path $stageDir 'docs') -Recurse -Force
Copy-Item -LiteralPath (Join-Path $root 'examples') -Destination (Join-Path $stageDir 'examples') -Recurse -Force
if (Test-Path -LiteralPath (Join-Path $root '3rd-party')) {
    Copy-Item -LiteralPath (Join-Path $root '3rd-party') -Destination (Join-Path $stageDir '3rd-party') -Recurse -Force
}
foreach ($f in @('README.md', 'README.zh-CN.md', 'AGENTS.md', 'LICENSE', 'COPYING.LGPL', 'THIRD_PARTY_NOTICES.md')) {
    $p = Join-Path $root $f
    if (Test-Path -LiteralPath $p) { Copy-Item -LiteralPath $p -Destination $stageDir -Force }
}

$artDir = Join-Path $root 'build\artifacts'
New-Item -ItemType Directory -Path $artDir -Force | Out-Null
$zipPath = Join-Path $artDir "lazcpp-v$Version-win64-win32.zip"
if (Test-Path -LiteralPath $zipPath) { Remove-Item -LiteralPath $zipPath -Force }
Compress-Archive -Path (Join-Path $stageDir '*') -DestinationPath $zipPath -CompressionLevel Optimal
$hash = (Get-FileHash -LiteralPath $zipPath -Algorithm SHA256).Hash
[System.IO.File]::WriteAllText("$zipPath.sha256", "$hash  $(Split-Path -Leaf $zipPath)`n", [System.Text.UTF8Encoding]::new($false))

Write-Host "PASS: packaged $zipPath (SHA256=$hash)"

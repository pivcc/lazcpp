param(
    [Parameter(Mandatory = $true)]
    [string]$DllPath,
    [ValidateSet('x64', 'x86')]
    [string]$Arch = 'x64'
)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
if (-not (Test-Path -LiteralPath $DllPath)) { throw "DLL not found: $DllPath" }
$dllFull = (Resolve-Path -LiteralPath $DllPath).Path
$outDir = Split-Path -Parent $dllFull
$defPath = Join-Path $outDir 'lazcpp.def'
$libPath = Join-Path $outDir 'lazcpp.lib'

function Find-VsDevCmd {
    $candidates = @(
        'C:\Program Files\Microsoft Visual Studio\18\Enterprise\Common7\Tools\VsDevCmd.bat',
        'C:\Program Files\Microsoft Visual Studio\18\Professional\Common7\Tools\VsDevCmd.bat',
        'C:\Program Files\Microsoft Visual Studio\18\Community\Common7\Tools\VsDevCmd.bat',
        'C:\Program Files\Microsoft Visual Studio\2022\Enterprise\Common7\Tools\VsDevCmd.bat',
        'C:\Program Files\Microsoft Visual Studio\2022\Professional\Common7\Tools\VsDevCmd.bat',
        'C:\Program Files\Microsoft Visual Studio\2022\Community\Common7\Tools\VsDevCmd.bat',
        'C:\Program Files\Microsoft Visual Studio\2022\BuildTools\Common7\Tools\VsDevCmd.bat'
    )
    foreach ($c in $candidates) {
        if (Test-Path -LiteralPath $c) { return $c }
    }
    $vswhere = Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio\Installer\vswhere.exe'
    if (Test-Path -LiteralPath $vswhere) {
        $inst = & $vswhere -latest -products * -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
        if ($inst) {
            $p = Join-Path $inst 'Common7\Tools\VsDevCmd.bat'
            if (Test-Path -LiteralPath $p) { return $p }
        }
    }
    throw 'Visual Studio VsDevCmd.bat not found'
}

$vsDev = Find-VsDevCmd
$vsArch = if ($Arch -eq 'x64') { 'amd64' } else { 'x86' }

$dumpOut = cmd /c "call `"$vsDev`" -arch=$vsArch -no_logo >nul 2>nul && dumpbin /nologo /exports `"$dllFull`""
if ($LASTEXITCODE -ne 0) { throw "dumpbin failed for $dllFull" }

$exports = New-Object System.Collections.Generic.List[string]
foreach ($line in $dumpOut) {
    if ($line -match '^\s*\d+\s+[0-9A-Fa-f]+\s+[0-9A-Fa-f]+\s+([A-Za-z_][A-Za-z0-9_]*)\b') {
        $exports.Add($Matches[1])
    }
}
if ($exports.Count -eq 0) { throw "No exports parsed from $dllFull" }

$defLines = @('LIBRARY lazcpp', 'EXPORTS')
foreach ($e in $exports) { $defLines += "    $e" }
[System.IO.File]::WriteAllLines($defPath, $defLines, [System.Text.UTF8Encoding]::new($false))

if ($Arch -eq 'x64') {
    cmd /c "call `"$vsDev`" -arch=amd64 -no_logo >nul 2>nul && lib /nologo /def:`"$defPath`" /machine:x64 /out:`"$libPath`""
    if ($LASTEXITCODE -ne 0) { throw 'lib.exe failed for x64' }
} else {
    # On Win32 x86, __stdcall exports need decorated symbols (_name@N) mapped to undecorated DLL exports.
    $hdrText = [System.IO.File]::ReadAllText((Join-Path $root 'include\lazcpp.h'))
    $stubLines = @('#include "lazcpp.h"')
    $declRx = [regex]'(?m)^([A-Za-z0-9_\s\*]+?)\bLAZ_CALL\s+([A-Za-z_]\w*)\s*\(([^)]*)\)\s*;'
    $stubbed = New-Object System.Collections.Generic.HashSet[string]
    foreach ($m in $declRx.Matches($hdrText)) {
        $ret = $m.Groups[1].Value.Trim()
        $fn  = $m.Groups[2].Value.Trim()
        $prm = $m.Groups[3].Value.Trim()
        $body = if ($ret -eq 'void') { '{}' } else { '{ return 0; }' }
        $stubLines += "$ret LAZ_CALL $fn($prm) $body"
        [void]$stubbed.Add($fn)
    }
    $missing = @($exports | Where-Object { -not $stubbed.Contains($_) })
    if ($missing.Count -gt 0) {
        throw "x86 stub missing header declarations for: $($missing -join ', ')"
    }
    $tmpDir = Join-Path $root 'build\obj\x86-implib'
    New-Item -ItemType Directory -Path $tmpDir -Force | Out-Null
    $stubC = Join-Path $tmpDir 'x86_stub.c'
    $stubObj = Join-Path $tmpDir 'x86_stub.obj'
    $stubDll = Join-Path $tmpDir 'lazcpp.dll'
    [System.IO.File]::WriteAllLines($stubC, $stubLines, [System.Text.UTF8Encoding]::new($false))
    $incDir = Join-Path $root 'include'
    cmd /c "call `"$vsDev`" -arch=x86 -no_logo >nul 2>nul && cl /nologo /c /I`"$incDir`" `"$stubC`" /Fo:`"$stubObj`" && link /nologo /dll /noentry /machine:x86 /def:`"$defPath`" `"$stubObj`" /out:`"$stubDll`" /implib:`"$libPath`""
    if ($LASTEXITCODE -ne 0) { throw 'x86 import library generation failed' }
}

Write-Host "PASS: generated $Arch import library ($($exports.Count) exports) -> $libPath"

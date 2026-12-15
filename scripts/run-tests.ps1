$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$sdkDir = Join-Path $root 'build\sdk'
$incDir = Join-Path $root 'include'
$testSrc = Join-Path $root 'tests\test_lazcpp.cpp'
$stressSrc = Join-Path $root 'tests\test_stress.cpp'
$outDir = Join-Path $root 'build\tests'
New-Item -ItemType Directory -Path $outDir -Force | Out-Null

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
    foreach ($c in $candidates) { if (Test-Path -LiteralPath $c) { return $c } }
    throw 'VsDevCmd.bat not found'
}

$vsDev = Find-VsDevCmd

# 1. Win64 dynamic loading mode
$x64Dll = Join-Path $root 'build\bin\x64\lazcpp.dll'
$x64Lib = Join-Path $root 'build\bin\x64\lazcpp.lib'
if (-not (Test-Path -LiteralPath $x64Dll)) { throw "Missing $x64Dll. Run .\build.bat first." }

Write-Host '=== Test 1: Win64 dynamic mode ==='
$exeDyn = Join-Path $outDir 'test_lazcpp_dyn_x64.exe'
$objDyn = Join-Path $outDir 'test_lazcpp_dyn_x64.obj'
cmd /c "call `"$vsDev`" -arch=amd64 -no_logo >nul 2>nul && cl /nologo /W3 /std:c++17 /EHsc /utf-8 /I`"$incDir`" `"$testSrc`" user32.lib gdi32.lib /Fe:`"$exeDyn`" /Fo:`"$objDyn`""
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
& $exeDyn $x64Dll
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

# 2. Win64 import-lib mode
Write-Host '=== Test 2: Win64 import-lib mode (LAZCPP_USE_IMPORT_LIB) ==='
$exeImp = Join-Path $outDir 'test_lazcpp_imp_x64.exe'
$objImp = Join-Path $outDir 'test_lazcpp_imp_x64.obj'
Copy-Item -LiteralPath $x64Dll -Destination (Join-Path $outDir 'lazcpp.dll') -Force
cmd /c "call `"$vsDev`" -arch=amd64 -no_logo >nul 2>nul && cl /nologo /W3 /std:c++17 /EHsc /utf-8 /DLAZCPP_USE_IMPORT_LIB /I`"$incDir`" `"$testSrc`" `"$x64Lib`" user32.lib gdi32.lib /Fe:`"$exeImp`" /Fo:`"$objImp`""
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
& $exeImp
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

# 2b. Win64 production stress & GDI/USER leak soak
Write-Host '=== Test 2b: Win64 stress & GDI/USER leak soak ==='
$exeStress = Join-Path $outDir 'test_stress_x64.exe'
$objStress = Join-Path $outDir 'test_stress_x64.obj'
cmd /c "call `"$vsDev`" -arch=amd64 -no_logo >nul 2>nul && cl /nologo /W3 /std:c++17 /EHsc /utf-8 /DLAZCPP_USE_IMPORT_LIB /I`"$incDir`" `"$stressSrc`" `"$x64Lib`" user32.lib gdi32.lib psapi.lib /Fe:`"$exeStress`" /Fo:`"$objStress`""
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
& $exeStress
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

# 2c. Win64 embedded single-binary mode (LAZCPP_USE_EMBEDDED, ZERO lazcpp.dll beside EXE!)
$x64EmbLib = Join-Path $root 'build\bin\x64\lazcpp_embedded.lib'
if (Test-Path -LiteralPath $x64EmbLib) {
    Write-Host '=== Test 2c: Win64 embedded single-binary mode (LAZCPP_USE_EMBEDDED, no DLL beside EXE) ==='
    $embDir = Join-Path $outDir 'embedded_x64'
    if (Test-Path -LiteralPath $embDir) { Remove-Item -LiteralPath $embDir -Recurse -Force }
    New-Item -ItemType Directory -Path $embDir -Force | Out-Null
    $exeEmb = Join-Path $embDir 'test_lazcpp_emb_x64.exe'
    $objEmb = Join-Path $embDir 'test_lazcpp_emb_x64.obj'
    cmd /c "call `"$vsDev`" -arch=amd64 -no_logo >nul 2>nul && cl /nologo /W3 /std:c++17 /EHsc /utf-8 /DLAZCPP_USE_EMBEDDED /I`"$incDir`" `"$testSrc`" `"$x64EmbLib`" user32.lib gdi32.lib /Fe:`"$exeEmb`" /Fo:`"$objEmb`""
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
    $exeStressEmb = Join-Path $embDir 'test_stress_emb_x64.exe'
    $objStressEmb = Join-Path $embDir 'test_stress_emb_x64.obj'
    cmd /c "call `"$vsDev`" -arch=amd64 -no_logo >nul 2>nul && cl /nologo /W3 /std:c++17 /EHsc /utf-8 /DLAZCPP_USE_EMBEDDED /I`"$incDir`" `"$stressSrc`" `"$x64EmbLib`" user32.lib gdi32.lib psapi.lib /Fe:`"$exeStressEmb`" /Fo:`"$objStressEmb`""
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
    # Verify running from isolated directory with ZERO lazcpp.dll nearby, testing cold & warm cache!
    $testCache = Join-Path $outDir 'embed_cache_x64'
    if (Test-Path -LiteralPath $testCache) { Remove-Item -LiteralPath $testCache -Recurse -Force }
    $env:LAZCPP_EMBED_CACHE_DIR = $testCache
    try {
        Push-Location $embDir
        & $exeEmb
        if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
        & $exeStressEmb
        if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
    } finally {
        Pop-Location
        Remove-Item Env:LAZCPP_EMBED_CACHE_DIR -ErrorAction SilentlyContinue
    }
}

# 3. Win32 x86 import-lib mode (if x86 DLL & LIB were built)
$x86Dll = Join-Path $root 'build\bin\x86\lazcpp.dll'
$x86Lib = Join-Path $root 'build\bin\x86\lazcpp.lib'
if ((Test-Path -LiteralPath $x86Dll) -and (Test-Path -LiteralPath $x86Lib)) {
    Write-Host '=== Test 3: Win32 x86 import-lib mode (LAZCPP_USE_IMPORT_LIB) ==='
    $outX86 = Join-Path $outDir 'x86'
    New-Item -ItemType Directory -Path $outX86 -Force | Out-Null
    Copy-Item -LiteralPath $x86Dll -Destination (Join-Path $outX86 'lazcpp.dll') -Force
    $exe86 = Join-Path $outX86 'test_lazcpp_imp_x86.exe'
    $obj86 = Join-Path $outX86 'test_lazcpp_imp_x86.obj'
    cmd /c "call `"$vsDev`" -arch=x86 -no_logo >nul 2>nul && cl /nologo /W3 /std:c++17 /EHsc /utf-8 /DLAZCPP_USE_IMPORT_LIB /I`"$incDir`" `"$testSrc`" `"$x86Lib`" user32.lib gdi32.lib /Fe:`"$exe86`" /Fo:`"$obj86`""
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
    & $exe86
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

    Write-Host '=== Test 3b: Win32 x86 stress & GDI/USER leak soak ==='
    $exeStress86 = Join-Path $outX86 'test_stress_x86.exe'
    $objStress86 = Join-Path $outX86 'test_stress_x86.obj'
    cmd /c "call `"$vsDev`" -arch=x86 -no_logo >nul 2>nul && cl /nologo /W3 /std:c++17 /EHsc /utf-8 /DLAZCPP_USE_IMPORT_LIB /I`"$incDir`" `"$stressSrc`" `"$x86Lib`" user32.lib gdi32.lib psapi.lib /Fe:`"$exeStress86`" /Fo:`"$objStress86`""
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
    & $exeStress86
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

    $x86EmbLib = Join-Path $root 'build\bin\x86\lazcpp_embedded.lib'
    if (Test-Path -LiteralPath $x86EmbLib) {
        Write-Host '=== Test 3c: Win32 x86 embedded single-binary mode (LAZCPP_USE_EMBEDDED, no DLL beside EXE) ==='
        $embDir86 = Join-Path $outDir 'embedded_x86'
        if (Test-Path -LiteralPath $embDir86) { Remove-Item -LiteralPath $embDir86 -Recurse -Force }
        New-Item -ItemType Directory -Path $embDir86 -Force | Out-Null
        $exeEmb86 = Join-Path $embDir86 'test_lazcpp_emb_x86.exe'
        $objEmb86 = Join-Path $embDir86 'test_lazcpp_emb_x86.obj'
        cmd /c "call `"$vsDev`" -arch=x86 -no_logo >nul 2>nul && cl /nologo /W3 /std:c++17 /EHsc /utf-8 /DLAZCPP_USE_EMBEDDED /I`"$incDir`" `"$testSrc`" `"$x86EmbLib`" user32.lib gdi32.lib /Fe:`"$exeEmb86`" /Fo:`"$objEmb86`""
        if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
        $testCache86 = Join-Path $outDir 'embed_cache_x86'
        if (Test-Path -LiteralPath $testCache86) { Remove-Item -LiteralPath $testCache86 -Recurse -Force }
        $env:LAZCPP_EMBED_CACHE_DIR = $testCache86
        try {
            Push-Location $embDir86
            & $exeEmb86
            if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
        } finally {
            Pop-Location
            Remove-Item Env:LAZCPP_EMBED_CACHE_DIR -ErrorAction SilentlyContinue
        }
    }
}

Write-Host 'PASS: all lazcpp test suites succeeded'

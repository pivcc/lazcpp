<#
.SYNOPSIS
  Build native Windows static library (lazcpp_static.lib + lazcpp_lcl.res + lazcpp_lcl_res.obj)
  for Win64 (universal MSVC / clang-cl+lld-link / MinGW-w64) or Win32 (MSVC /SAFESEH:NO).
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)][ValidateSet('x64', 'x86')][string]$Arch,
    [string]$LazarusDir = '',
    [string[]]$PluginUnitPaths = @(),
    [string]$LpiRel = 'src\lazcpp.lpi',
    [string]$CompiledSubDir = '',
    [string]$VsDir = '',
    [string]$MingwBin = 'C:\msys64\ucrt64\bin'
)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot

if (-not $LazarusDir) {
    if ($env:LAZARUS_DIR) { $LazarusDir = $env:LAZARUS_DIR }
    elseif (Test-Path 'C:\lazarus\lazbuild.exe') { $LazarusDir = 'C:\lazarus' }
    elseif (Test-Path 'D:\lazarus\lazbuild.exe') { $LazarusDir = 'D:\lazarus' }
    else { throw 'Lazarus directory not found. Set LAZARUS_DIR or pass -LazarusDir.' }
}

if (-not $VsDir) {
    $vswhere = "${env:ProgramFiles(x86)}\Microsoft Visual Studio\Installer\vswhere.exe"
    if (Test-Path $vswhere) {
        $VsDir = & $vswhere -latest -property installationPath
    }
}
if (-not $VsDir -or -not (Test-Path $VsDir)) {
    throw 'Visual Studio installation not found (needed for lib.exe and cl.exe). Pass -VsDir.'
}

$fpcExe = Get-ChildItem (Join-Path $LazarusDir 'fpc') -Filter 'fpc.exe' -Recurse -ErrorAction SilentlyContinue |
    Where-Object { $_.FullName -match 'x86_64-win64' } | Select-Object -First 1 -ExpandProperty FullName
if (-not $fpcExe) {
    $fpcExe = Get-ChildItem (Join-Path $LazarusDir 'fpc') -Filter 'fpc.exe' -Recurse -ErrorAction SilentlyContinue |
        Select-Object -First 1 -ExpandProperty FullName
}
if (-not $fpcExe) { throw "fpc.exe not found under $LazarusDir" }
$fpcBinDir = Split-Path -Parent $fpcExe
$windres = Join-Path $fpcBinDir 'windres.exe'
if (-not (Test-Path $windres)) {
    $windres = (Get-Command windres.exe -ErrorAction SilentlyContinue | Select-Object -ExpandProperty Source)
}
if (-not $windres -or -not (Test-Path $windres)) { throw "windres.exe not found" }

$objcopy = @(
    'C:\ProgramData\mingw64\mingw64\bin\objcopy.exe',
    'C:\mingw64\bin\objcopy.exe',
    'C:\msys64\mingw64\bin\objcopy.exe',
    (Join-Path $MingwBin 'objcopy.exe'),
    'C:\Strawberry\c\bin\objcopy.exe',
    (Get-Command objcopy.exe -ErrorAction SilentlyContinue | Select-Object -ExpandProperty Source)
) | Where-Object { $_ -and (Test-Path $_) } | Select-Object -First 1
if (-not $objcopy) { throw 'GNU objcopy.exe not found (needed for --strip-debug).' }

$pyExe = @(
    (Get-Command python3 -ErrorAction SilentlyContinue | Select-Object -ExpandProperty Source),
    (Get-Command python -ErrorAction SilentlyContinue | Select-Object -ExpandProperty Source)
) | Where-Object { $_ } | Select-Object -First 1
if (-not $pyExe) { throw 'Python 3 not found.' }

$genExports = Join-Path $PSScriptRoot 'gen-static-exports.py'
$converter  = Join-Path $PSScriptRoot 'convert_fpc_coff.py'
$genDir     = Join-Path $root 'build\generated'
& $pyExe $genExports (Join-Path $genDir 'laz_static_exports.pas')
if ($LASTEXITCODE -ne 0) { throw 'gen-static-exports.py failed' }

$outRoot  = Join-Path $root "build\obj-static\$Arch"
$fpcOut   = Join-Path $outRoot 'fpc'
$stripDir = Join-Path $outRoot 'stripped'
$coffDir  = Join-Path $outRoot 'coff'
if (Test-Path $fpcOut) { Remove-Item -Recurse -Force $fpcOut }
if (Test-Path $stripDir) { Remove-Item -Recurse -Force $stripDir }
if (Test-Path $coffDir) { Remove-Item -Recurse -Force $coffDir }
New-Item -ItemType Directory -Path $fpcOut, $stripDir, $coffDir -Force | Out-Null

if ($Arch -eq 'x64') {
    $cpu = 'x86_64'; $os = 'win64'; $uTag = 'x86_64-win64'
    $sysPas = Join-Path $root 'src\laz_static_sysinit_win64.pas'
    $sysOrigMatch = '*\sysinit.o'
    $sysLeaf = 'laz_static_sysinit_win64.o'
    $vcvars = Join-Path $VsDir 'VC\Auxiliary\Build\vcvars64.bat'
    $peTarget = 'pe-x86-64'
} else {
    $cpu = 'i386'; $os = 'win32'; $uTag = 'i386-win32'
    $sysPas = Join-Path $root 'src\laz_static_sysinit_win32.pas'
    $sysOrigMatch = '*\sysinitpas.o'
    $sysLeaf = 'laz_static_sysinit_win32.o'
    $vcvars = Join-Path $VsDir 'VC\Auxiliary\Build\vcvars32.bat'
    $peTarget = 'pe-i386'
}

Write-Host "=== [$Arch static] Step 1: Compile sysinit & lazcpp.lpr (-dLAZ_STATIC_LIB -Xe -s) ==="
& $fpcExe "-P$cpu" "-T$os" -MObjFPC -O2 "-FU$fpcOut" -Cn $sysPas | Out-Null
if ($LASTEXITCODE -ne 0) { throw "FPC static sysinit ($Arch) failed" }

# Ensure lazcpp.res exists (lpr uses {$IFDEF MSWINDOWS}{$R *.res}{$ENDIF})
# Prefer exact -Fu unit paths recorded by lazbuild in lazcpp.compiled (prevents drift
# across Lazarus versions and presets such as -Preset full's ideintf/lazedit/buildintf).
$compiledSub = if ($CompiledSubDir) { $CompiledSubDir } elseif ($LpiRel -match 'full') { "$Arch-full" } else { $Arch }
$compiledXml = Join-Path $root "build\obj\$compiledSub\lazcpp.compiled"
$unitPaths = @()
if (Test-Path -LiteralPath $compiledXml) {
    $paramsVal = ''
    try {
        [xml]$compiledDoc = Get-Content -LiteralPath $compiledXml -Raw
        $paramsVal = [string]$compiledDoc.CONFIG.Params.Value
    } catch {
        $xmlText = Get-Content -LiteralPath $compiledXml -Raw
        $rawMatch = [regex]::Match($xmlText, '<Params\s+Value="([^"]+)"').Groups[1].Value
        if ($rawMatch) { $paramsVal = [System.Net.WebUtility]::HtmlDecode($rawMatch) }
    }
    if ($paramsVal) {
        $parsedFu = @()
        $fuPattern = '(?:^|\s)(?:"-Fu([^"]+)"|-Fu"([^"]+)"|-Fu''([^'']+)''|-Fu(\S+))'
        foreach ($m in [regex]::Matches($paramsVal, $fuPattern)) {
            $p = ($m.Groups[1..4] | Where-Object { $_.Success } | Select-Object -First 1).Value
            $p = $p.TrimEnd('\', '/')
            if ($p -and (Test-Path -LiteralPath $p) -and ($parsedFu -notcontains $p)) {
                $parsedFu += $p
            }
        }
        if ($parsedFu.Count -gt 0) {
            $unitPaths = @($genDir) + $parsedFu
            Write-Host "Loaded $($parsedFu.Count) -Fu unit paths from $compiledXml"
        }
    }
}
if ($unitPaths.Count -eq 0) {
    $unitPaths = @(
        (Join-Path $root 'src'),
        $genDir,
        (Join-Path $LazarusDir "components\lazcontrols\lib\$uTag\win32"),
        (Join-Path $LazarusDir "lcl\units\$uTag\win32"),
        (Join-Path $LazarusDir "components\datetimectrls\lib\$uTag\win32"),
        (Join-Path $LazarusDir "lcl\units\$uTag"),
        (Join-Path $LazarusDir "components\freetype\lib\$uTag"),
        (Join-Path $LazarusDir "components\lazutils\lib\$uTag"),
        (Join-Path $LazarusDir "packager\units\$uTag")
    )
    if ($LpiRel -match 'full') {
        $unitPaths += @(
            (Join-Path $LazarusDir "components\tachart\lib\$uTag\win32"),
            (Join-Path $LazarusDir "components\printers\lib\$uTag\win32"),
            (Join-Path $LazarusDir "components\ideintf\units\$uTag\win32"),
            (Join-Path $LazarusDir "components\synedit\units\$uTag\win32"),
            (Join-Path $LazarusDir "components\cairocanvas\lib\$uTag\win32"),
            (Join-Path $LazarusDir "components\lazedit\lib\$uTag"),
            (Join-Path $LazarusDir "components\debuggerintf\lib\$uTag"),
            (Join-Path $LazarusDir "components\buildintf\units\$uTag"),
            (Join-Path $LazarusDir "components\lazdebuggers\lazdebuggerintf\lib\$uTag")
        )
    }
}
foreach ($pp in $PluginUnitPaths) {
    if (-not $pp) { continue }
    foreach ($sub in ($pp -split ';')) {
        $sub = $sub.Trim().TrimEnd('\', '/')
        if ($sub -and (Test-Path -LiteralPath $sub) -and ($unitPaths -notcontains $sub)) { $unitPaths += $sub }
    }
}

$fpcArgs = @("-P$cpu", "-T$os", '-MObjFPC', '-Scghi', '-CX', '-O3', '-XX', '-vh-', '-vn-',
    "-Fi$genDir", "-Fi$fpcOut")
foreach ($up in $unitPaths) {
    if (Test-Path $up) { $fpcArgs += "-Fu$up" }
}
$fpcArgs += @('-dLCL', '-dLCLwin32', '-dLAZ_USE_GENERATED_FEATURES', '-dLAZ_STATIC_LIB',
    "-FU$fpcOut", "-FE$fpcOut", '-Xe', '-s', (Join-Path $root 'src\lazcpp.lpr'))
& $fpcExe @fpcArgs
if ($LASTEXITCODE -ne 0) { throw "FPC static compile ($Arch) failed" }

$linkRes = Get-ChildItem $fpcOut -Filter 'link*.res' | Sort-Object LastWriteTime -Descending | Select-Object -First 1
if (-not $linkRes) { throw "Missing link*.res in $fpcOut" }

$binDir = Join-Path $root "build\bin\$Arch"
New-Item -ItemType Directory -Path $binDir -Force | Out-Null

# Extract LCL & lazcpp VERSIONINFO resource (.obj on x64, .or on x86) -> .res (MSVC/clang-cl) + .obj (MinGW)
$rsrcIn = Get-ChildItem $fpcOut | Where-Object { $_.Name -in @('lazcpp.obj', 'lazcpp.or') } | Select-Object -First 1
if (-not $rsrcIn) { throw "Missing resource file lazcpp.obj/or in $fpcOut" }
$lclResRaw = Join-Path $outRoot 'lazcpp_lcl_raw.res'
$lclRes = Join-Path $binDir 'lazcpp_lcl.res'
$lclResObj = Join-Path $binDir 'lazcpp_lcl_res.obj'
& $windres -i $rsrcIn.FullName -O res -o $lclResRaw
if ($LASTEXITCODE -ne 0) { throw "windres -> lazcpp_lcl_raw.res failed for $Arch" }
# Strip RT_VERSION (type 16) from lazcpp_lcl.res so static consumers never inherit
# lazcpp.dll's VERSIONINFO or hit CVT1100 duplicate resource when adding their own.
& $pyExe -c @"
import pathlib, struct, sys
src, dst = sys.argv[1], sys.argv[2]
data = pathlib.Path(src).read_bytes()
out = bytearray()
off = 0
stripped = 0
while off + 8 <= len(data):
    dsize, hsize = struct.unpack_from('<II', data, off)
    end = (off + hsize + dsize + 3) & ~3
    if end > len(data) or hsize < 8:
        break
    w = struct.unpack_from('<H', data, off + 8)[0]
    rtype = struct.unpack_from('<H', data, off + 10)[0] if w == 0xFFFF else None
    if rtype == 16:
        stripped += 1
    else:
        out.extend(data[off:end])
    off = end
pathlib.Path(dst).write_bytes(bytes(out))
print(f'Stripped {stripped} RT_VERSION entries from {dst}')
"@ $lclResRaw $lclRes
if ($LASTEXITCODE -ne 0) { throw "Failed to strip RT_VERSION from $lclRes" }
& $windres -i $lclRes -O coff -F $peTarget -o $lclResObj
if ($LASTEXITCODE -ne 0) { throw "windres -> lazcpp_lcl_res.obj failed for $Arch" }

Write-Host "=== [$Arch static] Step 1b: Generate on-demand lazy registration stubs (B-21) ==="
$text = Get-Content $linkRes.FullName -Raw
$inputBlock = [regex]::Match($text, 'INPUT\(([^)]+)\)').Groups[1].Value
$coreObjs = @($inputBlock -split "`r?`n" | ForEach-Object { $_.Trim() } | Where-Object { $_ -and $_ -notmatch '\.(obj|or)$' })
$coreObjsFile = Join-Path $outRoot 'core_objs.list'
[System.IO.File]::WriteAllLines($coreObjsFile, $coreObjs, [System.Text.UTF8Encoding]::new($false))

$lazyWork = Join-Path $outRoot 'lazy'
$classesOut = Join-Path $binDir 'static_reg_classes.txt'
$extraObjsOut = Join-Path $outRoot 'extra_objs.list'
$stubFpcArgs = @("-P$cpu", "-T$os", '-MObjFPC', '-Scghi', '-CX', '-O3', '-XX', '-vh-', '-vn-',
    "-Fi$genDir", "-Fi$fpcOut")
foreach ($up in $unitPaths) {
    if (Test-Path $up) { $stubFpcArgs += "-Fu$up" }
}
$stubFpcArgs += @('-dLCL', '-dLCLwin32', '-dLAZ_USE_GENERATED_FEATURES', '-dLAZ_STATIC_LIB')
$fpcArgsJsonFile = Join-Path $outRoot 'stub_fpc_args.json'
[System.IO.File]::WriteAllText($fpcArgsJsonFile, (ConvertTo-Json -InputObject @($stubFpcArgs) -Compress), [System.Text.UTF8Encoding]::new($false))
& $pyExe (Join-Path $PSScriptRoot 'gen-static-lazy-stubs.py') `
    --root $root `
    --fpc $fpcExe `
    --fpc-args-file $fpcArgsJsonFile `
    --core-obj (Join-Path $fpcOut 'lazcpp.o') `
    --core-objs-file $coreObjsFile `
    --features-inc (Join-Path $genDir 'laz_active_features.inc') `
    --work-dir $lazyWork `
    --obj-fmt coff `
    --ws win32 `
    --out-classes $classesOut `
    --out-extra-objs $extraObjsOut
if ($LASTEXITCODE -ne 0) { throw "gen-static-lazy-stubs.py ($Arch) failed" }

$extraObjs = @()
if (Test-Path -LiteralPath $extraObjsOut) {
    $extraObjs = @(Get-Content -LiteralPath $extraObjsOut | ForEach-Object { $_.Trim() } | Where-Object { $_ })
}
$objs = @($coreObjs) + @($extraObjs)

Write-Host "=== [$Arch static] Step 2: Strip debug & convert COFF -> universal lazcpp_static.lib ==="

$strippedList = New-Object System.Collections.Generic.List[string]
$idx = 0
foreach ($o in $objs) {
    $isSysInit = ($o -like $sysOrigMatch)
    $src = if ($isSysInit) { Join-Path $fpcOut $sysLeaf } elseif ([System.IO.Path]::IsPathRooted($o)) { $o } else { Join-Path $root $o }
    if (-not (Test-Path $src)) {
        $alt = Join-Path $fpcOut (Split-Path $o -Leaf)
        if (Test-Path $alt) { $src = $alt } else { throw "Missing object: $o" }
    }
    $leaf = Split-Path $src -Leaf
    $dst = Join-Path $stripDir ("{0:D3}_{1}" -f $idx, $leaf)
    $alwaysRestrip = $isSysInit -or ($leaf -like 'laz*') -or ($leaf -eq 'lazcpp.o')
    if (-not (Test-Path $dst) -or $alwaysRestrip) {
        & $objcopy --strip-debug $src $dst 2>$null
        if ($LASTEXITCODE -ne 0) {
            # Newer GNU binutils objcopy rejects FPC's dummy type=0x0 relocations;
            # strip type=0x0 entries in Python first (or fall back to raw copy so
            # convert_fpc_coff.py handles it directly).
            $tmpNoZ = "$dst.noz.tmp"
            & $pyExe -c @"
import struct, sys
src, dst = sys.argv[1], sys.argv[2]
data = bytearray(open(src, 'rb').read())
machine, num_sec, ts, ptr_sym, num_sym, opt_size, chars = struct.unpack_from('<HHIIIHH', data, 0)
sec_off = 20 + opt_size
for i in range(num_sec):
    off = sec_off + i * 40
    ptr_rel, ptr_ln, n_rel, n_ln, schars = struct.unpack_from('<IIHHI', data, off + 24)
    if ptr_rel == 0 or n_rel == 0:
        continue
    if schars & 0x01000000:
        real_n = struct.unpack_from('<I', data, ptr_rel)[0]
        start_r, keep = 1, [data[ptr_rel:ptr_rel + 10]]
    else:
        real_n, start_r, keep = n_rel, 0, []
    removed = 0
    for r in range(start_r, real_n):
        ro = ptr_rel + r * 10
        rtype = struct.unpack_from('<H', data, ro + 8)[0]
        if rtype == 0:
            removed += 1
        else:
            keep.append(data[ro:ro + 10])
    if removed:
        new_blob = b''.join(keep)
        data[ptr_rel:ptr_rel + real_n * 10] = new_blob + b'\x00' * (real_n * 10 - len(new_blob))
        if schars & 0x01000000:
            struct.pack_into('<I', data, ptr_rel, len(keep))
        else:
            struct.pack_into('<H', data, off + 32, len(keep))
open(dst, 'wb').write(data)
"@ $src $tmpNoZ
            if ($LASTEXITCODE -eq 0 -and (Test-Path $tmpNoZ)) {
                & $objcopy --strip-debug $tmpNoZ $dst
                Remove-Item -Force $tmpNoZ -ErrorAction SilentlyContinue
                if ($LASTEXITCODE -ne 0) { Copy-Item -Force $src $dst }
            } else {
                Remove-Item -Force $tmpNoZ -ErrorAction SilentlyContinue
                Copy-Item -Force $src $dst
            }
        }
    }
    $strippedList.Add($dst)
    $idx++
}

$rspStripped = Join-Path $outRoot 'inputs_stripped.rsp'
[System.IO.File]::WriteAllLines($rspStripped, $strippedList, [System.Text.UTF8Encoding]::new($false))

$sdkX86Dir = ''
if ($Arch -eq 'x86') {
    $kitRoot = Join-Path ${env:ProgramFiles(x86)} 'Windows Kits\10\Lib'
    $sdkX86Dir = Get-ChildItem $kitRoot -Directory | Sort-Object Name -Descending |
        ForEach-Object { Join-Path $_.FullName 'um\x86' } |
        Where-Object { Test-Path (Join-Path $_ 'kernel32.lib') } |
        Select-Object -First 1
    if (-not $sdkX86Dir) { throw "Windows SDK um\x86 dir with kernel32.lib not found under $kitRoot" }
}

$rspCoff = Join-Path $outRoot 'inputs_coff.rsp'
$convArgs = @($converter, '--arch', $Arch, '--rsp-in', $rspStripped, '--out-dir', $coffDir, '--rsp-out', $rspCoff,
    '--anchor', "$sysLeaf,lazcpp.o")
if ($sdkX86Dir) { $convArgs += @('--sdk-x86-dir', $sdkX86Dir) }
& $pyExe @convArgs
if ($LASTEXITCODE -ne 0) { throw "convert_fpc_coff.py ($Arch) failed" }

$coffObjs = Get-Content $rspCoff | ForEach-Object { $_.Trim().Trim('"') } | Where-Object { $_ }
$tlsC = Join-Path $root 'src\laz_static_tls_win.c'
$tlsObj = Join-Path $outRoot 'laz_static_tls_win.obj'
$queueC = Join-Path $root 'src\laz_static_reg_queue.c'
$queueObj = Join-Path $outRoot 'laz_static_reg_queue.obj'
$eagerC = Join-Path $root 'src\laz_static_eager_anchor.c'
$eagerObj = Join-Path $outRoot 'laz_static_eager_anchor.obj'
$libOut = Join-Path $binDir 'lazcpp_static.lib'
$libRsp = Join-Path $outRoot 'lib_inputs.rsp'
$libLines = @($coffObjs | ForEach-Object { "`"$_`"" }) + @("`"$tlsObj`"", "`"$queueObj`"", "`"$eagerObj`"")
[System.IO.File]::WriteAllLines($libRsp, $libLines, [System.Text.UTF8Encoding]::new($false))

$packBat = Join-Path $outRoot 'pack_lib.bat'
$batLines = @(
    '@echo off',
    "call `"$vcvars`" >nul || exit /b 1",
    "cl /nologo /c /O2 /GS- /Zl /Fo`"$tlsObj`" `"$tlsC`" || exit /b 1",
    "cl /nologo /c /O2 /GS- /Zl /Fo`"$queueObj`" `"$queueC`" || exit /b 1",
    "cl /nologo /c /O2 /GS- /Zl /Fo`"$eagerObj`" `"$eagerC`" || exit /b 1",
    "lib.exe /nologo /OUT:`"$libOut`" @`"$libRsp`" || exit /b 1"
)
[System.IO.File]::WriteAllLines($packBat, $batLines, [System.Text.ASCIIEncoding]::new())
& cmd.exe /c $packBat
if ($LASTEXITCODE -ne 0) { throw "cl/lib.exe packing ($Arch static) failed" }

$szMb = [Math]::Round((Get-Item $libOut).Length / 1MB, 2)
Write-Host "PASS: generated $Arch static library ($szMb MB, $($coffObjs.Count) objects + TLS forwarder) -> $libOut"

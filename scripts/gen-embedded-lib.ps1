param(
    [Parameter(Mandatory = $true)]
    [string]$DllPath,
    [ValidateSet('x64', 'x86')]
    [string]$Arch = 'x64',
    [string]$OutLib = '',
    # Optional Authenticode signing command template before embedding, e.g.:
    #   'signtool sign /fd SHA256 /tr http://timestamp.digicert.com /td SHA256 "{0}"'
    [string]$SignCommand = ''
)

$ErrorActionPreference = 'Stop'
$dllFull = (Resolve-Path -LiteralPath $DllPath).Path
$dir = Split-Path -Parent $dllFull
if (-not $OutLib) {
    $OutLib = Join-Path $dir 'lazcpp_embedded.lib'
}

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

function Get-Crc32([byte[]]$Data) {
    $table = New-Object uint32[] 256
    for ($i = 0; $i -lt 256; $i++) {
        [uint32]$c = $i
        for ($b = 0; $b -lt 8; $b++) {
            if (($c -band 1u) -ne 0u) { $c = ($c -shr 1) -bxor 0xEDB88320u }
            else { $c = $c -shr 1 }
        }
        $table[$i] = $c
    }
    [uint32]$crc = 0xFFFFFFFFu
    foreach ($bt in $Data) {
        $crc = $table[($crc -bxor $bt) -band 0xFFu] -bxor ($crc -shr 8)
    }
    return [uint32]($crc -bxor 0xFFFFFFFFu)
}

function Compress-DeflateRaw([byte[]]$Data) {
    $ms = New-Object System.IO.MemoryStream
    $ds = New-Object System.IO.Compression.DeflateStream($ms, [System.IO.Compression.CompressionLevel]::Optimal, $true)
    $ds.Write($Data, 0, $Data.Length)
    $ds.Dispose()
    $res = $ms.ToArray()
    $ms.Dispose()
    return ,$res
}

# 1. Optional Authenticode signing hook (runs on a temporary copy so source DLL is untouched unless desired)
$embedSourceDll = $dllFull
$tempSignedDll = $null
if ($SignCommand) {
    $tempSignedDll = Join-Path $dir "lazcpp_signed_$Arch.tmp.dll"
    Copy-Item -LiteralPath $dllFull -Destination $tempSignedDll -Force
    $cmdLine = $SignCommand.Replace('{0}', $tempSignedDll)
    Write-Host "Signing embedded payload via: $cmdLine"
    cmd /c $cmdLine
    if ($LASTEXITCODE -ne 0) {
        Remove-Item -LiteralPath $tempSignedDll -Force -ErrorAction SilentlyContinue
        throw "SignCommand failed (exit $LASTEXITCODE)"
    }
    $embedSourceDll = $tempSignedDll
}

# 2. Build LAZEMB01 container (primary entry: lazcpp.dll, raw DEFLATE compressed)
$rawBytes = [System.IO.File]::ReadAllBytes($embedSourceDll)
if ($tempSignedDll) { Remove-Item -LiteralPath $tempSignedDll -Force -ErrorAction SilentlyContinue }
$crc = Get-Crc32 $rawBytes
[byte[]]$compBytes = Compress-DeflateRaw $rawBytes

$sha = [System.Security.Cryptography.SHA256]::Create()
$hashBytes = $sha.ComputeHash($rawBytes)
$sha.Dispose()
$tagHex = ([System.BitConverter]::ToString($hashBytes).Replace('-', '').ToLowerInvariant()).Substring(0, 16)

$nameBytes = [System.Text.Encoding]::UTF8.GetBytes('lazcpp.dll')
$contStream = New-Object System.IO.MemoryStream
$bw = New-Object System.IO.BinaryWriter($contStream)
$bw.Write([System.Text.Encoding]::ASCII.GetBytes('LAZEMB01')) # Magic (8)
$bw.Write([uint32]1)                                          # Count (4)
$bw.Write([System.Text.Encoding]::ASCII.GetBytes($tagHex))    # TagHex (16)
$bw.Write([uint16]$nameBytes.Length)                          # NameLen (2)
$bw.Write([uint16](0x0001 -bor 0x0004))                       # Flags: PRIMARY | DEFLATE (2)
$bw.Write([uint32]$rawBytes.Length)                           # RawSize (4)
$bw.Write([uint32]$compBytes.Length)                          # CompSize (4)
$bw.Write([uint32]$crc)                                       # Crc32 (4)
$bw.Write([byte[]]$nameBytes)                                 # Name
$bw.Write([byte[]]$compBytes)                                 # Compressed payload
$bw.Flush()
[byte[]]$payload = $contStream.ToArray()
$bw.Dispose()
$contStream.Dispose()

# 2. Emit standard COFF .obj directly (pure .rdata section, zero CRT dependency -> /MT & /MD universal!)
$isX86 = ($Arch -eq 'x86')
$machine = if ($isX86) { [uint16]0x014C } else { [uint16]0x8664 }
$symPrefix = if ($isX86) { '_' } else { '' }
$symStartName = "${symPrefix}lazcpp_embed_payload_start"
$symEndName   = "${symPrefix}lazcpp_embed_payload_end"

$strStream = New-Object System.IO.MemoryStream
$sw = New-Object System.IO.BinaryWriter($strStream)
$sw.Write([uint32]0) # placeholder for total string table size
$offStart = [uint32]$strStream.Position
$sw.Write([System.Text.Encoding]::ASCII.GetBytes($symStartName))
$sw.Write([byte]0)
$offEnd = [uint32]$strStream.Position
$sw.Write([System.Text.Encoding]::ASCII.GetBytes($symEndName))
$sw.Write([byte]0)
$strTableBytes = $strStream.ToArray()
[System.Buffer]::BlockCopy([System.BitConverter]::GetBytes([uint32]$strTableBytes.Length), 0, $strTableBytes, 0, 4)
$sw.Dispose()
$strStream.Dispose()

$numSyms = if ($isX86) { [uint32]3 } else { [uint32]2 }
$rawDataOff = [uint32](20 + 40) # COFF Header (20) + 1 Section Header (40)
$symTabOff  = [uint32]($rawDataOff + $payload.Length)

$objPath = Join-Path $dir "lazcpp_embedded_payload_$Arch.obj"
$fs = [System.IO.File]::Create($objPath)
$ow = New-Object System.IO.BinaryWriter($fs)

# COFF File Header (20 bytes)
$ow.Write($machine)
$ow.Write([uint16]1)          # NumberOfSections
$ow.Write([uint32]0)          # TimeDateStamp
$ow.Write($symTabOff)         # PointerToSymbolTable
$ow.Write($numSyms)           # NumberOfSymbols
$ow.Write([uint16]0)          # SizeOfOptionalHeader
$ow.Write([uint16]0)          # Characteristics

# Section Header: .rdata (40 bytes)
$secName = [byte[]]@(0x2E, 0x72, 0x64, 0x61, 0x74, 0x61, 0x00, 0x00) # ".rdata\0\0"
$ow.Write($secName)
$ow.Write([uint32]0)          # VirtualSize
$ow.Write([uint32]0)          # VirtualAddress
$ow.Write([uint32]$payload.Length) # SizeOfRawData
$ow.Write($rawDataOff)        # PointerToRawData
$ow.Write([uint32]0)          # PointerToRelocations
$ow.Write([uint32]0)          # PointerToLinenumbers
$ow.Write([uint16]0)          # NumberOfRelocations
$ow.Write([uint16]0)          # NumberOfLinenumbers
# IMAGE_SCN_CNT_INITIALIZED_DATA (0x40) | ALIGN_16BYTES (0x00500000) | MEM_READ (0x40000000)
$ow.Write([uint32]0x40500040)

# Raw section payload
$ow.Write($payload)

# Symbol 0: lazcpp_embed_payload_start (18 bytes)
$ow.Write([uint32]0)
$ow.Write($offStart)
$ow.Write([uint32]0)          # Value = offset 0
$ow.Write([int16]1)           # SectionNumber = 1 (.rdata)
$ow.Write([uint16]0)          # Type
$ow.Write([byte]2)            # StorageClass = IMAGE_SYM_CLASS_EXTERNAL
$ow.Write([byte]0)            # NumberOfAuxSymbols

# Symbol 1: lazcpp_embed_payload_end (18 bytes)
$ow.Write([uint32]0)
$ow.Write($offEnd)
$ow.Write([uint32]$payload.Length) # Value = end offset
$ow.Write([int16]1)           # SectionNumber = 1 (.rdata)
$ow.Write([uint16]0)          # Type
$ow.Write([byte]2)            # StorageClass = IMAGE_SYM_CLASS_EXTERNAL
$ow.Write([byte]0)            # NumberOfAuxSymbols

if ($isX86) {
    # Symbol 2: @feat.00 = 1 (SafeSEH compatible marker for x86 MSVC linker)
    $ow.Write([System.Text.Encoding]::ASCII.GetBytes('@feat.00'))
    $ow.Write([uint32]1)
    $ow.Write([int16]-1)      # IMAGE_SYM_ABSOLUTE
    $ow.Write([uint16]0)
    $ow.Write([byte]3)        # IMAGE_SYM_CLASS_STATIC
    $ow.Write([byte]0)
}

# String Table
$ow.Write($strTableBytes)
$ow.Dispose()
$fs.Dispose()

# 3. Package .obj into standard MSVC static library .lib via lib.exe
$vsDev = Find-VsDevCmd
$vsArch = if ($isX86) { 'x86' } else { 'amd64' }
$machArg = if ($isX86) { '/MACHINE:X86' } else { '/MACHINE:X64' }
cmd /c "call `"$vsDev`" -arch=$vsArch -no_logo >nul 2>nul && lib /NOLOGO $machArg /OUT:`"$OutLib`" `"$objPath`""
if ($LASTEXITCODE -ne 0) { throw "lib.exe failed generating $OutLib" }
Remove-Item -LiteralPath $objPath -Force -ErrorAction SilentlyContinue

$rawMB  = [math]::Round($rawBytes.Length / 1MB, 2)
$libMB  = [math]::Round((Get-Item -LiteralPath $OutLib).Length / 1MB, 2)
Write-Host "PASS: generated $Arch embedded static library ($rawMB MB DLL -> $libMB MB .lib, tag=$tagHex) -> $OutLib"

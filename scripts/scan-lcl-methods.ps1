param(
    [Parameter(Mandatory = $true)]
    [string]$ClassName,
    [string]$LazarusDir = 'C:\lazarus'
)

$ErrorActionPreference = 'Stop'
$roots = @(
    (Join-Path $LazarusDir 'lcl'),
    (Join-Path $LazarusDir 'components\lazcontrols'),
    (Join-Path $LazarusDir 'components\datetimectrls'),
    (Join-Path $LazarusDir 'components\synedit'),
    (Join-Path $LazarusDir 'components\tachart')
)

$files = foreach ($r in $roots) {
    if (Test-Path -LiteralPath $r) {
        Get-ChildItem -LiteralPath $r -File | Where-Object { $_.Extension -in @('.pp', '.pas', '.inc') }
    }
}

$declRx = [regex]"(?i)^\s*$([regex]::Escape($ClassName))\s*=\s*class\b"
foreach ($f in $files) {
    $lines = [System.IO.File]::ReadAllLines($f.FullName)
    for ($i = 0; $i -lt $lines.Length; $i++) {
        if ($declRx.IsMatch($lines[$i]) -and $lines[$i] -notmatch ';\s*$') {
            Write-Host "=== Found $ClassName in $($f.FullName):$($i + 1) ==="
            $section = 'published'
            for ($j = $i + 1; $j -lt $lines.Length; $j++) {
                $ln = $lines[$j].Trim()
                if ($ln -match '^(?i)end\s*;') { break }
                if ($ln -match '^(?i)(private|protected|public|published|strict\s+private|strict\s+protected)\b') {
                    $section = $Matches[1].ToLowerInvariant()
                    continue
                }
                if ($section -eq 'public' -and $ln -match '^(?i)(procedure|function)\s+([A-Za-z_]\w*)\b') {
                    $mName = $Matches[2]
                    if ($mName -notmatch '^(CM|WM|CN|LM|Do|Set|Get|Create|Destroy|Free|Notification|DefineProperties|Loaded|Paint|Resize|WndProc)') {
                        Write-Host "  $ln"
                    }
                }
            }
            return
        }
    }
}
Write-Warning "Class definition not found for $ClassName under $LazarusDir"

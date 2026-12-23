param(
    [ValidateSet('x64', 'x86', 'all')]
    [string]$Arch = 'x64',
    [ValidateSet('release', 'debug')]
    [string]$Config = 'release',
    [ValidateSet('minimal', 'standard', 'lcl-all', 'full')]
    [string]$Preset = 'lcl-all',
    [string]$Features = '',
    [string]$ScanDir = '',
    [switch]$NoThirdParty,
    [string]$Lazbuild = '',
    [string]$SignCommand = '',
    [switch]$Static,
    [switch]$VerboseBuild
)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot

# Complete built-in class -> feature mapping matching src/laz_lfm.pas
$featureClasses = [ordered]@{
    core     = @('TForm','TFrame','TPanel','TGroupBox','TScrollBox','TSplitter','TPageControl','TTabSheet',
                 'TPaintBox','TImage','TButton','TLabel','TEdit','TMemo','TCheckBox','TRadioButton',
                 'TListBox','TComboBox','TMainMenu','TPopupMenu','TMenuItem','TStatusBar','TTimer')
    ext      = @('TFlowPanel','THeaderControl','TBevel','TShape','TScrollBar','TButtonPanel','TPairSplitter',
                 'TPairSplitterSide','TNotebook','TPage','TControlBar','TTabControl','TArrow','TBitBtn',
                 'TSpeedButton','TColorButton','TToggleBox','TStaticText','TLabeledEdit','TMaskEdit',
                 'TSpinEdit','TFloatSpinEdit','TDirectoryEdit','TFileNameEdit','TDateEdit','TTimeEdit',
                 'TCalcEdit','TRadioGroup','TCheckGroup','TCheckListBox','TComboBoxEx','TCheckComboBox',
                 'TColorBox','TColorListBox','TToolBar','TToolButton','TCoolBar','TActionList','TAction',
                 'TProgressBar','TTrackBar','TUpDown','TImageList','TTrayIcon','TIdleTimer',
                 'TApplicationProperties','TPopupNotifier')
    grids    = @('TStringGrid','TDrawGrid','TValueListEditor','TTreeView','TListView')
    datetime = @('TDateTimePicker','TCalendar')
    dialogs  = @('TOpenDialog','TSaveDialog','TSelectDirectoryDialog','TColorDialog','TFontDialog','TTaskDialog',
                 'TOpenPictureDialog','TSavePictureDialog','TFindDialog','TReplaceDialog','TCalculatorDialog','TCalendarDialog')
    shell    = @('TShellTreeView','TShellListView','TFileListBox','TFilterComboBox')
    lazctrls = @('TDividerBevel','TExtendedNotebook','TListFilterEdit','TListViewFilterEdit',
                 'TTreeFilterEdit','TCheckBoxThemed','TShortPathEdit')
    storage  = @('TIniPropStorage','TXMLPropStorage','TJSONPropStorage')
    printers = @('TPrintDialog','TPrinterSetupDialog','TPageSetupDialog')
    synedit  = @('TSynEdit','TSynCppSyn','TSynPasSyn','TSynHTMLSyn','TSynXMLSyn','TSynSQLSyn','TSynIniSyn','TSynPythonSyn')
    tachart  = @('TChart','TLineSeries','TBarSeries','TAreaSeries','TPieSeries')
}

$classToFeature = @{}
foreach ($kv in $featureClasses.GetEnumerator()) {
    foreach ($c in $kv.Value) { $classToFeature[$c] = $kv.Key }
}

# Discover 3rd-party/*/lazcpp_plugin.json plugins
$allPlugins = New-Object System.Collections.Generic.List[object]
$pluginClassMap = @{}
$thirdPartyDir = Join-Path $root '3rd-party'
if (-not $NoThirdParty -and (Test-Path -LiteralPath $thirdPartyDir)) {
    foreach ($pf in (Get-ChildItem -LiteralPath $thirdPartyDir -Filter 'lazcpp_plugin.json' -Recurse -File | Sort-Object FullName)) {
        $plugDir = Split-Path -Parent $pf.FullName
        $plug = Get-Content -LiteralPath $pf.FullName -Raw | ConvertFrom-Json
        if ($plug.PSObject.Properties['enabled'] -and ($plug.enabled -eq $false)) { continue }
        $safeName = ([string]$plug.name -replace '[^A-Za-z0-9_]', '_').ToUpperInvariant()
        $resolvedPaths = @()
        foreach ($rp in $plug.unit_paths) {
            $fullP = Join-Path $plugDir $rp
            if (Test-Path -LiteralPath $fullP) { $resolvedPaths += (Resolve-Path -LiteralPath $fullP).Path }
        }
        $pObj = [pscustomobject]@{
            Name      = [string]$plug.name
            Macro     = "LAZ_PLUGIN_$safeName"
            UnitPaths = $resolvedPaths
            Units     = @($plug.units)
            Classes   = @($plug.classes)
        }
        $allPlugins.Add($pObj)
        foreach ($c in $pObj.Classes) { $pluginClassMap[$c] = $pObj }
    }
}

function Resolve-Lazbuild([string]$Explicit) {
    if ($Explicit -and (Test-Path -LiteralPath $Explicit)) { return (Resolve-Path -LiteralPath $Explicit).Path }
    if ($env:LAZARUS_DIR) {
        $p = Join-Path $env:LAZARUS_DIR 'lazbuild.exe'
        if (Test-Path -LiteralPath $p) { return $p }
    }
    foreach ($p in @('C:\lazarus\lazbuild.exe', 'D:\lazarus\lazbuild.exe')) {
        if (Test-Path -LiteralPath $p) { return $p }
    }
    $cmd = Get-Command lazbuild.exe -ErrorAction SilentlyContinue
    if ($cmd) { return $cmd.Source }
    throw 'lazbuild.exe not found. Set LAZARUS_DIR or install Lazarus 4.4.'
}

# Resolve active features, active 3rd-party plugins, and optional -ScanDir custom class filter
$enabledFeatures = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
[void]$enabledFeatures.Add('core')
$activePlugins = New-Object System.Collections.Generic.List[object]
$customClasses = $null

if ($ScanDir) {
    $scanFull = (Resolve-Path -LiteralPath $ScanDir).Path
    Write-Host "=== Scanning project for LCL & 3rd-party classes: $scanFull ==="
    $found = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    $usedPlugins = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    [void]$found.Add('TForm')
    $files = Get-ChildItem -LiteralPath $scanFull -Recurse -File | Where-Object { $_.Extension -in @('.lfm', '.cpp', '.hpp', '.h', '.c') }
    foreach ($f in $files) {
        $txt = [System.IO.File]::ReadAllText($f.FullName)
        foreach ($m in [regex]::Matches($txt, '\b(T[A-Z][A-Za-z0-9_]+)\b')) {
            $cn = $m.Groups[1].Value
            if ($classToFeature.ContainsKey($cn)) {
                [void]$found.Add($cn)
                [void]$enabledFeatures.Add($classToFeature[$cn])
            } elseif ($pluginClassMap.ContainsKey($cn)) {
                [void]$found.Add($cn)
                $pObj = $pluginClassMap[$cn]
                if ($usedPlugins.Add($pObj.Name)) { $activePlugins.Add($pObj) }
            }
        }
        foreach ($m in [regex]::Matches($txt, 'laz::(?:widgets::)?([A-Z][A-Za-z0-9_]+)\b')) {
            $cn = 'T' + $m.Groups[1].Value
            if ($classToFeature.ContainsKey($cn)) {
                [void]$found.Add($cn)
                [void]$enabledFeatures.Add($classToFeature[$cn])
            } elseif ($pluginClassMap.ContainsKey($cn)) {
                [void]$found.Add($cn)
                $pObj = $pluginClassMap[$cn]
                if ($usedPlugins.Add($pObj.Name)) { $activePlugins.Add($pObj) }
            }
        }
    }
    $customClasses = @($found | Sort-Object)
    Write-Host "Scanned $($files.Count) files -> $($customClasses.Count) classes (features=$(($enabledFeatures | Sort-Object) -join ','), 3rd-party=$($activePlugins.Count))"
} elseif ($Features) {
    foreach ($f in ($Features -split ',')) {
        $ft = $f.Trim().ToLowerInvariant()
        if ($ft) {
            if (-not $featureClasses.Contains($ft)) { throw "Unknown feature: $ft" }
            [void]$enabledFeatures.Add($ft)
        }
    }
    if (-not $NoThirdParty) {
        foreach ($p in $allPlugins) { $activePlugins.Add($p) }
    }
} else {
    switch ($Preset) {
        'minimal'  { }
        'standard' {
            foreach ($f in @('ext','grids','datetime','dialogs')) { [void]$enabledFeatures.Add($f) }
            foreach ($p in $allPlugins) { $activePlugins.Add($p) }
        }
        'lcl-all'  {
            foreach ($f in @('ext','grids','datetime','dialogs','shell','lazctrls','storage')) { [void]$enabledFeatures.Add($f) }
            foreach ($p in $allPlugins) { $activePlugins.Add($p) }
        }
        'full'     {
            foreach ($f in @('ext','grids','datetime','dialogs','shell','lazctrls','storage','printers','synedit','tachart')) { [void]$enabledFeatures.Add($f) }
            foreach ($p in $allPlugins) { $activePlugins.Add($p) }
        }
    }
}

# Write build/generated/laz_active_features.inc (+ 3rd-party & optional ScanDir includes)
$genDir = Join-Path $root 'build\generated'
New-Item -ItemType Directory -Path $genDir -Force | Out-Null
$featIncPath = Join-Path $genDir 'laz_active_features.inc'
$featLines = @('// Auto-generated by scripts/build.ps1 — do not edit.')
foreach ($f in ($enabledFeatures | Sort-Object)) {
    if ($f -ne 'core') {
        $featLines += "{`$DEFINE LAZ_FEAT_$($f.ToUpperInvariant())}"
    }
}
$pluginUnitPaths = New-Object System.Collections.Generic.List[string]
if ($activePlugins.Count -gt 0) {
    $featLines += '{$DEFINE LAZ_HAS_3RDPARTY}'
    $usesUnits = New-Object System.Collections.Generic.List[string]
    $regClasses = New-Object System.Collections.Generic.List[string]
    foreach ($p in $activePlugins) {
        $featLines += "{`$DEFINE $($p.Macro)}"
        foreach ($up in $p.UnitPaths) { $pluginUnitPaths.Add($up) }
        foreach ($u in $p.Units) { $usesUnits.Add($u) }
        foreach ($c in $p.Classes) { $regClasses.Add("RegClass($c);") }
    }
    $usesText = if ($usesUnits.Count -gt 0) { ', ' + ($usesUnits -join ', ') } else { '' }
    [System.IO.File]::WriteAllText((Join-Path $genDir 'laz_3rdparty_uses.inc'), $usesText, [System.Text.UTF8Encoding]::new($false))
    [System.IO.File]::WriteAllLines((Join-Path $genDir 'laz_3rdparty_register.inc'), $regClasses, [System.Text.UTF8Encoding]::new($false))
}
if ($customClasses -ne $null) {
    $featLines += '{$DEFINE LAZ_CUSTOM_CLASS_FILTER}'
    $regIncPath = Join-Path $genDir 'laz_custom_register.inc'
    $regLines = @('// Auto-generated by scripts/build.ps1 -ScanDir')
    foreach ($c in $customClasses) { $regLines += "RegClass($c);" }
    [System.IO.File]::WriteAllLines($regIncPath, $regLines, [System.Text.UTF8Encoding]::new($false))
}
$newFeatContent = ($featLines -join "`n") + "`n"
$needForceRebuild = $true
if (Test-Path -LiteralPath $featIncPath) {
    $oldFeatContent = [System.IO.File]::ReadAllText($featIncPath)
    if ($oldFeatContent -eq $newFeatContent -and $customClasses -eq $null) { $needForceRebuild = $false }
}
[System.IO.File]::WriteAllText($featIncPath, $newFeatContent, [System.Text.UTF8Encoding]::new($false))

# Step 1: Regenerate src/laz_methods_gen.pas from spec/methods.json + 3rd-party plugins
& pwsh -NoProfile -File (Join-Path $PSScriptRoot 'gen-methods.ps1')
if ($LASTEXITCODE -ne 0) { throw 'Method dispatcher generation failed' }

# Select LPI (use lazcpp_full.lpi only when heavy external packages are enabled)
$needsHeavy = $enabledFeatures.Contains('printers') -or $enabledFeatures.Contains('synedit') -or $enabledFeatures.Contains('tachart')
$lpiRel = if ($needsHeavy) { 'src\lazcpp_full.lpi' } else { 'src\lazcpp.lpi' }
$lpi = Join-Path $root $lpiRel

$lb = Resolve-Lazbuild $Lazbuild
$arches = if ($Arch -eq 'all') { @('x64', 'x86') } else { @($Arch) }
$pluginNamesStr = if ($activePlugins.Count -gt 0) { ($activePlugins | ForEach-Object { $_.Name }) -join ',' } else { 'none' }

foreach ($a in $arches) {
    $bm = if ($a -eq 'x86') { 'Win32' } elseif ($Config -eq 'debug') { 'Win64Debug' } else { 'Win64' }
    Write-Host "=== Building lazcpp ($a / $Config / preset=$Preset / features=$(($enabledFeatures | Sort-Object) -join ',') / 3rd-party=$pluginNamesStr) ==="
    New-Item -ItemType Directory -Path (Join-Path $root "build\bin\$a") -Force | Out-Null
    $lbArgs = @("--bm=$bm", '--opt=-dLAZ_USE_GENERATED_FEATURES')
    if (-not $VerboseBuild) {
        $lbArgs += @('--opt=-vh-', '--opt=-vn-')
    }
    foreach ($up in $pluginUnitPaths) {
        $lbArgs += "--opt=-Fu$up"
    }
    if ($needForceRebuild) { $lbArgs += '-B' }
    $lbArgs += $lpi
    & $lb @lbArgs
    if ($LASTEXITCODE -ne 0) { throw "lazbuild failed for $a (exit $LASTEXITCODE)" }
    $dll = Join-Path $root "build\bin\$a\lazcpp.dll"
    if (-not (Test-Path -LiteralPath $dll)) { throw "Missing output DLL: $dll" }
    & pwsh -NoProfile -File (Join-Path $PSScriptRoot 'gen-import-lib.ps1') -DllPath $dll -Arch $a
    if ($LASTEXITCODE -ne 0) { throw "Import library generation failed for $a" }
    & pwsh -NoProfile -File (Join-Path $PSScriptRoot 'gen-embedded-lib.ps1') -DllPath $dll -Arch $a -SignCommand $SignCommand
    if ($LASTEXITCODE -ne 0) { throw "Embedded static library generation failed for $a" }
    if ($Static) {
        $compiledSub = if ($Config -eq 'debug') { "$a-debug" } else { $a }
        if ($lpiRel -match 'full') { $compiledSub += '-full' }
        $staticArgs = @{
            Arch           = $a
            LpiRel         = $lpiRel
            CompiledSubDir = $compiledSub
        }
        if ($env:LAZARUS_DIR) { $staticArgs.LazarusDir = $env:LAZARUS_DIR }
        if ($pluginUnitPaths.Count -gt 0) {
            $staticArgs.PluginUnitPaths = ($pluginUnitPaths -join ';')
        }
        & (Join-Path $PSScriptRoot 'gen-static-lib.ps1') @staticArgs
    }
}

# Step 2: Regenerate include/lazcpp_widgets.hpp from built x64 DLL RTTI + spec/methods.json + 3rd-party
$x64DllPath = Join-Path $root 'build\bin\x64\lazcpp.dll'
if ((Test-Path -LiteralPath $x64DllPath) -and (-not $ScanDir) -and (-not $Features) -and (-not $NoThirdParty) -and ($Preset -in @('lcl-all', 'full'))) {
    & pwsh -NoProfile -File (Join-Path $PSScriptRoot 'gen-widgets.ps1') -DllPath $x64DllPath
    if ($LASTEXITCODE -ne 0) { throw 'Widget header generation failed' }
}

# Step 3: Assemble build/sdk
$sdkDir = Join-Path $root 'build\sdk'
$sdkInc = Join-Path $sdkDir 'include'
New-Item -ItemType Directory -Path $sdkInc -Force | Out-Null

foreach ($hdr in @('lazcpp.h', 'lazcpp.hpp', 'lazcpp_embedded.hpp', 'lazcpp_widgets.hpp', 'lazcpp_inspect.hpp')) {
    $hp = Join-Path $root "include\$hdr"
    if (Test-Path -LiteralPath $hp) {
        Copy-Item -LiteralPath $hp -Destination (Join-Path $sdkInc $hdr) -Force
    }
}
$splitSrc = Join-Path $root 'include\lazcpp'
$splitDst = Join-Path $sdkInc 'lazcpp'
if (Test-Path -LiteralPath $splitDst) {
    Remove-Item -LiteralPath $splitDst -Recurse -Force
}
if (Test-Path -LiteralPath $splitSrc) {
    Copy-Item -LiteralPath $splitSrc -Destination $sdkInc -Recurse -Force
}
Copy-Item -LiteralPath (Join-Path $root 'cmake\lazcppConfig.cmake') -Destination (Join-Path $sdkDir 'lazcppConfig.cmake') -Force
Copy-Item -LiteralPath (Join-Path $root 'cmake\lazcpp_app.manifest') -Destination (Join-Path $sdkDir 'lazcpp_app.manifest') -Force
Copy-Item -LiteralPath (Join-Path $root 'cmake\lazcpp_app.rc') -Destination (Join-Path $sdkDir 'lazcpp_app.rc') -Force
$sdkScripts = Join-Path $sdkDir 'scripts'
New-Item -ItemType Directory -Path $sdkScripts -Force | Out-Null
Copy-Item -LiteralPath (Join-Path $root 'scripts\lfm2hpp.py') -Destination (Join-Path $sdkScripts 'lfm2hpp.py') -Force

foreach ($a in @('x64', 'x86')) {
    $srcBin = Join-Path $root "build\bin\$a"
    if (Test-Path -LiteralPath (Join-Path $srcBin 'lazcpp.dll')) {
        $dstBin = Join-Path $sdkDir $a
        New-Item -ItemType Directory -Path $dstBin -Force | Out-Null
        foreach ($f in @('lazcpp.dll', 'lazcpp.lib', 'lazcpp.def', 'lazcpp_embedded.lib', 'lazcpp_static.lib', 'lazcpp_lcl.res', 'lazcpp_lcl_res.obj', 'static_reg_classes.txt')) {
            $p = Join-Path $srcBin $f
            if (Test-Path -LiteralPath $p) { Copy-Item -LiteralPath $p -Destination (Join-Path $dstBin $f) -Force }
        }
    }
}

Write-Host "PASS: lazcpp SDK ready -> $sdkDir"

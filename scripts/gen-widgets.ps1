param(
    [string]$DllPath = '',
    [string]$SpecPath = '',
    [string]$OutHeader = '',
    [string]$OutJson = ''
)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
if (-not $DllPath)   { $DllPath   = Join-Path $root 'build\bin\x64\lazcpp.dll' }
if (-not $SpecPath)  { $SpecPath  = Join-Path $root 'spec\methods.json' }
if (-not $OutHeader) { $OutHeader = Join-Path $root 'include\lazcpp_widgets.hpp' }
if (-not $OutJson)   { $OutJson   = Join-Path $root 'build\rtti_catalog.json' }

if (-not (Test-Path -LiteralPath $DllPath)) {
    throw "lazcpp.dll not found: $DllPath (run .\build.bat first)"
}
$dllFull = (Resolve-Path -LiteralPath $DllPath).Path

Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;

public static class LazRttiDumper {
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    private static extern IntPtr LoadLibraryW(string lpLibFileName);

    [DllImport("kernel32.dll", CharSet = CharSet.Ansi, SetLastError = true)]
    private static extern IntPtr GetProcAddress(IntPtr hModule, string procName);

    [UnmanagedFunctionPointer(CallingConvention.StdCall)]
    private delegate IntPtr ExportRttiJsonDelegate();

    public static string DumpJson(string dllPath) {
        IntPtr mod = LoadLibraryW(dllPath);
        if (mod == IntPtr.Zero) {
            throw new Exception("LoadLibraryW failed for " + dllPath + ", win32=" + Marshal.GetLastWin32Error());
        }
        IntPtr fnPtr = GetProcAddress(mod, "laz_export_rtti_json");
        if (fnPtr == IntPtr.Zero) {
            throw new Exception("laz_export_rtti_json export not found in " + dllPath);
        }
        var fn = Marshal.GetDelegateForFunctionPointer<ExportRttiJsonDelegate>(fnPtr);
        IntPtr pStr = fn();
        if (pStr == IntPtr.Zero) return "{}";
        return Marshal.PtrToStringUTF8(pStr);
    }
}
"@

$jsonText = [LazRttiDumper]::DumpJson($dllFull)
$outJsonDir = Split-Path -Parent $OutJson
if ($outJsonDir) { New-Item -ItemType Directory -Path $outJsonDir -Force | Out-Null }
[System.IO.File]::WriteAllText($OutJson, $jsonText, [System.Text.UTF8Encoding]::new($false))

$meta = $jsonText | ConvertFrom-Json
if (-not $meta.classes -or $meta.classes.Count -eq 0) {
    throw 'RTTI JSON returned zero classes'
}

# Load declarative public methods from spec/methods.json + 3rd-party/*/lazcpp_plugin.json
$methodsByClass = @{}
function Add-DeclarativeMethods($methodItems) {
    foreach ($m in $methodItems) {
        foreach ($targetCls in $m.applies_to) {
            if (-not $methodsByClass.ContainsKey($targetCls)) {
                $methodsByClass[$targetCls] = New-Object System.Collections.Generic.List[object]
            }
            $methodsByClass[$targetCls].Add($m)
        }
    }
}
if (Test-Path -LiteralPath $SpecPath) {
    $spec = Get-Content -LiteralPath $SpecPath -Raw | ConvertFrom-Json
    Add-DeclarativeMethods $spec.methods
}
$thirdPartyDir = Join-Path $root '3rd-party'
if (Test-Path -LiteralPath $thirdPartyDir) {
    foreach ($pf in (Get-ChildItem -LiteralPath $thirdPartyDir -Filter 'lazcpp_plugin.json' -Recurse -File | Sort-Object FullName)) {
        $plug = Get-Content -LiteralPath $pf.FullName -Raw | ConvertFrom-Json
        if ($plug.PSObject.Properties['enabled'] -and ($plug.enabled -eq $false)) { continue }
        if ($plug.PSObject.Properties['methods'] -and $plug.methods) {
            Add-DeclarativeMethods $plug.methods
        }
    }
}

$cppKeywords = [System.Collections.Generic.HashSet[string]]::new([string[]]@(
    'alignas','alignof','and','and_eq','asm','auto','bitand','bitor','bool','break','case','catch',
    'char','char16_t','char32_t','class','compl','const','constexpr','const_cast','continue','decltype',
    'default','delete','do','double','dynamic_cast','else','enum','explicit','export','extern','false',
    'float','for','friend','goto','if','inline','int','long','mutable','namespace','new','noexcept',
    'not','not_eq','nullptr','operator','or','or_eq','private','protected','public','register',
    'reinterpret_cast','return','short','signed','sizeof','static','static_assert','static_cast',
    'struct','switch','template','this','thread_local','throw','true','try','typedef','typeid',
    'typename','union','unsigned','using','virtual','void','volatile','wchar_t','while','xor','xor_eq',
    'min','max','small','near','far','interface','ERROR','DELETE','IGNORE','IN','OUT','TRANSPARENT',
    'OPAQUE','ABSOLUTE','RELATIVE','NORMAL','NONE','OPTIONAL','DOMAIN','EOF'
))

# Methods already provided by ComponentBase / ControlBase / WinControlBase
$baseReserved = [System.Collections.Generic.HashSet[string]]::new([string[]]@(
    'name', 'tag', 'left', 'top', 'width', 'height', 'align', 'anchors',
    'caption', 'enabled', 'visible', 'hint', 'showHint', 'color', 'doubleBuffered',
    'onClick', 'onDblClick', 'parent', 'margin', 'padding', 'bounds',
    'show', 'hide', 'focus', 'focused', 'invalidate', 'repaint',
    'bringToFront', 'sendToBack', 'controlCount', 'hwnd', 'raw', 'aliveToken',
    'className', 'inheritsFrom', 'find', 'hasProp', 'setInt', 'getInt',
    'setBool', 'getBool', 'setFloat', 'getFloat', 'setStr', 'getStr',
    'setObj', 'getObj', 'onEvent', 'clearEvent', 'add', 'gridLayout',
    'fontSize', 'fontColor', 'fontBold', 'font', 'borderSpacing', 'childSizing',
    'onMouseEvent', 'onMouseDown', 'onMouseUp', 'onMouseMove', 'onMouseWheel',
    'onKeyEvent', 'onKeyDown', 'onKeyUp',
    'create', 'execute',
    'callMethodVoid', 'callMethodInt', 'callMethodBool', 'callMethodFloat',
    'callMethodStr', 'callMethodObj'
))

$keywordMap = @{
    'default'   = 'isDefault'
    'min'       = 'minValue'
    'max'       = 'maxValue'
    'auto'      = 'autoProp'
    'char'      = 'charProp'
    'short'     = 'shortProp'
    'int'       = 'intProp'
    'long'      = 'longProp'
    'float'     = 'floatProp'
    'double'    = 'doubleProp'
    'class'     = 'classProp'
    'struct'    = 'structProp'
    'enum'      = 'enumProp'
    'new'       = 'newProp'
    'delete'    = 'deleteProp'
    'operator'  = 'operatorProp'
    'switch'    = 'switchProp'
    'case'      = 'caseProp'
    'return'    = 'returnProp'
    'template'  = 'templateProp'
    'typename'  = 'typenameProp'
    'const'     = 'constProp'
    'static'    = 'staticProp'
    'virtual'   = 'virtualProp'
    'inline'    = 'inlineProp'
    'register'  = 'registerProp'
    'signed'    = 'signedProp'
    'unsigned'  = 'unsignedProp'
    'volatile'  = 'volatileProp'
    'true'      = 'trueProp'
    'false'     = 'falseProp'
    'small'     = 'smallProp'
    'near'      = 'nearProp'
    'far'       = 'farProp'
    'interface' = 'interfaceProp'
    'and'       = 'andProp'
    'or'        = 'orProp'
    'not'       = 'notProp'
    'xor'       = 'xorProp'
}

$dialogClasses = [System.Collections.Generic.HashSet[string]]::new([string[]]@(
    'TOpenDialog', 'TSaveDialog', 'TSelectDirectoryDialog',
    'TColorDialog', 'TFontDialog', 'TTaskDialog',
    'TOpenPictureDialog', 'TSavePictureDialog',
    'TFindDialog', 'TReplaceDialog', 'TCalculatorDialog', 'TCalendarDialog',
    'TPrintDialog', 'TPrinterSetupDialog', 'TPageSetupDialog'
))

# Smart sub-object proxy types for tkClass properties
$proxyTypeMap = @{
    'TStrings'              = '::laz::Strings'
    'TStringList'           = '::laz::Strings'
    'TFont'                 = '::laz::FontProxy'
    'TControlBorderSpacing' = '::laz::BorderSpacingProxy'
    'TControlChildSizing'   = '::laz::ChildSizingProxy'
    'TCanvas'               = '::laz::Canvas'
}

function To-CamelMethod([string]$pascalName) {
    if ([string]::IsNullOrEmpty($pascalName)) { return '' }
    $i = 0
    while ($i -lt $pascalName.Length -and [char]::IsUpper($pascalName[$i])) { $i++ }
    if ($i -eq 0) {
        $m = $pascalName
    } elseif ($i -eq $pascalName.Length) {
        $m = $pascalName.ToLowerInvariant()
    } elseif ($i -eq 1) {
        $m = $pascalName.Substring(0, 1).ToLowerInvariant() + $pascalName.Substring(1)
    } else {
        $m = $pascalName.Substring(0, $i - 1).ToLowerInvariant() + $pascalName.Substring($i - 1)
    }
    if ($keywordMap.ContainsKey($m)) { return $keywordMap[$m] }
    return $m
}

function Compute-EnumEntries([string[]]$rawVals) {
    # Keep canonical LCL enum names (e.g. stRoundRect, bsFrame, alClient) so they match
    # .lfm files & Lazarus docs 1:1 and never collide with Win32 UPPERCASE/PascalCase macros.
    $out = New-Object System.Collections.Generic.List[object]
    $used = [System.Collections.Generic.HashSet[string]]::new()
    foreach ($v in $rawVals) {
        $clean = $v
        if ($clean -notmatch '^[A-Za-z_][A-Za-z0-9_]*$') {
            $clean = 'e_' + ($clean -replace '[^A-Za-z0-9_]', '_')
        }
        if ($cppKeywords.Contains($clean) -or $used.Contains($clean)) {
            $clean = $clean + '_'
        }
        [void]$used.Add($clean)
        $out.Add([pscustomobject]@{ Cpp = $clean; Raw = $v })
    }
    return $out
}

# Collect all unique enums across all reflected classes
$enumCatalog = [ordered]@{}
foreach ($cls in $meta.classes) {
    foreach ($p in $cls.props) {
        if ($p.kind -eq 'enum' -and $p.enums -and $p.enums.Count -gt 0) {
            $tName = [string]$p.type
            if ($tName -match '^[A-Za-z_][A-Za-z0-9_]*$' -and -not $enumCatalog.Contains($tName)) {
                $enumCatalog[$tName] = Compute-EnumEntries ([string[]]$p.enums)
            }
        }
    }
}

$sb = [System.Text.StringBuilder]::new(524288)
[void]$sb.AppendLine('#ifndef LAZCPP_WIDGETS_HPP')
[void]$sb.AppendLine('#define LAZCPP_WIDGETS_HPP')
[void]$sb.AppendLine('')
[void]$sb.AppendLine('// ============================================================================')
[void]$sb.AppendLine('// AUTO-GENERATED by scripts/gen-widgets.ps1 from lazcpp.dll RTTI + spec/methods.json.')
[void]$sb.AppendLine("// Built-in LCL classes covered: $($meta.class_count), strongly-typed enums: $($enumCatalog.Count) (C ABI v$($meta.abi_version)).")
[void]$sb.AppendLine('// DO NOT EDIT BY HAND — regenerate with: pwsh -File scripts/gen-widgets.ps1')
[void]$sb.AppendLine('// ============================================================================')
[void]$sb.AppendLine('')
[void]$sb.AppendLine('#include "lazcpp.hpp"')
[void]$sb.AppendLine('')
[void]$sb.AppendLine('namespace laz {')
[void]$sb.AppendLine('')
[void]$sb.AppendLine('// ============================================================================')
[void]$sb.AppendLine('// Strongly-Typed LCL Enum Classes (auto-reflected from FPC TypInfo)')
[void]$sb.AppendLine('// ============================================================================')
[void]$sb.AppendLine('namespace enums {')
[void]$sb.AppendLine('')

foreach ($kv in $enumCatalog.GetEnumerator()) {
    $eName = $kv.Key
    $entries = $kv.Value
    [void]$sb.AppendLine("enum class $eName : int32_t {")
    for ($idx = 0; $idx -lt $entries.Count; $idx++) {
        $comma = if ($idx -lt $entries.Count - 1) { ',' } else { '' }
        [void]$sb.AppendLine("    $($entries[$idx].Cpp) = $idx$comma")
    }
    [void]$sb.AppendLine('};')
    [void]$sb.AppendLine("inline const char *toString($eName v) noexcept {")
    [void]$sb.AppendLine('    switch (v) {')
    foreach ($ent in $entries) {
        [void]$sb.AppendLine("        case ${eName}::$($ent.Cpp): return `"$($ent.Raw)`";")
    }
    [void]$sb.AppendLine('    }')
    [void]$sb.AppendLine('    return "";')
    [void]$sb.AppendLine('}')
    [void]$sb.AppendLine('')
}

[void]$sb.AppendLine('} // namespace enums')
[void]$sb.AppendLine('')
[void]$sb.AppendLine('// ============================================================================')
[void]$sb.AppendLine('// Strongly-Typed LCL Widget Classes (RTTI properties + sub-proxies + methods)')
[void]$sb.AppendLine('// ============================================================================')
[void]$sb.AppendLine('namespace widgets {')
[void]$sb.AppendLine('')

$totalMethods = 0
$totalDeclMethods = 0

foreach ($cls in $meta.classes) {
    $lclName = [string]$cls.name
    $cppName = if ($lclName.StartsWith('T') -and $lclName.Length -gt 1) { $lclName.Substring(1) } else { $lclName }
    $baseCls = if ($cls.is_wincontrol) {
        "::laz::WinControlBase<$cppName>"
    } elseif ($cls.is_control) {
        "::laz::ControlBase<$cppName>"
    } else {
        "::laz::ComponentBase<$cppName>"
    }

    [void]$sb.AppendLine("class $cppName : public $baseCls {")
    [void]$sb.AppendLine('public:')
    if ($cls.is_wincontrol) {
        [void]$sb.AppendLine("    using ::laz::WinControlBase<$cppName>::WinControlBase;")
    } elseif ($cls.is_control) {
        [void]$sb.AppendLine("    using ::laz::ControlBase<$cppName>::ControlBase;")
    } else {
        [void]$sb.AppendLine("    using ::laz::ComponentBase<$cppName>::ComponentBase;")
    }
    [void]$sb.AppendLine("    static constexpr const char *kLclClassName = `"$lclName`";")
    if ($cls.is_control) {
        [void]$sb.AppendLine("    static $cppName create(LazHandle owner, LazHandle parent = nullptr) {")
        [void]$sb.AppendLine("        return $cppName(LAZ_INVOKE(laz_create_control, kLclClassName, owner, parent));")
        [void]$sb.AppendLine('    }')
    } else {
        [void]$sb.AppendLine("    static $cppName create(LazHandle owner) {")
        [void]$sb.AppendLine("        return $cppName(LAZ_INVOKE(laz_create, kLclClassName, owner));")
        [void]$sb.AppendLine('    }')
    }

    if ($dialogClasses.Contains($lclName)) {
        [void]$sb.AppendLine('    bool execute() { return LAZ_INVOKE(laz_dialog_execute, this->h_) != 0; }')
    }

    $seen = [System.Collections.Generic.HashSet[string]]::new()
    foreach ($p in $cls.props) {
        $pName = [string]$p.name
        $kind  = [string]$p.kind
        $pType = [string]$p.type
        $ro    = [bool]$p.ro

        $mName = To-CamelMethod $pName
        if ([string]::IsNullOrEmpty($mName)) { continue }
        if ($baseReserved.Contains($mName)) { continue }
        if (-not $seen.Add($mName)) { continue }

        if ($kind -eq 'event') {
            if ($pType -eq 'TNotifyEvent') {
                [void]$sb.AppendLine("    $cppName &$mName(std::function<void()> fn) { return this->onEvent(`"$pName`", std::move(fn)); }")
                $totalMethods++
            }
            continue
        }

        switch ($kind) {
            'bool' {
                [void]$sb.AppendLine("    bool $mName() const { return this->getBool(`"$pName`"); }")
                if (-not $ro) {
                    [void]$sb.AppendLine("    $cppName &$mName(bool v) { return this->setBool(`"$pName`", v); }")
                }
                $totalMethods++
            }
            'int' {
                [void]$sb.AppendLine("    int64_t $mName() const { return this->getInt(`"$pName`"); }")
                if (-not $ro) {
                    [void]$sb.AppendLine("    $cppName &$mName(int64_t v) { return this->setInt(`"$pName`", v); }")
                }
                $totalMethods++
            }
            'float' {
                [void]$sb.AppendLine("    double $mName() const { return this->getFloat(`"$pName`"); }")
                if (-not $ro) {
                    [void]$sb.AppendLine("    $cppName &$mName(double v) { return this->setFloat(`"$pName`", v); }")
                }
                $totalMethods++
            }
            'enum' {
                [void]$sb.AppendLine("    std::string $mName() const { return this->getStr(`"$pName`"); }")
                if (-not $ro) {
                    if ($enumCatalog.Contains($pType)) {
                        [void]$sb.AppendLine("    $cppName &$mName(::laz::enums::$pType v) { return this->setStr(`"$pName`", ::laz::enums::toString(v)); }")
                    }
                    [void]$sb.AppendLine("    $cppName &$mName(const std::string &v) { return this->setStr(`"$pName`", v); }")
                }
                $totalMethods++
            }
            { $_ -in @('str', 'set') } {
                [void]$sb.AppendLine("    std::string $mName() const { return this->getStr(`"$pName`"); }")
                if (-not $ro) {
                    [void]$sb.AppendLine("    $cppName &$mName(const std::string &v) { return this->setStr(`"$pName`", v); }")
                }
                $totalMethods++
            }
            'obj' {
                if ($proxyTypeMap.ContainsKey($pType)) {
                    $proxyCls = $proxyTypeMap[$pType]
                    [void]$sb.AppendLine("    $proxyCls $mName() const { return $proxyCls(this->getObj(`"$pName`")); }")
                } else {
                    [void]$sb.AppendLine("    LazHandle $mName() const { return this->getObj(`"$pName`"); }")
                }
                if (-not $ro) {
                    [void]$sb.AppendLine("    $cppName &$mName(LazHandle v) { return this->setObj(`"$pName`", v); }")
                }
                $totalMethods++
            }
        }
    }

    # Merge declarative public methods from spec/methods.json
    if ($methodsByClass.ContainsKey($lclName)) {
        foreach ($dm in $methodsByClass[$lclName]) {
            $dmName = [string]$dm.name
            if (-not $seen.Add($dmName)) { continue }
            $paramList = New-Object System.Collections.Generic.List[string]
            $argBuild  = New-Object System.Collections.Generic.List[string]
            foreach ($a in $dm.args) {
                $defSuffix = if ($a.PSObject.Properties['default']) { " = $($a.default)" } else { '' }
                switch ($a.type) {
                    'int64'  { $paramList.Add("int64_t $($a.name)$defSuffix"); $argBuild.Add("::laz::detail::makeArgInt($($a.name))") }
                    'double' { $paramList.Add("double $($a.name)$defSuffix"); $argBuild.Add("::laz::detail::makeArgFloat($($a.name))") }
                    'bool'   { $paramList.Add("bool $($a.name)$defSuffix"); $argBuild.Add("::laz::detail::makeArgBool($($a.name))") }
                    'string' { $paramList.Add("const std::string &$($a.name)$defSuffix"); $argBuild.Add("::laz::detail::makeArgStr($($a.name).c_str())") }
                    'obj'    { $paramList.Add("LazHandle $($a.name)$defSuffix"); $argBuild.Add("::laz::detail::makeArgObj($($a.name))") }
                }
            }
            $paramsStr = $paramList -join ', '
            $argInit = if ($argBuild.Count -gt 0) { "LazVal a[] = {$($argBuild -join ', ')}; " } else { '' }
            $argPass = if ($argBuild.Count -gt 0) { "a, $($argBuild.Count)" } else { 'nullptr, 0' }
            switch ($dm.ret) {
                'void'   { [void]$sb.AppendLine("    $cppName &$dmName($paramsStr) { ${argInit}this->callMethodVoid(`"$($dm.id)`", $argPass); return *this; }") }
                'int64'  { [void]$sb.AppendLine("    int64_t $dmName($paramsStr) const { ${argInit}return this->callMethodInt(`"$($dm.id)`", $argPass); }") }
                'double' { [void]$sb.AppendLine("    double $dmName($paramsStr) const { ${argInit}return this->callMethodFloat(`"$($dm.id)`", $argPass); }") }
                'bool'   { [void]$sb.AppendLine("    bool $dmName($paramsStr) const { ${argInit}return this->callMethodBool(`"$($dm.id)`", $argPass); }") }
                'string' { [void]$sb.AppendLine("    std::string $dmName($paramsStr) const { ${argInit}return this->callMethodStr(`"$($dm.id)`", $argPass); }") }
                'obj'    { [void]$sb.AppendLine("    LazHandle $dmName($paramsStr) const { ${argInit}return this->callMethodObj(`"$($dm.id)`", $argPass); }") }
            }
            $totalDeclMethods++
        }
    }

    [void]$sb.AppendLine('};')
    [void]$sb.AppendLine('')
}

[void]$sb.AppendLine('} // namespace widgets')
[void]$sb.AppendLine('} // namespace laz')
[void]$sb.AppendLine('')
[void]$sb.AppendLine('#endif // LAZCPP_WIDGETS_HPP')

$outHdrDir = Split-Path -Parent $OutHeader
if ($outHdrDir) { New-Item -ItemType Directory -Path $outHdrDir -Force | Out-Null }
[System.IO.File]::WriteAllText($OutHeader, $sb.ToString(), [System.Text.UTF8Encoding]::new($false))

Write-Host "PASS: generated $OutHeader ($($meta.class_count) classes, $($enumCatalog.Count) enum classes, $totalMethods RTTI props/events, $totalDeclMethods declarative methods) + $OutJson"

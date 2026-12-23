#!/usr/bin/env python3
"""
gen-static-lazy-stubs.py — Generate on-demand lazy registration Pascal stub units
for lazcpp_static.lib / liblazcpp_static.a (B-21).

Strategy:
  1. Read core INITFINAL unit symbols directly from the compiled core lazcpp.o
     (COFF / ELF / Mach-O).
  2. For each enabled optional feature group (from laz_active_features.inc +
     3rd-party/*/lazcpp_plugin.json):
       - Compile a tiny probe program `laz_probe_group_<G>.pas` with `-s` to
         discover its EXACT FPC topological INIT$_$* / FINALIZE$_$* sequence
         and collect every transitive `.o` file in its link*.res / linkfiles*.res.
       - Subtract core units already initialized by lazcpp.o.
       - Emit and compile `laz_reg_group_<G>.pas` (once-guarded init calling
         LazStaticRunInitOnce, registering method/grid/dtp/tachart hooks).
       - Emit and compile `laz_reg_T<Class>.pas` for every non-core class in G.
  3. Emit and compile `laz_reg_all.pas` (force-link escape hatch for
     LAZCPP_STATIC_EAGER_ALL).
  4. Write `static_reg_classes.txt` and `extra_objs.list`.

Zero third-party Python dependencies (stdlib only).
"""
from __future__ import annotations

import argparse
import json
import os
import pathlib
import re
import shlex
import struct
import subprocess
import sys
from typing import Dict, List, Optional, Sequence, Set, Tuple

# (group_key, feature_macro_or_None, pas_units, classes)
BUILTIN_GROUPS: List[Tuple[str, str, List[str], List[str]]] = [
    (
        "ext",
        "LAZ_FEAT_EXT",
        [
            "Buttons", "Spin", "CheckLst", "MaskEdit", "ColorBox", "EditBtn",
            "ComboEx", "ActnList", "ButtonPanel", "PairSplitter", "Arrow", "PopupNotifier",
        ],
        [
            "TFlowPanel", "THeaderControl", "TBevel", "TShape", "TScrollBar",
            "TButtonPanel", "TPairSplitter", "TPairSplitterSide", "TNotebook", "TPage",
            "TControlBar", "TTabControl", "TArrow",
            "TBitBtn", "TSpeedButton", "TColorButton", "TToggleBox", "TStaticText",
            "TLabeledEdit", "TMaskEdit", "TSpinEdit", "TFloatSpinEdit",
            "TDirectoryEdit", "TFileNameEdit", "TDateEdit", "TTimeEdit", "TCalcEdit",
            "TRadioGroup", "TCheckGroup", "TCheckListBox",
            "TComboBoxEx", "TCheckComboBox", "TColorBox", "TColorListBox",
            "TToolBar", "TToolButton", "TCoolBar", "TActionList", "TAction",
            "TProgressBar", "TTrackBar", "TUpDown", "TImageList",
            "TTrayIcon", "TIdleTimer", "TApplicationProperties", "TPopupNotifier",
        ],
    ),
    (
        "grids",
        "LAZ_FEAT_GRIDS",
        ["Grids", "ValEdit"],
        ["TStringGrid", "TDrawGrid", "TValueListEditor", "TTreeView", "TListView"],
    ),
    (
        "datetime",
        "LAZ_FEAT_DATETIME",
        ["DateTimePicker", "Calendar"],
        ["TDateTimePicker", "TCalendar"],
    ),
    (
        "dialogs",
        "LAZ_FEAT_DIALOGS",
        ["Dialogs", "ExtDlgs"],
        [
            "TOpenDialog", "TSaveDialog", "TSelectDirectoryDialog",
            "TColorDialog", "TFontDialog", "TTaskDialog",
            "TOpenPictureDialog", "TSavePictureDialog",
            "TFindDialog", "TReplaceDialog", "TCalculatorDialog", "TCalendarDialog",
        ],
    ),
    (
        "shell",
        "LAZ_FEAT_SHELL",
        ["ShellCtrls", "FileCtrl"],
        ["TShellTreeView", "TShellListView", "TFileListBox", "TFilterComboBox"],
    ),
    (
        "lazctrls",
        "LAZ_FEAT_LAZCTRLS",
        [
            "DividerBevel", "ExtendedNotebook", "ListFilterEdit",
            "ListViewFilterEdit", "TreeFilterEdit", "CheckBoxThemed", "ShortPathEdit",
        ],
        [
            "TDividerBevel", "TExtendedNotebook",
            "TListFilterEdit", "TListViewFilterEdit", "TTreeFilterEdit",
            "TCheckBoxThemed", "TShortPathEdit",
        ],
    ),
    (
        "storage",
        "LAZ_FEAT_STORAGE",
        ["IniPropStorage", "XMLPropStorage", "JSONPropStorage"],
        ["TIniPropStorage", "TXMLPropStorage", "TJSONPropStorage"],
    ),
    (
        "printers",
        "LAZ_FEAT_PRINTERS",
        ["PrintersDlgs"],
        ["TPrintDialog", "TPrinterSetupDialog", "TPageSetupDialog"],
    ),
    (
        "synedit",
        "LAZ_FEAT_SYNEDIT",
        [
            "SynEdit", "SynHighlighterCpp", "SynHighlighterPas",
            "SynHighlighterHTML", "SynHighlighterXML", "SynHighlighterSQL",
            "SynHighlighterIni", "SynHighlighterPython",
        ],
        [
            "TSynEdit", "TSynCppSyn", "TSynPasSyn", "TSynHTMLSyn",
            "TSynXMLSyn", "TSynSQLSyn", "TSynIniSyn", "TSynPythonSyn",
        ],
    ),
    (
        "tachart",
        "LAZ_FEAT_TACHART",
        ["TAGraph", "TASeries", "TACustomSeries"],
        ["TChart", "TLineSeries", "TBarSeries", "TAreaSeries", "TPieSeries"],
    ),
]


def parse_active_features(inc_path: pathlib.Path) -> Set[str]:
    if not inc_path.is_file():
        return set()
    txt = inc_path.read_text(encoding="utf-8", errors="replace")
    return set(re.findall(r"\{\$DEFINE\s+([A-Za-z0-9_]+)\}", txt))


def load_3rdparty_groups(root: pathlib.Path, active_defs: Set[str]) -> List[Tuple[str, str, List[str], List[str], List[dict]]]:
    tp = root / "3rd-party"
    if not tp.is_dir():
        return []
    out: List[Tuple[str, str, List[str], List[str], List[dict]]] = []
    for pf in sorted(tp.rglob("lazcpp_plugin.json")):
        plug = json.loads(pf.read_text(encoding="utf-8"))
        if plug.get("enabled", True) is False:
            continue
        macro = plug.get("feature_define", "")
        slug = re.sub(r"[^a-z0-9_]", "_", str(plug.get("name", pf.parent.name)).lower())
        plugin_macro = f"LAZ_PLUGIN_{slug.upper()}"
        if macro:
            if macro not in active_defs:
                continue
        elif plugin_macro not in active_defs:
            continue
        units = list(plug.get("units", []))
        classes = list(plug.get("classes", []))
        methods = list(plug.get("methods", []))
        if not units or not classes:
            continue
        out.append((f"plugin_{slug}", macro or plugin_macro, units, classes, methods))
    return out


def _read_coff_initfinal(data: bytes) -> List[Tuple[Optional[str], Optional[str]]]:
    machine, nsec, _ts, psym, nsym, optsz, _chars = struct.unpack_from("<HHIIIHH", data, 0)
    is_64 = machine == 0x8664
    ptr_sz = 8 if is_64 else 4
    str_off = psym + nsym * 18
    str_len = struct.unpack_from("<I", data, str_off)[0] if str_off + 4 <= len(data) else 0
    strtab = data[str_off : str_off + str_len]

    def symname(raw: bytes) -> str:
        if raw[:4] == b"\x00\x00\x00\x00":
            o = struct.unpack_from("<I", raw, 4)[0]
            e = strtab.find(b"\x00", o)
            return (strtab[o:] if e < 0 else strtab[o:e]).decode("utf-8", "replace")
        return raw.rstrip(b"\x00").decode("utf-8", "replace")

    sym_list: List[Tuple[str, int]] = []
    i = 0
    while i < nsym:
        off = psym + i * 18
        name = symname(data[off : off + 8])
        _val, secnum, _typ, _scls, naux = struct.unpack_from("<IhHBB", data, off + 8)
        sym_list.append((name, secnum))
        for _ in range(naux):
            sym_list.append(("", 0))
        i += 1 + naux

    target_sec = next((sc for nm, sc in sym_list if nm == "INITFINAL" and sc > 0), 0)
    if target_sec == 0:
        return []
    so = 20 + optsz + (target_sec - 1) * 40
    _vs, _va, rsz, praw, prel, _pln, nrel, _nln, schars = struct.unpack_from("<IIIIIIHHI", data, so + 8)
    if rsz < ptr_sz * 2:
        return []
    if (schars & 0x01000000) and nrel == 0xFFFF:
        real_nrel = struct.unpack_from("<I", data, prel)[0]
        start_r = 1
    else:
        real_nrel = nrel
        start_r = 0

    header_sz = ptr_sz * 2
    entries_by_idx: Dict[int, List[Optional[str]]] = {}
    for r in range(start_r, real_nrel):
        ro = prel + r * 10
        rva, rsym, rtype = struct.unpack_from("<IIH", data, ro)
        if rtype == 0 or rva < header_sz or rsym >= len(sym_list):
            continue
        sym = sym_list[rsym][0]
        if not (sym.startswith("INIT$_$") or sym.startswith("FINALIZE$_$")):
            continue
        idx = (rva - header_sz) // (ptr_sz * 2)
        slot = 0 if ((rva - header_sz) % (ptr_sz * 2)) == 0 else 1
        entries_by_idx.setdefault(idx, [None, None])[slot] = sym

    return [(v[0], v[1]) for _, v in sorted(entries_by_idx.items())]


def _read_elf_initfinal(obj_path: pathlib.Path) -> List[Tuple[Optional[str], Optional[str]]]:
    is_64 = obj_path.read_bytes()[4] == 2
    ptr_sz = 8 if is_64 else 4
    header_sz = ptr_sz * 2
    out = subprocess.check_output(["readelf", "-rW", str(obj_path)], text=True, errors="replace")
    in_sec = False
    entries_by_idx: Dict[int, List[Optional[str]]] = {}
    for line in out.splitlines():
        if line.startswith("Relocation section "):
            in_sec = "INITFINAL" in line
            continue
        if not in_sec:
            continue
        parts = line.split()
        if len(parts) < 5:
            continue
        sym = parts[4]
        if not (sym.startswith("INIT$_$") or sym.startswith("FINALIZE$_$")):
            continue
        try:
            rva = int(parts[0], 16)
        except ValueError:
            continue
        if rva < header_sz:
            continue
        idx = (rva - header_sz) // (ptr_sz * 2)
        slot = 0 if ((rva - header_sz) % (ptr_sz * 2)) == 0 else 1
        entries_by_idx.setdefault(idx, [None, None])[slot] = sym
    return [(v[0], v[1]) for _, v in sorted(entries_by_idx.items())]


def _read_macho_initfinal(obj_path: pathlib.Path) -> List[Tuple[Optional[str], Optional[str]]]:
    # Resolve the exact section & offset of _INITFINAL / INITFINAL before parsing
    # relocations so preceding globals in __DATA,__data never shift INIT/FINI slots.
    sym_out = subprocess.check_output(["nm", "-n", str(obj_path)], text=True, errors="replace")
    initfinal_addr: Optional[int] = None
    for line in sym_out.splitlines():
        parts = line.split()
        if len(parts) >= 3 and parts[2] in ("_INITFINAL", "INITFINAL"):
            initfinal_addr = int(parts[0], 16)
            break
    if initfinal_addr is None:
        return []

    # Determine section vmaddr and exact name containing initfinal_addr via otool -lv (macOS).
    ot_out = subprocess.check_output(["otool", "-lv", str(obj_path)], text=True, errors="replace")
    sec_base: Optional[int] = None
    sec_name: Optional[str] = None
    ptr_sz = 8
    cur_sec, cur_addr, cur_sz = "", None, 0
    for line in ot_out.splitlines():
        s = line.strip()
        if s.startswith("sectname "):
            cur_sec = s.split()[1]
        elif s.startswith("addr "):
            cur_addr = int(s.split()[1], 16)
        elif s.startswith("size "):
            cur_sz = int(s.split()[1], 16)
            if cur_addr is not None and cur_addr <= initfinal_addr < cur_addr + cur_sz:
                sec_base = cur_addr
                sec_name = cur_sec
                break
    if sec_base is None or sec_name is None:
        raise RuntimeError(f"Could not locate Mach-O section containing _INITFINAL in {obj_path}")
    rel_base = (initfinal_addr - sec_base) + ptr_sz * 2

    out = subprocess.check_output(["objdump", "-r", str(obj_path)], text=True, errors="replace")
    entries_by_off: Dict[int, List[Optional[str]]] = {}
    in_sec = False
    sec_re = re.compile(rf"[\[\s,]{re.escape(sec_name)}(?:[\]\s,:]|$)", re.I)
    for line in out.splitlines():
        if line.startswith("RELOCATION RECORDS FOR"):
            in_sec = bool(sec_re.search(line))
            continue
        if not in_sec:
            continue
        m = re.match(r"^\s*([0-9a-fA-F]+)\s+\S+\s+(_?(?:INIT|FINALIZE)\$_\$\S+)", line)
        if not m:
            continue
        off = int(m.group(1), 16)
        if off < rel_base:
            continue
        idx = (off - rel_base) // (ptr_sz * 2)
        slot = 0 if ((off - rel_base) % (ptr_sz * 2)) == 0 else 1
        entries_by_off.setdefault(idx, [None, None])[slot] = m.group(2)
    return [(v[0], v[1]) for _, v in sorted(entries_by_off.items())]


def read_initfinal_pairs(obj_path: pathlib.Path, obj_fmt: str) -> List[Tuple[Optional[str], Optional[str]]]:
    if obj_fmt == "coff":
        return _read_coff_initfinal(obj_path.read_bytes())
    if obj_fmt == "elf":
        return _read_elf_initfinal(obj_path)
    if obj_fmt == "macho":
        return _read_macho_initfinal(obj_path)
    raise ValueError(f"Unsupported object format: {obj_fmt}")


def unit_key(sym: Optional[str]) -> Optional[str]:
    if not sym:
        return None
    s = sym.lstrip("_")
    for pfx in ("INIT$_$", "FINALIZE$_$"):
        if s.startswith(pfx):
            return s[len(pfx) :]
    return s


def abi_sym_expr(name: str) -> str:
    return (
        "{$IF DEFINED(CPU386) AND DEFINED(MSWINDOWS)}'_" + name + "@0'"
        "{$ELSEIF DEFINED(DARWIN)}'_" + name + "'"
        "{$ELSE}'" + name + "'{$ENDIF}"
    )


def emit_group_method_handler(
    group_key: str,
    ws: str,
    plugin_methods: List[dict],
) -> Tuple[str, str]:
    """Return (helper_code, registration_stmt) for group_key's optional method dispatch."""
    body_lines: List[str] = []
    if group_key == "ext":
        body_lines.extend([
            "  if (Obj is TCheckListBox) then",
            "  begin",
            "    if SameText(MName, 'SetItemChecked') then",
            "    begin",
            "      if (ArgI(0) >= 0) and (ArgI(0) < TCheckListBox(Obj).Count) then TCheckListBox(Obj).Checked[ArgI(0)] := ArgB(1);",
            "      Handled := True;",
            "    end",
            "    else if SameText(MName, 'IsItemChecked') then",
            "    begin",
            "      if (ArgI(0) >= 0) and (ArgI(0) < TCheckListBox(Obj).Count) then RetB := TCheckListBox(Obj).Checked[ArgI(0)] else RetB := False;",
            "      if OutRet <> nil then begin OutRet^.Kind := LAZ_ARG_BOOL; if RetB then OutRet^.I := 1 else OutRet^.I := 0; end;",
            "      Handled := True;",
            "    end",
            "    else if SameText(MName, 'CheckAll') then",
            "    begin",
            "      if ArgB(0) then TCheckListBox(Obj).CheckAll(cbChecked) else TCheckListBox(Obj).CheckAll(cbUnchecked);",
            "      Handled := True;",
            "    end;",
            "  end;",
        ])
    elif group_key == "grids":
        body_lines.extend([
            "  if (Obj is TStringGrid) then",
            "  begin",
            "    if SameText(MName, 'AutoSizeColumns') then begin TStringGrid(Obj).AutoSizeColumns; Handled := True; end",
            "    else if SameText(MName, 'AutoSizeColumn') then begin TStringGrid(Obj).AutoSizeColumn(ArgI(0)); Handled := True; end",
            "    else if SameText(MName, 'SortColRow') then begin TStringGrid(Obj).SortColRow(ArgB(0), ArgI(1)); Handled := True; end",
            "    else if SameText(MName, 'InsertRow') then begin TStringGrid(Obj).InsertColRow(False, ArgI(0)); Handled := True; end",
            "    else if SameText(MName, 'DeleteRow') then begin TStringGrid(Obj).DeleteRow(ArgI(0)); Handled := True; end",
            "    else if SameText(MName, 'SaveToCSVFile') then begin TStringGrid(Obj).SaveToCSVFile(ArgS(0)); Handled := True; end",
            "    else if SameText(MName, 'LoadFromCSVFile') then begin TStringGrid(Obj).LoadFromCSVFile(ArgS(0)); Handled := True; end;",
            "  end;",
        ])
    elif group_key == "shell":
        body_lines.extend([
            "  if (Obj is TShellTreeView) and SameText(MName, 'GetPathFromSelected') then",
            "  begin",
            "    if TShellTreeView(Obj).Selected <> nil then RetS := TShellTreeView(Obj).GetPathFromNode(TShellTreeView(Obj).Selected) else RetS := '';",
            "    if OutRet <> nil then begin OutRet^.Kind := LAZ_ARG_STR; OutRet^.S := LazRetStr(RetS); end;",
            "    Handled := True;",
            "  end;",
        ])
    elif group_key == "synedit":
        body_lines.extend([
            "  if (Obj is TSynEdit) then",
            "  begin",
            "    if SameText(MName, 'LoadFromFile') then begin TSynEdit(Obj).Lines.LoadFromFile(ArgS(0)); Handled := True; end",
            "    else if SameText(MName, 'SaveToFile') then begin TSynEdit(Obj).Lines.SaveToFile(ArgS(0)); Handled := True; end",
            "    else if SameText(MName, 'GotoLine') then begin TSynEdit(Obj).CaretY := ArgI(0); Handled := True; end",
            "    else if SameText(MName, 'ClearAll') then begin TSynEdit(Obj).ClearAll; Handled := True; end;",
            "  end;",
        ])
    elif group_key == "tachart":
        body_lines.extend([
            "  if (Obj is TChart) then",
            "  begin",
            "    if SameText(MName, 'AddSeries') then",
            "    begin",
            "      if (ArgObj(0) <> nil) and (TObject(ArgObj(0)) is TBasicChartSeries) then TChart(Obj).AddSeries(TBasicChartSeries(ArgObj(0)));",
            "      Handled := True;",
            "    end",
            "    else if SameText(MName, 'ClearSeries') then begin TChart(Obj).ClearSeries; Handled := True; end",
            "    else if SameText(MName, 'ZoomFull') then begin TChart(Obj).ZoomFull; Handled := True; end;",
            "  end;",
            "  if (not Handled) and (Obj is TChartSeries) then",
            "  begin",
            "    if SameText(MName, 'AddXY') then",
            "    begin",
            "      RetI := TChartSeries(Obj).AddXY(ArgF(0), ArgF(1), ArgS(2));",
            "      if OutRet <> nil then begin OutRet^.Kind := LAZ_ARG_INT; OutRet^.I := RetI; end;",
            "      Handled := True;",
            "    end",
            "    else if SameText(MName, 'Clear') then begin TChartSeries(Obj).Clear; Handled := True; end",
            "    else if SameText(MName, 'Count') then",
            "    begin",
            "      RetI := TChartSeries(Obj).Count;",
            "      if OutRet <> nil then begin OutRet^.Kind := LAZ_ARG_INT; OutRet^.I := RetI; end;",
            "      Handled := True;",
            "    end;",
            "  end;",
        ])
    elif group_key.startswith("plugin_") and plugin_methods:
        for pm in plugin_methods:
            for cls in pm.get("applies_to", []):
                mid = pm.get("id", pm.get("name", ""))
                pas_body = pm.get("pascal", pm.get("pascal_body", ""))
                ret_t = pm.get("ret", "void")
                if mid and pas_body:
                    ret_assign = ""
                    if ret_t in ("int64", "int32", "int"):
                        ret_assign = " if OutRet <> nil then begin OutRet^.Kind := LAZ_ARG_INT; OutRet^.I := RetI; end;"
                    elif ret_t == "double":
                        ret_assign = " if OutRet <> nil then begin OutRet^.Kind := LAZ_ARG_FLOAT; OutRet^.F := RetF; end;"
                    elif ret_t == "bool":
                        ret_assign = " if OutRet <> nil then begin OutRet^.Kind := LAZ_ARG_BOOL; if RetB then OutRet^.I := 1 else OutRet^.I := 0; end;"
                    elif ret_t in ("str", "string"):
                        ret_assign = " if OutRet <> nil then begin OutRet^.Kind := LAZ_ARG_STR; OutRet^.S := LazRetStr(RetS); end;"
                    elif ret_t == "obj":
                        ret_assign = " if OutRet <> nil then begin OutRet^.Kind := LAZ_ARG_OBJ; OutRet^.Obj := RetObj; end;"
                    body_lines.append(
                        f"  if (not Handled) and (Obj is {cls}) and SameText(MName, '{mid}') then begin {pas_body}{ret_assign} Handled := True; end;"
                    )

    if not body_lines:
        return "", ""

    fn_name = f"LazMethodHandler_{group_key}"
    helper = "\n".join([
        f"function {fn_name}(Obj: TObject; const MName: string; ArgArr: PLazVal;",
        "  ArgCount: Int32; OutRet: PLazVal; out Handled: Boolean): Int32;",
        "  function ArgI(Idx: Int32): Int64;",
        "  begin",
        "    if (ArgArr <> nil) and (Idx >= 0) and (Idx < ArgCount) then",
        "    begin",
        "      if (ArgArr[Idx].Kind = LAZ_ARG_INT) or (ArgArr[Idx].Kind = LAZ_ARG_BOOL) then Result := ArgArr[Idx].I",
        "      else if ArgArr[Idx].Kind = LAZ_ARG_FLOAT then Result := Round(ArgArr[Idx].F)",
        "      else Result := 0;",
        "    end else Result := 0;",
        "  end;",
        "  function ArgB(Idx: Int32): Boolean;",
        "  begin Result := ArgI(Idx) <> 0; end;",
        "  function ArgF(Idx: Int32): Double;",
        "  begin",
        "    if (ArgArr <> nil) and (Idx >= 0) and (Idx < ArgCount) then",
        "    begin",
        "      if ArgArr[Idx].Kind = LAZ_ARG_FLOAT then Result := ArgArr[Idx].F",
        "      else if (ArgArr[Idx].Kind = LAZ_ARG_INT) or (ArgArr[Idx].Kind = LAZ_ARG_BOOL) then Result := Double(ArgArr[Idx].I)",
        "      else Result := 0.0;",
        "    end else Result := 0.0;",
        "  end;",
        "  function ArgS(Idx: Int32): string;",
        "  begin",
        "    if (ArgArr <> nil) and (Idx >= 0) and (Idx < ArgCount) and (ArgArr[Idx].Kind = LAZ_ARG_STR) and (ArgArr[Idx].S <> nil) then",
        "      Result := string(ArgArr[Idx].S)",
        "    else Result := '';",
        "  end;",
        "  function ArgObj(Idx: Int32): TLazHandle;",
        "  begin",
        "    if (ArgArr <> nil) and (Idx >= 0) and (Idx < ArgCount) and (ArgArr[Idx].Kind = LAZ_ARG_OBJ) then",
        "      Result := ArgArr[Idx].Obj",
        "    else Result := nil;",
        "  end;",
        "var",
        "  RetI: Int64; RetF: Double; RetB: Boolean; RetS: string; RetObj: TLazHandle;",
        "begin",
        "  Handled := False; Result := LAZ_OK; RetI := 0; RetF := 0.0; RetB := False; RetS := ''; RetObj := nil;",
        "  try",
        *body_lines,
        "  except",
        "    on E: Exception do",
        "    begin",
        "      LazSetError(LAZ_ERR_EXCEPTION, E.Message);",
        "      Result := LAZ_ERR_EXCEPTION;",
        "      Handled := True;",
        "    end;",
        "  end;",
        "end;",
    ])
    return helper, f"  LazStaticRegisterMethodHandler(@{fn_name});"


def emit_grids_hooks() -> Tuple[str, str]:
    helpers = """type
  TCustomGridAccess = class(TCustomGrid);
  TCustomDrawGridAccess = class(TCustomDrawGrid);
  PGridDispatchFrame = ^TGridDispatchFrame;
  TGridDispatchFrame = record
    Alive: Boolean;
    Prev: PGridDispatchFrame;
  end;
  TLazGridEventSlot = class(TComponent)
  public
    FPropName: string;
    FSelectCellCb: TLazSelectCellCb;
    FDrawCellCb: TLazDrawCellCb;
    FUserData: Pointer;
    FDtor: TLazDtorCb;
    FInCall: Integer;
    FDetached: Boolean;
    FActiveFrame: PGridDispatchFrame;
    destructor Destroy; override;
    procedure DetachOrFree;
    procedure BeginDispatch(var Frame: TGridDispatchFrame);
    procedure EndDispatch(var Frame: TGridDispatchFrame);
    procedure HandleSelectCell(Sender: TObject; aCol, aRow: Integer; var CanSelect: Boolean);
    procedure HandleDrawCell(Sender: TObject; aCol, aRow: Integer; aRect: TRect; aState: TGridDrawState);
  end;

destructor TLazGridEventSlot.Destroy;
var
  D: TLazDtorCb;
  U: Pointer;
  F: PGridDispatchFrame;
begin
  F := FActiveFrame;
  while F <> nil do
  begin
    F^.Alive := False;
    F := F^.Prev;
  end;
  FActiveFrame := nil;
  D := FDtor; U := FUserData; FDtor := nil; FUserData := nil;
  FSelectCellCb := nil; FDrawCellCb := nil;
  if Assigned(D) then try D(U); except end;
  inherited Destroy;
end;

procedure TLazGridEventSlot.BeginDispatch(var Frame: TGridDispatchFrame);
begin
  Frame.Alive := True;
  Frame.Prev := FActiveFrame;
  FActiveFrame := @Frame;
  Inc(FInCall);
end;

procedure TLazGridEventSlot.EndDispatch(var Frame: TGridDispatchFrame);
begin
  if not Frame.Alive then Exit;
  FActiveFrame := Frame.Prev;
  Dec(FInCall);
  if FDetached and (FInCall = 0) then Free;
end;

procedure TLazGridEventSlot.DetachOrFree;
begin
  FDetached := True;
  FSelectCellCb := nil;
  FDrawCellCb := nil;
  if FInCall = 0 then
    Free;
end;

procedure TLazGridEventSlot.HandleSelectCell(Sender: TObject; aCol, aRow: Integer; var CanSelect: Boolean);
var
  Allow: Int32;
  Cb: TLazSelectCellCb;
  U: Pointer;
  Frame: TGridDispatchFrame;
begin
  Cb := FSelectCellCb;
  U := FUserData;
  if not Assigned(Cb) then Exit;
  BeginDispatch(Frame);
  try
    if CanSelect then Allow := 1 else Allow := 0;
    try
      Cb(Sender, aCol, aRow, @Allow, U);
    except
      on E: Exception do LazSetError(LAZ_ERR_EXCEPTION, E.Message);
    end;
    CanSelect := Allow <> 0;
  finally
    EndDispatch(Frame);
  end;
end;

procedure TLazGridEventSlot.HandleDrawCell(Sender: TObject; aCol, aRow: Integer; aRect: TRect; aState: TGridDrawState);
var
  Mask: UInt32;
  Cv: TLazHandle;
  Cb: TLazDrawCellCb;
  U: Pointer;
  Frame: TGridDispatchFrame;
begin
  Cb := FDrawCellCb;
  U := FUserData;
  if not Assigned(Cb) then Exit;
  BeginDispatch(Frame);
  try
    Mask := 0;
    if gdSelected in aState then Mask := Mask or 1;
    if gdFocused in aState then Mask := Mask or 2;
    if gdFixed in aState then Mask := Mask or 4;
    if gdHot in aState then Mask := Mask or 8;
    if (Sender <> nil) and (Sender is TCustomGrid) then Cv := TCustomGrid(Sender).Canvas else Cv := nil;
    try
      Cb(Sender, Cv, aCol, aRow, aRect.Left, aRect.Top, aRect.Right, aRect.Bottom, Mask, U);
    except
      on E: Exception do LazSetError(LAZ_ERR_EXCEPTION, E.Message);
    end;
  finally
    EndDispatch(Frame);
  end;
end;

procedure LazRemoveGridSlots(OwnerComp: TComponent; const PropName: string; Keep: TLazGridEventSlot);
var I: Integer; C: TComponent;
begin
  if OwnerComp = nil then Exit;
  for I := OwnerComp.ComponentCount - 1 downto 0 do
  begin
    C := OwnerComp.Components[I];
    if (C is TLazGridEventSlot) and (C <> Keep) and (not TLazGridEventSlot(C).FDetached) and
       SameText(TLazGridEventSlot(C).FPropName, PropName) then
      TLazGridEventSlot(C).DetachOrFree;
  end;
end;

function LazStaticGridGetCellImpl(Grid: TLazHandle; Col, Row: Int32): PChar;
var G: TCustomStringGrid;
begin
  Result := PChar('');
  if (Grid <> nil) and (TObject(Grid) is TCustomStringGrid) then
  begin
    G := TCustomStringGrid(Grid);
    if (Col >= 0) and (Col < G.ColCount) and (Row >= 0) and (Row < G.RowCount) then
      Result := LazRetStr(G.Cells[Col, Row]);
  end;
end;

procedure LazStaticGridSetCellImpl(Grid: TLazHandle; Col, Row: Int32; Value: PChar);
var G: TCustomStringGrid;
begin
  if (Grid <> nil) and (TObject(Grid) is TCustomStringGrid) then
  begin
    G := TCustomStringGrid(Grid);
    if (Col >= 0) and (Col < G.ColCount) and (Row >= 0) and (Row < G.RowCount) then
      if Value <> nil then G.Cells[Col, Row] := string(Value) else G.Cells[Col, Row] := '';
  end;
end;

procedure LazStaticGridSetColWidthImpl(Grid: TLazHandle; Col, SizePx: Int32);
var G: TCustomGridAccess;
begin
  if (Grid <> nil) and (TObject(Grid) is TCustomGrid) then
  begin
    G := TCustomGridAccess(Grid);
    if (Col >= 0) and (Col < G.ColCount) then G.ColWidths[Col] := SizePx;
  end;
end;

procedure LazStaticGridSetRowHeightImpl(Grid: TLazHandle; Row, SizePx: Int32);
var G: TCustomGridAccess;
begin
  if (Grid <> nil) and (TObject(Grid) is TCustomGrid) then
  begin
    G := TCustomGridAccess(Grid);
    if (Row >= 0) and (Row < G.RowCount) then G.RowHeights[Row] := SizePx;
  end;
end;

procedure LazStaticGridClearImpl(Grid: TLazHandle);
begin
  if (Grid <> nil) and (TObject(Grid) is TCustomStringGrid) then
    TCustomStringGrid(Grid).Clean;
end;

procedure LazStaticVleSetValueImpl(Vle: TLazHandle; Key, Value: PChar);
var V: TValueListEditor; Val: string;
begin
  if (Vle <> nil) and (TObject(Vle) is TValueListEditor) and (Key <> nil) then
  begin
    V := TValueListEditor(Vle);
    if Value <> nil then Val := string(Value) else Val := '';
    V.Values[string(Key)] := Val;
  end;
end;

function LazStaticVleGetValueImpl(Vle: TLazHandle; Key: PChar): PChar;
begin
  Result := PChar('');
  if (Vle <> nil) and (TObject(Vle) is TValueListEditor) and (Key <> nil) then
    Result := LazRetStr(TValueListEditor(Vle).Values[string(Key)]);
end;

function LazStaticOnSelectCellImpl(Obj: TLazHandle; Cb: TLazSelectCellCb; UserData: Pointer; Dtor: TLazDtorCb): Int32;
var G: TCustomDrawGridAccess; Slot: TLazGridEventSlot;
begin
  Slot := nil;
  try
    if (Obj = nil) or not (TObject(Obj) is TCustomDrawGrid) then
    begin
      if Assigned(Dtor) then try Dtor(UserData); except end;
      LazSetError(LAZ_ERR_INVALID, 'laz_on_select_cell: expected TCustomDrawGrid');
      Exit(LAZ_ERR_INVALID);
    end;
    G := TCustomDrawGridAccess(Obj);
    if not Assigned(Cb) then
    begin
      G.OnSelectCell := nil; LazRemoveGridSlots(G, 'OnSelectCell', nil);
      if Assigned(Dtor) then try Dtor(UserData); except end;
      Exit(LAZ_OK);
    end;
    Slot := TLazGridEventSlot.Create(G);
    Slot.FPropName := 'OnSelectCell';
    Slot.FSelectCellCb := Cb;
    G.OnSelectCell := @Slot.HandleSelectCell;
    Slot.FUserData := UserData;
    Slot.FDtor := Dtor;
    LazRemoveGridSlots(G, 'OnSelectCell', Slot);
    Result := LAZ_OK;
  except
    on E: Exception do
    begin
      if Slot <> nil then Slot.Free;
      if Assigned(Dtor) then try Dtor(UserData); except end;
      LazSetError(LAZ_ERR_EXCEPTION, E.Message);
      Result := LAZ_ERR_EXCEPTION;
    end;
  end;
end;

function LazStaticOnDrawCellImpl(Obj: TLazHandle; Cb: TLazDrawCellCb; UserData: Pointer; Dtor: TLazDtorCb): Int32;
var G: TCustomDrawGridAccess; Slot: TLazGridEventSlot;
begin
  Slot := nil;
  try
    if (Obj = nil) or not (TObject(Obj) is TCustomDrawGrid) then
    begin
      if Assigned(Dtor) then try Dtor(UserData); except end;
      LazSetError(LAZ_ERR_INVALID, 'laz_on_draw_cell: expected TCustomDrawGrid');
      Exit(LAZ_ERR_INVALID);
    end;
    G := TCustomDrawGridAccess(Obj);
    if not Assigned(Cb) then
    begin
      G.OnDrawCell := nil; LazRemoveGridSlots(G, 'OnDrawCell', nil);
      if Assigned(Dtor) then try Dtor(UserData); except end;
      Exit(LAZ_OK);
    end;
    Slot := TLazGridEventSlot.Create(G);
    Slot.FPropName := 'OnDrawCell';
    Slot.FDrawCellCb := Cb;
    G.OnDrawCell := @Slot.HandleDrawCell;
    Slot.FUserData := UserData;
    Slot.FDtor := Dtor;
    LazRemoveGridSlots(G, 'OnDrawCell', Slot);
    Result := LAZ_OK;
  except
    on E: Exception do
    begin
      if Slot <> nil then Slot.Free;
      if Assigned(Dtor) then try Dtor(UserData); except end;
      LazSetError(LAZ_ERR_EXCEPTION, E.Message);
      Result := LAZ_ERR_EXCEPTION;
    end;
  end;
end;"""
    init_stmts = "\n".join([
        "  GLazStaticGridGetCell := @LazStaticGridGetCellImpl;",
        "  GLazStaticGridSetCell := @LazStaticGridSetCellImpl;",
        "  GLazStaticGridSetColWidth := @LazStaticGridSetColWidthImpl;",
        "  GLazStaticGridSetRowHeight := @LazStaticGridSetRowHeightImpl;",
        "  GLazStaticGridClear := @LazStaticGridClearImpl;",
        "  GLazStaticVleSetValue := @LazStaticVleSetValueImpl;",
        "  GLazStaticVleGetValue := @LazStaticVleGetValueImpl;",
        "  GLazStaticOnSelectCell := @LazStaticOnSelectCellImpl;",
        "  GLazStaticOnDrawCell := @LazStaticOnDrawCellImpl;",
    ])
    return helpers, init_stmts


def emit_datetime_hooks() -> Tuple[str, str]:
    helpers = """function LazStaticDtpGetUnixImpl(DtpObj: TLazHandle): Int64;
begin
  Result := 0;
  try
    if (DtpObj <> nil) and (TObject(DtpObj) is TDateTimePicker) then
      Result := DateTimeToUnix(TDateTimePicker(DtpObj).DateTime, False);
  except
    on E: Exception do LazSetError(LAZ_ERR_EXCEPTION, E.Message);
  end;
end;

procedure LazStaticDtpSetUnixImpl(DtpObj: TLazHandle; UnixTime: Int64);
begin
  try
    if (DtpObj <> nil) and (TObject(DtpObj) is TDateTimePicker) then
      TDateTimePicker(DtpObj).DateTime := UnixToDateTime(UnixTime, False);
  except
    on E: Exception do LazSetError(LAZ_ERR_EXCEPTION, E.Message);
  end;
end;"""
    init_stmts = "\n".join([
        "  GLazStaticDtpGetUnix := @LazStaticDtpGetUnixImpl;",
        "  GLazStaticDtpSetUnix := @LazStaticDtpSetUnixImpl;",
    ])
    return helpers, init_stmts


def emit_tachart_fini_hook() -> Tuple[str, str]:
    helpers = """{$IF DEFINED(LCLQT5) OR DEFINED(LCLQT6)}
procedure LazTAChartPreWidgetSetFini;
begin
  if Screen <> nil then
  begin
    FreeAndNil(IDEWindowCreators);
    FreeAndNil(IDEDialogLayoutList);
  end;
end;
{$ENDIF}"""
    init_stmts = "\n".join([
        "{$IF DEFINED(LCLQT5) OR DEFINED(LCLQT6)}",
        "  GLazStaticPreWidgetSetFini := @LazTAChartPreWidgetSetFini;",
        "{$ENDIF}",
    ])
    return helpers, init_stmts


def collect_probe_objects(probe_dir: pathlib.Path, obj_fmt: str) -> List[pathlib.Path]:
    found: List[pathlib.Path] = []
    if obj_fmt == "macho":
        lfls = sorted(probe_dir.glob("linkfiles*.res"))
        if not lfls:
            return []
        for raw in lfls[-1].read_text(encoding="utf-8", errors="replace").splitlines():
            p = raw.strip().strip('"')
            if not p or p.startswith("#"):
                continue
            cand = pathlib.Path(p) if os.path.isabs(p) else (probe_dir / os.path.basename(p))
            if cand.is_file() and cand.suffix in (".o", ".or"):
                found.append(cand)
        return found

    lrs = sorted(probe_dir.glob("link*.res"), key=lambda p: p.stat().st_mtime)
    if not lrs:
        return []
    txt = lrs[-1].read_text(encoding="utf-8", errors="replace")
    for m in re.finditer(r"INPUT\(([^)]+)\)", txt):
        for line in m.group(1).splitlines():
            p = line.strip().strip('"')
            if not p or p.startswith("-"):
                continue
            cand = pathlib.Path(p) if os.path.isabs(p) else (probe_dir / os.path.basename(p))
            if not cand.is_file():
                alt = probe_dir / os.path.basename(p)
                if alt.is_file():
                    cand = alt
            if cand.is_file() and cand.suffix in (".o", ".or"):
                found.append(cand)
    return found


def run_fpc(fpc_exe: str, base_args: Sequence[str], src: pathlib.Path, out_dir: pathlib.Path, extra: Sequence[str] = ()) -> None:
    cmd = [fpc_exe, *base_args, f"-FU{out_dir}", f"-FE{out_dir}", *extra, str(src)]
    proc = subprocess.run(cmd, cwd=str(out_dir), capture_output=True, text=True, errors="replace")
    if proc.returncode != 0:
        raise RuntimeError(f"fpc failed for {src.name} (rc={proc.returncode}):\n{proc.stdout}\n{proc.stderr}")


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--root", type=pathlib.Path, required=True)
    ap.add_argument("--fpc", required=True)
    ap.add_argument("--fpc-args", default=None, help="JSON list of common fpc flags (incl. -P, -T, -Fu, -dLCL*)")
    ap.add_argument("--fpc-args-file", type=pathlib.Path, default=None, help="Path to JSON file containing fpc flags")
    ap.add_argument("--core-obj", type=pathlib.Path, required=True, help="Compiled core lazcpp.o")
    ap.add_argument("--core-objs-file", type=pathlib.Path, required=True, help="List of core object paths already in archive")
    ap.add_argument("--features-inc", type=pathlib.Path, required=True)
    ap.add_argument("--work-dir", type=pathlib.Path, required=True)
    ap.add_argument("--obj-fmt", choices=("coff", "elf", "macho"), required=True)
    ap.add_argument("--ws", default="win32")
    ap.add_argument("--out-classes", type=pathlib.Path, required=True)
    ap.add_argument("--out-extra-objs", type=pathlib.Path, required=True)
    args = ap.parse_args()

    if args.fpc_args_file is not None:
        fpc_args: List[str] = json.loads(args.fpc_args_file.read_text(encoding="utf-8"))
    elif args.fpc_args is not None:
        fpc_args = json.loads(args.fpc_args)
    else:
        ap.error("Either --fpc-args or --fpc-args-file is required")
    active_defs = parse_active_features(args.features_inc)
    core_pairs = read_initfinal_pairs(args.core_obj, args.obj_fmt)
    core_units: Set[str] = set()
    for ini, fin in core_pairs:
        uk = unit_key(ini) or unit_key(fin)
        if uk:
            core_units.add(uk.upper())
    print(f"[lazy-stubs] Core INITFINAL units: {len(core_units)} ({args.obj_fmt})")

    core_obj_basenames: Set[str] = set()
    for line in args.core_objs_file.read_text(encoding="utf-8", errors="replace").splitlines():
        p = line.strip().strip('"')
        if p:
            b = os.path.basename(p)
            # Core stripped files may have NNN_ prefixes.
            b = re.sub(r"^\d{3}_", "", b)
            core_obj_basenames.add(b.lower())

    stub_dir = args.work_dir / "stubs"
    probe_root = args.work_dir / "probes"
    stub_dir.mkdir(parents=True, exist_ok=True)
    probe_root.mkdir(parents=True, exist_ok=True)

    # Assemble active groups (built-in + 3rd-party plugins).
    groups: List[Tuple[str, str, List[str], List[str], List[dict]]] = []
    for gkey, macro, units, classes in BUILTIN_GROUPS:
        if macro in active_defs:
            groups.append((gkey, macro, units, classes, []))
    groups.extend(load_3rdparty_groups(args.root, active_defs))

    extra_obj_paths: List[pathlib.Path] = []
    seen_extra_base: Set[str] = set(core_obj_basenames)
    skip_bases = {"crt1.o", "crtbegin.o", "crtend.o", "crti.o", "crtn.o", "si_dll.o", "si_prc.o", "dllprt0.o", "prt0.o", "sysinit.o", "sysinitpas.o"}

    all_class_stubs: List[Tuple[str, str]] = []  # (class_name, unit_name)
    stub_fpc_args = [*fpc_args, f"-Fi{args.root / 'src'}", f"-Fu{stub_dir}"]

    for gkey, _macro, units, classes, plugin_methods in groups:
        pdir = probe_root / gkey
        pdir.mkdir(parents=True, exist_ok=True)
        extra_probe_uses = list(units)
        if gkey == "tachart" and args.ws in ("qt5", "qt6"):
            extra_probe_uses.append("IDEWindowIntf")

        probe_pas = pdir / f"laz_probe_{gkey}.pas"
        probe_pas.write_text(
            f"program laz_probe_{gkey};\n"
            "{$mode objfpc}{$H+}\n"
            "uses\n  " + ", ".join(["Classes", "SysUtils", "Interfaces", *extra_probe_uses]) + ";\n"
            "begin\nend.\n",
            encoding="utf-8",
        )
        run_fpc(args.fpc, fpc_args, probe_pas, pdir, extra=("-s",))

        probe_obj = pdir / f"laz_probe_{gkey}.o"
        if not probe_obj.is_file():
            # On AArch64 (Linux arm64 / macOS arm64), `fpc -s` emits .s + ppas*.sh
            # instead of assembling directly with an internal assembler.
            ppas_cands = sorted(pdir.glob("ppas*.sh"))
            if ppas_cands:
                ppas_txt = ppas_cands[0].read_text(encoding="utf-8", errors="replace")
                if "echo Assembling " in ppas_txt:
                    asm_lines = []
                    for ln in ppas_txt.splitlines():
                        if ln.startswith("echo Linking "):
                            break
                        asm_lines.append(ln)
                    asm_sh = pdir / "asm_only.sh"
                    asm_sh.write_text("\n".join(asm_lines) + "\n", encoding="utf-8")
                    subprocess.run(["sh", str(asm_sh)], cwd=str(pdir), check=True)
        if not probe_obj.is_file():
            # On macOS/ELF sometimes .o is next to executable name without extension.
            cands = list(pdir.glob(f"laz_probe_{gkey}*.o"))
            if not cands:
                raise RuntimeError(f"Probe object not found for group '{gkey}' in {pdir}")
            probe_obj = cands[0]

        g_pairs = read_initfinal_pairs(probe_obj, args.obj_fmt)
        excl_pairs: List[Tuple[Optional[str], Optional[str]]] = []
        for ini, fin in g_pairs:
            uk = unit_key(ini) or unit_key(fin)
            if not uk:
                continue
            if uk.upper() in core_units:
                continue
            if uk.upper().startswith("LAZ_PROBE_"):
                continue
            excl_pairs.append((ini, fin))

        # Collect any new .o files brought in by this group's probe.
        for op in collect_probe_objects(pdir, args.obj_fmt):
            bn = op.name.lower()
            if bn.startswith("laz_probe_") or bn in skip_bases or bn.startswith("crt"):
                continue
            if bn not in seen_extra_base and op.suffix == ".o":
                seen_extra_base.add(bn)
                extra_obj_paths.append(op)

        # Build group stub unit.
        group_unit = f"laz_reg_group_{gkey}"
        extra_uses = ["Classes", "SysUtils", "Controls", "Forms", "laz_types", "laz_static_hooks", *units]
        if gkey == "grids":
            extra_uses.insert(0, "Types")
        if gkey == "datetime":
            extra_uses.insert(0, "DateUtils")
        if gkey == "ext":
            extra_uses.append("StdCtrls")
        if gkey == "tachart" and args.ws in ("qt5", "qt6"):
            extra_uses.append("IDEWindowIntf")

        ext_decls: List[str] = []
        call_lines: List[str] = []
        for idx, (ini, fin) in enumerate(excl_pairs):
            if ini:
                # On Darwin, FPC `external name` auto-prepends `_` to Mach-O symbols.
                ext_ini = ini[1:] if (args.obj_fmt == "macho" and ini.startswith("_")) else ini
                ext_decls.append(f"procedure _gi_{idx}; external name '{ext_ini}';")
            if fin:
                ext_fin = fin[1:] if (args.obj_fmt == "macho" and fin.startswith("_")) else fin
                ext_decls.append(f"procedure _gf_{idx}; external name '{ext_fin}';")
            i_expr = f"@_gi_{idx}" if ini else "nil"
            f_expr = f"@_gf_{idx}" if fin else "nil"
            call_lines.append(f"  LazStaticRunInitOnce({i_expr}, {f_expr});")

        m_helper, m_reg = emit_group_method_handler(gkey, args.ws, plugin_methods)
        extra_helpers: List[str] = []
        extra_inits: List[str] = []
        if m_helper:
            extra_helpers.append(m_helper)
            extra_inits.append(m_reg)
        if gkey == "grids":
            gh, gi = emit_grids_hooks()
            extra_helpers.append(gh)
            extra_inits.append(gi)
        elif gkey == "datetime":
            dh, di = emit_datetime_hooks()
            extra_helpers.append(dh)
            extra_inits.append(di)
        elif gkey == "tachart":
            th, ti = emit_tachart_fini_hook()
            extra_helpers.append(th)
            extra_inits.append(ti)

        g_src = stub_dir / f"{group_unit}.pas"
        g_src.write_text(
            "\n".join([
                f"unit {group_unit};",
                "{$mode objfpc}{$H+}",
                "{$I laz_abi.inc}",
                "interface",
                f"procedure LazEnsureGroup_{gkey};",
                "implementation",
                "uses",
                "  " + ", ".join(dict.fromkeys(extra_uses)) + ";",
                "",
                *ext_decls,
                "",
                *extra_helpers,
                "",
                "var",
                "  GGroupReady: Boolean = False;",
                "",
                f"procedure LazEnsureGroup_{gkey};",
                "begin",
                "  LazStaticLock;",
                "  try",
                "    if GGroupReady then Exit;",
                *["  " + ln for ln in call_lines],
                *["  " + ln for ln in extra_inits],
                "    GGroupReady := True;",
                "  finally",
                "    LazStaticUnlock;",
                "  end;",
                "end;",
                "end.",
                "",
            ]),
            encoding="utf-8",
        )
        run_fpc(args.fpc, stub_fpc_args, g_src, stub_dir, extra=("-Cn",))
        g_obj = stub_dir / f"{group_unit}.o"
        extra_obj_paths.append(g_obj)
        seen_extra_base.add(g_obj.name.lower())

        # Emit per-class stub units referencing only this group + its class VMT.
        for cls in classes:
            c_unit = f"laz_reg_{cls}"
            sym_name = f"laz_reg_{cls}"
            c_src = stub_dir / f"{c_unit}.pas"
            c_uses = ["laz_lfm", group_unit, "Controls", "Forms", "StdCtrls", "ExtCtrls", "ComCtrls", "Menus", "Dialogs", "ImgList", *units]
            c_src.write_text(
                "\n".join([
                    f"unit {c_unit};",
                    "{$mode objfpc}{$H+}",
                    "{$I laz_abi.inc}",
                    "interface",
                    f"procedure {sym_name}; {{$IFDEF MSWINDOWS}}stdcall{{$ELSE}}cdecl{{$ENDIF}};",
                    "implementation",
                    "uses",
                    "  " + ", ".join(dict.fromkeys(c_uses)) + ";",
                    f"procedure {sym_name}; {{$IFDEF MSWINDOWS}}stdcall{{$ELSE}}cdecl{{$ENDIF}}; public name {abi_sym_expr(sym_name)};",
                    "begin",
                    f"  LazEnsureGroup_{gkey};",
                    f"  LazStaticRegClass({cls});",
                    "end;",
                    "end.",
                    "",
                ]),
                encoding="utf-8",
            )
            run_fpc(args.fpc, stub_fpc_args, c_src, stub_dir, extra=("-Cn",))
            c_obj = stub_dir / f"{c_unit}.o"
            extra_obj_paths.append(c_obj)
            seen_extra_base.add(c_obj.name.lower())
            all_class_stubs.append((cls, c_unit))

        print(f"[lazy-stubs] Group '{gkey}': {len(excl_pairs)} exclusive INIT/FINI, {len(classes)} class stubs")

    # Emit force-link escape hatch laz_reg_all.pas (called via laz_static_eager_anchor.c).
    all_uses = [cu for _, cu in all_class_stubs]
    all_calls = [f"  {cu}.laz_reg_{cls};" for cls, cu in all_class_stubs]
    all_src = stub_dir / "laz_reg_all.pas"
    all_src.write_text(
        "\n".join([
            "unit laz_reg_all;",
            "{$mode objfpc}{$H+}",
            "{$I laz_abi.inc}",
            "interface",
            "procedure laz_reg_all_impl; {$IFDEF MSWINDOWS}stdcall{$ELSE}cdecl{$ENDIF};",
            "implementation",
            *(["uses " + ", ".join(all_uses) + ";"] if all_uses else []),
            f"procedure laz_reg_all_impl; {{$IFDEF MSWINDOWS}}stdcall{{$ELSE}}cdecl{{$ENDIF}}; public name {abi_sym_expr('laz_reg_all_impl')};",
            "begin",
            *all_calls,
            "end;",
            "end.",
            "",
        ]),
        encoding="utf-8",
    )
    run_fpc(args.fpc, stub_fpc_args, all_src, stub_dir, extra=("-Cn",))
    all_obj = stub_dir / "laz_reg_all.o"
    extra_obj_paths.append(all_obj)

    args.out_classes.parent.mkdir(parents=True, exist_ok=True)
    args.out_classes.write_text(
        "\n".join(sorted(cls for cls, _ in all_class_stubs)) + ("\n" if all_class_stubs else ""),
        encoding="utf-8",
    )
    args.out_extra_objs.parent.mkdir(parents=True, exist_ok=True)
    args.out_extra_objs.write_text(
        "\n".join(str(p) for p in extra_obj_paths) + ("\n" if extra_obj_paths else ""),
        encoding="utf-8",
    )
    print(f"[lazy-stubs] DONE: {len(all_class_stubs)} class stubs, {len(extra_obj_paths)} extra objects")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())

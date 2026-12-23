#!/usr/bin/env python3
"""
lfm2hpp.py — Generate C++11-C++23 strongly-typed UI binding headers (and optional
embedded .lfm payloads / wrapper hooks / static-registration stubs) from Lazarus
text .lfm files.

Zero third-party dependencies (Python 3.8+ standard library only).
"""
from __future__ import annotations

import argparse
import json
import os
import pathlib
import re
import shlex
import subprocess
import sys
from dataclasses import dataclass, field
from typing import Dict, List, Optional, Sequence, Set, Tuple

TPF0_MAGIC = b"TPF0"
UTF8_BOM = b"\xef\xbb\xbf"
MAX_RAW_STRING_BYTES = 15360  # Leaves safe margin under MSVC C2026 (16380 B).

CPP_KEYWORDS: Set[str] = {
    "alignas", "alignof", "and", "and_eq", "asm", "auto", "bitand", "bitor",
    "bool", "break", "case", "catch", "char", "char8_t", "char16_t", "char32_t",
    "class", "compl", "concept", "const", "consteval", "constexpr", "constinit",
    "const_cast", "continue", "co_await", "co_return", "co_yield", "decltype",
    "default", "delete", "do", "double", "dynamic_cast", "else", "enum",
    "explicit", "export", "extern", "false", "float", "for", "friend", "goto",
    "if", "inline", "int", "long", "mutable", "namespace", "new", "noexcept",
    "not", "not_eq", "nullptr", "operator", "or", "or_eq", "private",
    "protected", "public", "register", "reinterpret_cast", "requires", "return",
    "short", "signed", "sizeof", "static", "static_assert", "static_cast",
    "struct", "switch", "template", "this", "thread_local", "throw", "true",
    "try", "typedef", "typeid", "typename", "union", "unsigned", "using",
    "virtual", "void", "volatile", "wchar_t", "while", "xor", "xor_eq",
}

RESERVED_MEMBERS: Set[str] = {
    "rootClassName", "kLfmTransformed", "lfmBytes", "lfmData", "lfmSize",
    "bind", "loadAndBind",
}

WIN_MACRO_NAMES: Set[str] = {
    "DELETE", "ERROR", "IN", "OUT", "TRANSPARENT", "OPAQUE",
    "ABSOLUTE", "RELATIVE", "EOF", "IGNORE", "OPTIONAL",
    "small", "near", "far", "interface",
}

TRIGRAPH_SEQUENCES: Tuple[str, ...] = (
    "??=", "??/", "??'", "??(", "??)", "??!", "??<", "??>", "??-",
)

CORE_CLASSES: Set[str] = {
    "TForm", "TFrame",
    "TPanel", "TGroupBox", "TScrollBox", "TSplitter", "TPageControl", "TTabSheet",
    "TPaintBox", "TImage",
    "TButton", "TLabel", "TEdit", "TMemo",
    "TCheckBox", "TRadioButton", "TListBox", "TComboBox",
    "TMainMenu", "TPopupMenu", "TMenuItem", "TStatusBar", "TTimer",
}


@dataclass
class ComponentNode:
    name: str
    lcl_class: str
    kind: str  # object | inherited | inline
    bindable: bool  # False for root, unnamed, or descendants of `inline`


@dataclass
class ParsedLfm:
    root_name: str
    root_class: str
    components: List[ComponentNode] = field(default_factory=list)
    classes: Set[str] = field(default_factory=set)
    warnings: List[str] = field(default_factory=list)


@dataclass
class ClassMapping:
    cpp_type: str
    include_header: Optional[str]
    is_fallback: bool = False


class LfmParseError(ValueError):
    pass


def strip_utf8_bom(data: bytes) -> bytes:
    return data[3:] if data.startswith(UTF8_BOM) else data


def _is_ident_start(ch: str) -> bool:
    return ch.isalpha() or ch == "_"


def _is_ident_char(ch: str) -> bool:
    return ch.isalnum() or ch == "_"


def _skip_ws(text: str, pos: int) -> int:
    n = len(text)
    while pos < n and text[pos] in " \t\r\n":
        pos += 1
    return pos


def _read_ident(text: str, pos: int) -> Tuple[str, int]:
    n = len(text)
    start = pos
    while pos < n and _is_ident_char(text[pos]):
        pos += 1
    return text[start:pos], pos


def _skip_single_quoted(text: str, pos: int) -> int:
    """pos points at opening single quote."""
    n = len(text)
    pos += 1
    while pos < n:
        if text[pos] == "'":
            pos += 1
            if pos < n and text[pos] == "'":
                pos += 1
                continue
            return pos
        pos += 1
    raise LfmParseError("Unterminated single-quoted string literal in .lfm")


def _skip_balanced_block(text: str, pos: int, open_ch: str, close_ch: str) -> int:
    """Skip {..}, [..], (..), or <..> safely ignoring quoted strings inside."""
    n = len(text)
    if open_ch == "{":
        # Binary hex/byte blocks in Lazarus .lfm do not nest and contain no strings.
        end = text.find("}", pos + 1)
        if end < 0:
            raise LfmParseError("Unterminated '{...}' binary block in .lfm")
        return end + 1

    depth = 1
    pos += 1
    while pos < n and depth > 0:
        ch = text[pos]
        if ch == "'":
            pos = _skip_single_quoted(text, pos)
            continue
        if ch == "{":
            pos = _skip_balanced_block(text, pos, "{", "}")
            continue
        if ch == open_ch:
            depth += 1
        elif ch == close_ch:
            depth -= 1
        pos += 1
    if depth != 0:
        raise LfmParseError(f"Unterminated '{open_ch}...{close_ch}' block in .lfm")
    return pos


def _skip_hws(text: str, pos: int) -> int:
    n = len(text)
    while pos < n and text[pos] in " \t":
        pos += 1
    return pos


def _skip_object_header(text: str, pos: int) -> Tuple[str, str, int]:
    """Parse `<name>: <class> [[idx]]` or unnamed `<class> [[idx]]` after object/inherited/inline."""
    n = len(text)
    pos = _skip_hws(text, pos)
    if pos >= n or not _is_ident_start(text[pos]):
        raise LfmParseError(f"Expected component name or class at offset {pos}")
    first, pos = _read_ident(text, pos)
    pos = _skip_hws(text, pos)
    if pos < n and text[pos] == ":":
        pos = _skip_hws(text, pos + 1)
        if pos >= n or not _is_ident_start(text[pos]):
            raise LfmParseError(f"Expected class name after '{first}:' at offset {pos}")
        lcl_class, pos = _read_ident(text, pos)
        name = first
    else:
        name = ""
        lcl_class = first
    pos = _skip_hws(text, pos)
    if pos < n and text[pos] == "[":
        close = text.find("]", pos + 1)
        if close < 0:
            raise LfmParseError(f"Unterminated index '[...]' for '{name or lcl_class}'")
        pos = close + 1
    return name, lcl_class, pos


def parse_lfm_text(raw_bytes: bytes, strict_duplicates: bool = False) -> ParsedLfm:
    """Parse Lazarus text .lfm bytes into root info, bindable components, and all classes."""
    if raw_bytes.startswith(TPF0_MAGIC):
        raise LfmParseError(
            "Input is binary TPF0 format; lfm2hpp.py requires a text .lfm file."
        )
    data = strip_utf8_bom(raw_bytes)
    try:
        text = data.decode("utf-8")
    except UnicodeDecodeError as exc:
        raise LfmParseError(f"Input .lfm is not valid UTF-8: {exc}") from exc

    n = len(text)
    pos = _skip_ws(text, 0)
    if pos >= n:
        raise LfmParseError("Empty .lfm input")

    # Stack entries: (block_kind, in_inline_subtree)
    # block_kind in {"object", "inherited", "inline"}
    stack: List[Tuple[str, bool]] = []
    parsed = ParsedLfm(root_name="", root_class="")
    seen_names_lower: Dict[str, str] = {}
    prev_non_ws = ""
    expect_line_start_token = True

    while pos < n:
        ch = text[pos]
        if ch in " \t":
            pos += 1
            continue
        if ch in "\r\n":
            expect_line_start_token = True
            pos += 1
            continue
        if ch == "'":
            pos = _skip_single_quoted(text, pos)
            prev_non_ws = "'"
            expect_line_start_token = False
            continue
        if ch == "{":
            pos = _skip_balanced_block(text, pos, "{", "}")
            prev_non_ws = "}"
            expect_line_start_token = False
            continue
        if ch == "(":
            pos = _skip_balanced_block(text, pos, "(", ")")
            prev_non_ws = ")"
            expect_line_start_token = False
            continue
        if ch == "[":
            pos = _skip_balanced_block(text, pos, "[", "]")
            prev_non_ws = "]"
            expect_line_start_token = False
            continue
        if ch == "<":
            # In Lazarus .lfm, `<` only starts a collection value after `=`, not comparison.
            if prev_non_ws == "=":
                pos = _skip_balanced_block(text, pos, "<", ">")
                prev_non_ws = ">"
                expect_line_start_token = False
                continue
            pos += 1
            prev_non_ws = "<"
            expect_line_start_token = False
            continue
        if _is_ident_start(ch):
            tok, next_pos = _read_ident(text, pos)
            low = tok.lower()
            is_dotted = (prev_non_ws == ".")
            if expect_line_start_token and not is_dotted:
                if low in ("object", "inherited", "inline"):
                    peek = _skip_hws(text, next_pos)
                    if peek < n and text[peek] not in ("=", "."):
                        name, lcl_class, after = _skip_object_header(text, next_pos)
                        parsed.classes.add(lcl_class)
                        if not stack:
                            parsed.root_name = name or lcl_class
                            parsed.root_class = lcl_class
                            # Root-level `inline MyFrame: TMyFrame` owns its direct children.
                            stack.append((low, False))
                        else:
                            parent_in_inline = stack[-1][1]
                            in_inline = parent_in_inline or (low == "inline")
                            bindable = bool(name) and not parent_in_inline
                            if bindable:
                                name_key = name.lower()
                                if name_key in seen_names_lower:
                                    msg = (
                                        f"Duplicate component name '{name}' "
                                        f"(conflicts case-insensitively with '{seen_names_lower[name_key]}')"
                                    )
                                    if strict_duplicates:
                                        raise LfmParseError(msg)
                                    parsed.warnings.append(msg)
                                else:
                                    seen_names_lower[name_key] = name
                                    parsed.components.append(
                                        ComponentNode(name=name, lcl_class=lcl_class, kind=low, bindable=True)
                                    )
                            stack.append((low, in_inline))
                        pos = after
                        prev_non_ws = lcl_class[-1] if lcl_class else ""
                        expect_line_start_token = False
                        continue
                if low == "end" and stack:
                    # Guard against property assignments like `end = ...` or `end.Sub = ...`.
                    peek = _skip_hws(text, next_pos)
                    if peek >= n or text[peek] not in ("=", "."):
                        stack.pop()
                        pos = next_pos
                        prev_non_ws = tok[-1]
                        expect_line_start_token = False
                        continue
            pos = next_pos
            prev_non_ws = tok[-1]
            expect_line_start_token = False
            continue
        pos += 1
        prev_non_ws = ch
        expect_line_start_token = False

    if not parsed.root_class:
        raise LfmParseError("No root object/inherited/inline declaration found in .lfm")
    if stack:
        raise LfmParseError(f"Unclosed .lfm block(s) at EOF (depth={len(stack)})")
    return parsed


def scan_sdk_widget_headers(sdk_include: pathlib.Path) -> Dict[str, ClassMapping]:
    """Scan `<sdk_include>/lazcpp/widgets/*.hpp` for `kLclClassName` declarations."""
    mapping: Dict[str, ClassMapping] = {}
    widgets_dir = sdk_include / "lazcpp" / "widgets"
    if not widgets_dir.is_dir():
        return mapping

    class_pat = re.compile(
        r"\bclass\s+([A-Za-z_][A-Za-z0-9_]*)\s*:\s*public\s+::laz::[A-Za-z0-9_<>:,\s]+\{"
        r"(?:(?!\n\};).)*?static\s+constexpr\s+const\s+char\s*\*\s*kLclClassName\s*=\s*\"(T[A-Za-z0-9_]*)\"\s*;",
        re.S,
    )
    for hdr in sorted(widgets_dir.glob("*.hpp")):
        if hdr.name == "enums.hpp":
            continue
        text = hdr.read_text(encoding="utf-8", errors="replace")
        rel_hdr = f"lazcpp/widgets/{hdr.name}"
        for m in class_pat.finditer(text):
            cpp_cls, lcl_cls = m.group(1), m.group(2)
            mapping[lcl_cls] = ClassMapping(
                cpp_type=f"::laz::widgets::{cpp_cls}",
                include_header=rel_hdr,
                is_fallback=False,
            )
    return mapping


def load_class_map_json(path: pathlib.Path) -> Dict[str, ClassMapping]:
    raw = json.loads(path.read_text(encoding="utf-8"))
    if not isinstance(raw, dict):
        raise ValueError(f"--class-map JSON must be an object: {path}")
    out: Dict[str, ClassMapping] = {}
    for lcl_cls, entry in raw.items():
        if isinstance(entry, str):
            out[lcl_cls] = ClassMapping(cpp_type=entry, include_header=None)
        elif isinstance(entry, dict) and "type" in entry:
            out[lcl_cls] = ClassMapping(
                cpp_type=str(entry["type"]),
                include_header=str(entry["include"]) if entry.get("include") else None,
            )
        else:
            raise ValueError(f"Invalid --class-map entry for '{lcl_cls}'")
    return out


def sanitize_cpp_ident(raw: str, used: Set[str]) -> str:
    s = re.sub(r"[^A-Za-z0-9_]", "_", raw)
    if not s or s[0].isdigit():
        s = "_" + s
    if s in CPP_KEYWORDS or s in RESERVED_MEMBERS or s in WIN_MACRO_NAMES:
        s += "_"
    base = s
    suffix = 2
    while s in used:
        s = f"{base}_{suffix}"
        suffix += 1
    used.add(s)
    return s


def make_header_guard(struct_name: str, namespace: str) -> str:
    token = f"{namespace}_{struct_name}" if namespace else struct_name
    token = re.sub(r"[^A-Za-z0-9_]", "_", token).upper()
    return f"LAZCPP_UI_{token}_HPP"


def pick_raw_delimiter(text: str) -> str:
    base = "LAZ_LFM"
    if f"){base}\"" not in text:
        return base
    for i in range(1, 10000):
        cand = f"{base}_{i}"
        assert len(cand) <= 16
        if f"){cand}\"" not in text:
            return cand
    raise ValueError("Unable to find collision-free C++ raw string delimiter")


def split_transform_cmd(cmd: str) -> List[str]:
    if os.name == "nt":
        # Preserve Windows backslashes (`C:\tools\enc.exe`) by using posix=False.
        toks = shlex.split(cmd, posix=False)
        out: List[str] = []
        for t in toks:
            if len(t) >= 2 and ((t[0] == '"' and t[-1] == '"') or (t[0] == "'" and t[-1] == "'")):
                out.append(t[1:-1])
            else:
                out.append(t)
        return out
    return shlex.split(cmd, posix=True)


def run_transform_cmd(cmd: str, payload: bytes) -> bytes:
    argv = split_transform_cmd(cmd)
    if not argv:
        raise ValueError("--transform-cmd is empty")
    proc = subprocess.run(
        argv,
        input=payload,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
        shell=False,
        check=False,
    )
    if proc.returncode != 0:
        err = proc.stderr.decode("utf-8", errors="replace").strip()
        raise RuntimeError(f"--transform-cmd failed (rc={proc.returncode}): {err}")
    if not proc.stdout:
        raise RuntimeError("--transform-cmd produced empty stdout")
    return proc.stdout


def format_byte_array(data: bytes, indent: str = "        ", per_line: int = 16) -> str:
    if not data:
        return ""
    lines: List[str] = []
    for off in range(0, len(data), per_line):
        chunk = data[off : off + per_line]
        lines.append(indent + ", ".join(f"0x{b:02X}" for b in chunk))
    return ",\n".join(lines)


def format_include(hdr: str) -> str:
    h = hdr.strip()
    if h.startswith("<") and h.endswith(">"):
        return f"#include {h}"
    if h.startswith('"') and h.endswith('"'):
        return f"#include {h}"
    return f'#include "{h}"'


def generate_cpp_bundle(
    parsed: ParsedLfm,
    struct_name: str,
    namespace: str,
    class_map: Dict[str, ClassMapping],
    payload: bytes,
    no_embed: bool,
    emit_cpp: Optional[pathlib.Path],
    wrap_includes: Sequence[str],
    wrap_call: Optional[str],
    wrap_format: str,
    transformed: bool,
    strict_types: bool,
    header_include: Optional[str] = None,
) -> Tuple[str, Optional[str]]:
    if namespace:
        ns_parts = namespace.split("::")
        if any(not p for p in ns_parts):
            raise ValueError(f"Invalid C++ namespace (empty segment): '{namespace}'")
        for p in ns_parts:
            if not re.fullmatch(r"[A-Za-z_][A-Za-z0-9_]*", p) or p in CPP_KEYWORDS:
                raise ValueError(f"Invalid C++ namespace component: '{p}'")
    else:
        ns_parts = []

    if not re.fullmatch(r"[A-Za-z_][A-Za-z0-9_]*", struct_name) or struct_name in CPP_KEYWORDS:
        raise ValueError(f"Invalid C++ struct name: '{struct_name}'")

    # Map component classes and collect needed headers.
    widget_headers: Set[str] = set()
    extra_headers: List[str] = []
    seen_extra: Set[str] = set()
    used_idents: Set[str] = set()
    fields: List[Tuple[ComponentNode, ClassMapping, str]] = []

    for comp in parsed.components:
        mapping = class_map.get(comp.lcl_class)
        if mapping is None:
            if strict_types:
                raise ValueError(
                    f"Unmapped LCL class '{comp.lcl_class}' for component '{comp.name}' "
                    "(use --class-map or omit --strict-types)"
                )
            mapping = ClassMapping(cpp_type="::laz::Widget", include_header=None, is_fallback=True)
        if mapping.include_header:
            if mapping.include_header.startswith("lazcpp/widgets/"):
                widget_headers.add(mapping.include_header)
            elif mapping.include_header not in seen_extra:
                seen_extra.add(mapping.include_header)
                extra_headers.append(mapping.include_header)
        ident = sanitize_cpp_ident(comp.name, used_idents)
        fields.append((comp, mapping, ident))

    guard = make_header_guard(struct_name, namespace)
    raw_mode = (not no_embed) and (wrap_call is not None) and (wrap_format == "raw")
    raw_text = ""
    raw_delim = "LAZ_LFM"
    if raw_mode:
        stripped = strip_utf8_bom(payload)
        if b"\x00" in stripped:
            raise ValueError("--wrap-format raw cannot embed NUL bytes; use --wrap-format bytes")
        if len(stripped) > MAX_RAW_STRING_BYTES:
            raise ValueError(
                f"--wrap-format raw payload ({len(stripped)} B) exceeds {MAX_RAW_STRING_BYTES} B "
                "(MSVC C2026 safety margin); use --wrap-format bytes"
            )
        try:
            raw_text = stripped.decode("utf-8")
        except UnicodeDecodeError as exc:
            raise ValueError(f"--wrap-format raw requires valid UTF-8: {exc}") from exc
        for tri in TRIGRAPH_SEQUENCES:
            if tri in raw_text:
                raise ValueError(
                    f"--wrap-format raw input contains C++11/14 trigraph '{tri}'; "
                    "use --wrap-format bytes"
                )
        raw_delim = pick_raw_delimiter(raw_text)

    if not no_embed and not raw_mode and len(payload) > 0x7FFFFFFF:
        raise ValueError("Embedded .lfm payload exceeds INT32_MAX bytes")

    lines: List[str] = [
        "// AUTO-GENERATED by scripts/lfm2hpp.py — DO NOT EDIT BY HAND.",
        f"#ifndef {guard}",
        f"#define {guard}",
        "",
        "#include <cstddef>",
        "#include <cstdint>",
        "#include <limits>",
        "#include <string>",
        "#include <vector>",
        '#include "lazcpp.hpp"',
    ]
    for wh in sorted(widget_headers):
        lines.append(f'#include "{wh}"')
    for eh in extra_headers:
        lines.append(format_include(eh))
    for wi in wrap_includes:
        lines.append(format_include(wi))
    lines.append("")

    for p in ns_parts:
        lines.append(f"namespace {p} {{")
    if ns_parts:
        lines.append("")

    lines.append(f"struct {struct_name} {{")
    lines.append(f'    static const char *rootClassName() noexcept {{ return "{parsed.root_class}"; }}')
    lines.append(f"    enum : bool {{ kLfmTransformed = {'true' if transformed else 'false'} }};")
    lines.append("")

    for comp, mapping, ident in fields:
        note = f" // unmapped: {comp.lcl_class}" if mapping.is_fallback else ""
        lines.append(f"    {mapping.cpp_type} {ident}{{nullptr}};{note}")
    if fields:
        lines.append("")

    cpp_content: Optional[str] = None
    if not no_embed and not raw_mode:
        if emit_cpp is not None:
            lines.append("    static const uint8_t *lfmData() noexcept;")
            lines.append("    static std::size_t lfmSize() noexcept;")
            lines.append("")
            sym_prefix = "::".join(ns_parts + [struct_name]) if ns_parts else struct_name
            inc_hdr = header_include or f"{struct_name}.hpp"
            cpp_lines: List[str] = [
                "// AUTO-GENERATED by scripts/lfm2hpp.py — DO NOT EDIT BY HAND.",
                f'#include "{inc_hdr}"',
                "",
                "namespace {",
                f"const uint8_t kLazLfmData[{len(payload)}] = {{",
                format_byte_array(payload, indent="    "),
                "};",
                "} // namespace",
                "",
                f"const uint8_t *{sym_prefix}::lfmData() noexcept {{ return kLazLfmData; }}",
                f"std::size_t {sym_prefix}::lfmSize() noexcept {{ return {len(payload)}u; }}",
                "",
            ]
            cpp_content = "\n".join(cpp_lines)
        else:
            lines.append(f"    static const uint8_t (&lfmBytes() noexcept)[{len(payload)}] {{")
            lines.append(f"        static const uint8_t kData[{len(payload)}] = {{")
            lines.append(format_byte_array(payload, indent="            "))
            lines.append("        };")
            lines.append("        return kData;")
            lines.append("    }")
            lines.append("    static const uint8_t *lfmData() noexcept { return lfmBytes(); }")
            lines.append(f"    static std::size_t lfmSize() noexcept {{ return {len(payload)}u; }}")
            lines.append("")

    lines.append("    bool bind(const ::laz::Form &_laz_form, std::vector<std::string> *_laz_missing = nullptr) {")
    lines.append("        bool _laz_ok = true;")
    if not fields:
        lines.append("        (void)_laz_form;")
        lines.append("        (void)_laz_missing;")
    for comp, mapping, ident in fields:
        esc_name = comp.name.replace("\\", "\\\\").replace('"', '\\"')
        lines.append(f'        this->{ident} = _laz_form.find<{mapping.cpp_type}>("{esc_name}");')
        lines.append(f'        if (!this->{ident}) {{ _laz_ok = false; if (_laz_missing) _laz_missing->push_back("{esc_name}"); }}')
    lines.append("        return _laz_ok;")
    lines.append("    }")

    if not no_embed:
        lines.append("")
        lines.append("    bool loadAndBind(::laz::Form &_laz_form, std::vector<std::string> *_laz_missing = nullptr) {")
        if wrap_call is not None:
            if raw_mode:
                lines.append(f'        auto _laz_buf = {wrap_call}(R"{raw_delim}({raw_text}){raw_delim}");')
            elif emit_cpp is not None:
                lines.append(f"        auto _laz_buf = {wrap_call}(lfmData(), lfmSize());")
            else:
                lines.append(f"        auto _laz_buf = {wrap_call}(lfmBytes());")
            lines.append("        if (_laz_buf.size() > static_cast<std::size_t>((std::numeric_limits<int32_t>::max)()))")
            lines.append("            return false;")
            lines.append("        if (!_laz_form.loadFromMemory(_laz_buf.data(), static_cast<int32_t>(_laz_buf.size())))")
            lines.append("            return false;")
        else:
            lines.append("        if (lfmSize() > static_cast<std::size_t>((std::numeric_limits<int32_t>::max)()))")
            lines.append("            return false;")
            lines.append("        if (!_laz_form.loadFromMemory(lfmData(), static_cast<int32_t>(lfmSize())))")
            lines.append("            return false;")
        lines.append("        return bind(_laz_form, _laz_missing);")
        lines.append("    }")

        if not raw_mode:
            lines.append("")
            lines.append("    template <typename Decoder>")
            lines.append("    bool loadAndBind(::laz::Form &_laz_form, Decoder &&_laz_decode, std::vector<std::string> *_laz_missing = nullptr) {")
            lines.append("        auto _laz_buf = _laz_decode(lfmData(), lfmSize());")
            lines.append("        if (_laz_buf.size() > static_cast<std::size_t>((std::numeric_limits<int32_t>::max)()))")
            lines.append("            return false;")
            lines.append("        if (!_laz_form.loadFromMemory(_laz_buf.data(), static_cast<int32_t>(_laz_buf.size())))")
            lines.append("            return false;")
            lines.append("        return bind(_laz_form, _laz_missing);")
            lines.append("    }")

    lines.append("};")
    if ns_parts:
        lines.append("")
        for p in reversed(ns_parts):
            lines.append(f"}} // namespace {p}")
    lines.extend(["", f"#endif // {guard}", ""])
    return "\n".join(lines), cpp_content


def generate_static_reg_cpp(
    classes: Sequence[str],
    manifest_classes: Optional[Set[str]],
    strict_types: bool,
) -> str:
    """Emit build-time static registration stub file (active under LAZCPP_USE_STATIC)."""
    non_core = [c for c in sorted(set(classes)) if c not in CORE_CLASSES]
    present: List[str] = []
    missing: List[str] = []
    for c in non_core:
        if manifest_classes is None or c in manifest_classes:
            present.append(c)
        else:
            missing.append(c)
    if missing and strict_types:
        raise ValueError(
            "Classes absent from built static SDK manifest: " + ", ".join(missing)
        )

    lines = [
        "// AUTO-GENERATED by scripts/lfm2hpp.py — DO NOT EDIT BY HAND.",
        "#ifdef LAZCPP_USE_STATIC",
        '#include "lazcpp/static_reg.hpp"',
        "",
    ]
    for m in missing:
        msg = f"lazcpp sdk_static: LFM class {m} is not included in the built static SDK preset"
        print(f"lfm2hpp warning: {msg}", file=sys.stderr)
        lines.append(f"// NOTE: {msg}")
    if missing:
        lines.append("")
    if present:
        lines.append("namespace {")
        lines.append("void LAZ_CALL _laz_reg_form_classes() {")
        for c in present:
            lines.append(f"    laz_reg_{c}();")
        lines.append("}")
        lines.append("LazStaticRegNode g_laz_form_reg_node = { &_laz_reg_form_classes, nullptr, 0 };")
        lines.append("struct LazFormRegAutoQueue {")
        lines.append("    LazFormRegAutoQueue() { laz_static_queue_reg(&g_laz_form_reg_node); }")
        lines.append("} g_laz_form_reg_auto_queue;")
        lines.append("} // namespace")
    lines.extend([
        "#else",
        "extern void laz_static_reg_tu_anchor_(); // keep TU non-empty under -pedantic-errors",
        "#endif // LAZCPP_USE_STATIC",
        "",
    ])
    return "\n".join(lines)


def _write_if_changed(path: pathlib.Path, content: str) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    if path.exists() and path.read_text(encoding="utf-8") == content:
        return
    path.write_text(content, encoding="utf-8", newline="\n")


def main(argv: Optional[Sequence[str]] = None) -> int:
    ap = argparse.ArgumentParser(description="Generate C++ UI binding header from Lazarus .lfm")
    ap.add_argument("input", type=pathlib.Path, help="Input text .lfm file")
    ap.add_argument("-o", "--output", type=pathlib.Path, required=True, help="Output .hpp header path")
    ap.add_argument("--name", default=None, help="Generated C++ struct name (default: Ui<RootName>)")
    ap.add_argument("--namespace", default="", help="Optional C++ namespace (e.g. app::ui)")
    ap.add_argument("--sdk-include", type=pathlib.Path, default=None, help="Path to lazcpp SDK include/ dir")
    ap.add_argument("--class-map", type=pathlib.Path, default=None, help="Optional extra JSON class map")
    ap.add_argument("--no-embed", action="store_true", help="Emit bind() only without embedding .lfm")
    ap.add_argument("--emit-cpp", type=pathlib.Path, default=None, help="Emit embedded byte array into a .cpp file")
    ap.add_argument("--emit-classes", type=pathlib.Path, default=None, help="Write sorted unique LCL classes list")
    ap.add_argument("--emit-static-reg", type=pathlib.Path, default=None, help="Emit LAZCPP_USE_STATIC registration .cpp")
    ap.add_argument("--static-manifest", type=pathlib.Path, default=None, help="Optional static_reg_classes.txt manifest")
    ap.add_argument("--wrap-include", action="append", default=[], help="Extra #include header for --wrap-call")
    ap.add_argument("--wrap-call", default=None, help="User macro/function wrapping embedded .lfm payload")
    ap.add_argument("--wrap-format", choices=("bytes", "raw"), default="bytes", help="Payload format passed to --wrap-call")
    ap.add_argument("--transform-cmd", default=None, help="Build-time stdin->stdout transform command")
    ap.add_argument("--strict-types", action="store_true", help="Fail on unmapped classes or duplicate names")
    args = ap.parse_args(argv)

    if args.no_embed:
        if args.emit_cpp or args.wrap_call or args.wrap_format == "raw" or args.transform_cmd:
            ap.error("--no-embed cannot be combined with --emit-cpp, --wrap-call, --wrap-format raw, or --transform-cmd")
    if args.wrap_format == "raw":
        if not args.wrap_call:
            ap.error("--wrap-format raw requires --wrap-call")
        if args.transform_cmd:
            ap.error("--wrap-format raw cannot be combined with --transform-cmd")
        if args.emit_cpp:
            ap.error("--wrap-format raw cannot be combined with --emit-cpp")

    raw_bytes = args.input.read_bytes()
    parsed = parse_lfm_text(raw_bytes, strict_duplicates=args.strict_types)
    for w in parsed.warnings:
        print(f"lfm2hpp warning: {w}", file=sys.stderr)

    struct_name = args.name or f"Ui{re.sub(r'[^A-Za-z0-9_]', '_', parsed.root_name)}"
    sdk_include = args.sdk_include or (pathlib.Path(__file__).resolve().parent.parent / "include")
    class_map = scan_sdk_widget_headers(sdk_include)
    if args.class_map is not None:
        class_map.update(load_class_map_json(args.class_map))

    transformed = False
    payload = raw_bytes
    if not args.no_embed and args.transform_cmd:
        payload = run_transform_cmd(args.transform_cmd, raw_bytes)
        transformed = True

    header_include: Optional[str] = None
    if args.emit_cpp is not None:
        try:
            header_include = os.path.relpath(args.output.resolve(), args.emit_cpp.resolve().parent).replace("\\", "/")
        except ValueError:
            header_include = args.output.name

    hpp_text, cpp_text = generate_cpp_bundle(
        parsed=parsed,
        struct_name=struct_name,
        namespace=args.namespace,
        class_map=class_map,
        payload=payload,
        no_embed=args.no_embed,
        emit_cpp=args.emit_cpp,
        wrap_includes=args.wrap_include,
        wrap_call=args.wrap_call,
        wrap_format=args.wrap_format,
        transformed=transformed,
        strict_types=args.strict_types,
        header_include=header_include,
    )

    if cpp_text is not None and args.emit_cpp is not None:
        _write_if_changed(args.emit_cpp, cpp_text)

    _write_if_changed(args.output, hpp_text)

    if args.emit_classes is not None:
        _write_if_changed(args.emit_classes, "\n".join(sorted(parsed.classes)) + "\n")

    if args.emit_static_reg is not None:
        manifest: Optional[Set[str]] = None
        if args.static_manifest is not None and args.static_manifest.is_file():
            manifest = {
                line.strip()
                for line in args.static_manifest.read_text(encoding="utf-8").splitlines()
                if line.strip() and not line.strip().startswith("#")
            }
        reg_cpp = generate_static_reg_cpp(sorted(parsed.classes), manifest, args.strict_types)
        _write_if_changed(args.emit_static_reg, reg_cpp)

    return 0


if __name__ == "__main__":
    raise SystemExit(main())

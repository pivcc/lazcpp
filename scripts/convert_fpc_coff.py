#!/usr/bin/env python3
"""
Convert GNU/FPC COFF .o files (Win64 x86_64 or Win32 i386) into native MSVC/Clang/MinGW
universal static COFF .o files:
  1. Map GNU dot-separated sections to 6 canonical MSVC section names
     (.text$mn, .rdata$r, .data$r, .bss$r, .pdata, .xdata, .data$fpc) to avoid
     MSVC LNK4072 (>96 sections) AND O(N^2) Pass 1 sorting (34.6s -> 0.25s).
  2. Reorder COFF symbol table so each COMDAT section's leader symbol sits right
     after its section symbol + AUX record, enabling native /OPT:REF dead-code
     stripping (with associative .pdata -> .text on Win64 to preserve SEH).
  3. Compact out FPC's dummy type=0x0 (IMAGE_REL_*_ABSOLUTE) relocations so the
     exact same .lib works across MSVC link.exe, LLVM lld-link, and MinGW-w64 ld.
  4. Rewrite FPC's _$dll$<dll>$<func> undefined imports directly to official
     Windows SDK symbols (<func> on x64, _<func>@N indexed from um/x86/*.lib on x86),
     eliminating all 16 libimp*.a archives and LNK4006 warnings.
"""
from __future__ import annotations
import argparse
import glob
import os
import re
import struct
import sys

IMAGE_FILE_MACHINE_I386  = 0x014C
IMAGE_FILE_MACHINE_AMD64 = 0x8664

IMAGE_SCN_LNK_COMDAT             = 0x00001000
IMAGE_SCN_LNK_NRELOC_OVFL        = 0x01000000
IMAGE_COMDAT_SELECT_NODUPLICATES = 1
IMAGE_COMDAT_SELECT_ASSOCIATIVE  = 5

WIN32_SDK_LIBS = [
    "kernel32", "user32", "gdi32", "advapi32", "comctl32", "comdlg32",
    "ole32", "oleaut32", "shell32", "shlwapi", "version",
    "mpr", "imm32", "uxtheme", "dwmapi", "winspool", "winmm", "msimg32",
    "crypt32", "ws2_32", "wininet", "psapi",
]


def map_section_name(name: str, is_x64: bool) -> str:
    if name.startswith(".text."):
        return ".text$mn"
    if name.startswith(".data."):
        return ".data$r"
    if name.startswith(".rdata.") or name.startswith(".rodata.") or name == ".rodata":
        return ".rdata$r"
    if name.startswith(".bss."):
        return ".bss$r"
    if is_x64 and name.startswith(".pdata."):
        return ".pdata"
    if is_x64 and name.startswith(".xdata."):
        return ".xdata"
    if name.startswith(".fpc.") or name == ".fpc":
        return ".data$fpc"
    return name


def decode_sec_name(raw8: bytes, strtab: bytes) -> str:
    if raw8.startswith(b"/"):
        off = int(raw8[1:].split(b"\x00", 1)[0].decode("ascii"))
        return strtab[off:strtab.index(b"\x00", off)].decode("utf-8", errors="replace")
    return raw8.split(b"\x00", 1)[0].decode("utf-8", errors="replace")


def encode_sec_name(name: str, strtab_buf: bytearray) -> bytes:
    b = name.encode("utf-8")
    if len(b) <= 8:
        return b.ljust(8, b"\x00")
    off = len(strtab_buf)
    strtab_buf.extend(b + b"\x00")
    return f"/{off}".encode("ascii").ljust(8, b"\x00")


def decode_sym_name(raw8: bytes, strtab: bytes) -> str:
    if raw8[:4] == b"\x00\x00\x00\x00":
        stroff = struct.unpack_from("<I", raw8, 4)[0]
        return strtab[stroff:strtab.index(b"\x00", stroff)].decode("utf-8", errors="replace")
    return raw8.split(b"\x00", 1)[0].decode("utf-8", errors="replace")


def encode_sym_name(name: str, strtab_buf: bytearray) -> bytes:
    b = name.encode("utf-8")
    if len(b) <= 8:
        return b.ljust(8, b"\x00")
    off = len(strtab_buf)
    strtab_buf.extend(b + b"\x00")
    return struct.pack("<II", 0, off)


def index_x86_sdk_imports(sdk_x86_dir: str) -> dict:
    sym_map: dict = {}
    for libname in WIN32_SDK_LIBS:
        lp = os.path.join(sdk_x86_dir, libname + ".lib")
        if not os.path.exists(lp):
            continue
        with open(lp, "rb") as f:
            blob = f.read()
        # Match stdcall _<Name>@<digits> (allow leading _ in <Name>, e.g. _TrackMouseEvent -> __TrackMouseEvent@4)
        for m in re.finditer(rb"\x00(_([A-Za-z_][A-Za-z0-9_]*)@\d+)\x00", blob):
            dec = m.group(1).decode("ascii")
            plain = m.group(2).decode("ascii")
            if dec.startswith("__imp_"):
                continue
            sym_map[(libname, plain)] = dec
            sym_map.setdefault(plain, dec)
        # Fallback cdecl/plain _<Name> (e.g. wsprintfA)
        for m in re.finditer(rb"\x00(_([A-Za-z_][A-Za-z0-9_]*))\x00", blob):
            dec = m.group(1).decode("ascii")
            plain = m.group(2).decode("ascii")
            if dec.startswith("__imp_"):
                continue
            sym_map.setdefault((libname, plain), dec)
            sym_map.setdefault(plain, dec)
    return sym_map


def convert_coff(
    src_path: str,
    dst_path: str,
    arch: str,
    enable_comdat: bool,
    x86_sym_map: dict | None,
    dll_set: set,
    missing_imports: set,
) -> tuple[int, int, int]:
    is_x64 = (arch == "x64")
    expected_machine = IMAGE_FILE_MACHINE_AMD64 if is_x64 else IMAGE_FILE_MACHINE_I386

    with open(src_path, "rb") as f:
        data = bytearray(f.read())

    machine, num_sec, ts, ptr_sym, num_sym, opt_size, chars = struct.unpack_from("<HHIIIHH", data, 0)
    if machine != expected_machine:
        raise ValueError(f"Expected machine 0x{expected_machine:x}, got 0x{machine:x} in {src_path}")

    strtab_off = ptr_sym + num_sym * 18
    strtab_orig = bytes(data[strtab_off:]) if strtab_off < len(data) else struct.pack("<I", 4)
    strtab_new = bytearray(struct.pack("<I", 4))

    sec_off = 20 + opt_size
    sec_old_names: list[str] = []
    sec_new_names: list[str] = []
    text_suffix_to_secnum: dict[str, int] = {}

    for i in range(num_sec):
        off = sec_off + i * 40
        old_name = decode_sec_name(bytes(data[off:off + 8]), strtab_orig)
        new_name = map_section_name(old_name, is_x64)
        sec_old_names.append(old_name)
        sec_new_names.append(new_name)
        data[off:off + 8] = encode_sec_name(new_name, strtab_new)
        if is_x64 and old_name.startswith(".text."):
            text_suffix_to_secnum[old_name[6:]] = i + 1

    records: list[dict] = []
    idx = 0
    while idx < num_sym:
        soff = ptr_sym + idx * 18
        raw8 = bytes(data[soff:soff + 8])
        val, sec_num, typ, sclass, num_aux = struct.unpack_from("<IhHBB", data, soff + 8)
        orig_name = decode_sym_name(raw8, strtab_orig)
        name = orig_name
        raw_blob = bytearray(data[soff:soff + (1 + num_aux) * 18])

        if sec_num == 0 and orig_name.startswith("_$dll$"):
            parts = orig_name.split("$")
            dll_l = None
            fn = None
            if len(parts) == 4:
                dll_l, fn = parts[2].lower(), parts[3]
            elif len(parts) == 5 and parts[2].lower() == "crc":
                dll_l, fn = "", parts[4]
            if fn is not None:
                if dll_l:
                    dll_set.add(dll_l)
                if is_x64:
                    name = fn
                else:
                    assert x86_sym_map is not None
                    mapped = (x86_sym_map.get((dll_l, fn)) if dll_l else None) or x86_sym_map.get(fn)
                    if mapped:
                        name = mapped
                    else:
                        missing_imports.add(orig_name)
        elif sclass == 3 and sec_num > 0 and num_aux == 1 and orig_name == sec_old_names[sec_num - 1]:
            name = sec_new_names[sec_num - 1]

        raw_blob[0:8] = encode_sym_name(name, strtab_new)
        records.append({
            "old_idx": idx,
            "blob": raw_blob,
            "orig_name": orig_name,
            "val": val,
            "sec": sec_num,
            "sclass": sclass,
            "num_aux": num_aux,
        })
        idx += 1 + num_aux

    comdat_count = 0
    if enable_comdat:
        sec_sym_rec: dict[int, int] = {}
        leader_rec: dict[int, int] = {}
        for ri, rec in enumerate(records):
            s = rec["sec"]
            if s <= 0:
                continue
            if rec["sclass"] == 3 and rec["num_aux"] == 1 and rec["orig_name"] == sec_old_names[s - 1] and s not in sec_sym_rec:
                sec_sym_rec[s] = ri
            elif rec["val"] == 0 and rec["num_aux"] == 0 and rec["sclass"] in (2, 3):
                if s not in leader_rec or (records[leader_rec[s]]["sclass"] != 2 and rec["sclass"] == 2):
                    leader_rec[s] = ri

        comdat_text_secs: set[int] = set()
        pinned_leaders: dict[int, int] = {}
        used_as_leader: set[int] = set()
        comdat_prefixes = (".text.", ".data.", ".rdata.", ".rodata.", ".bss.", ".xdata.") if is_x64 else (".text.", ".data.", ".rdata.", ".rodata.", ".bss.")

        for i in range(num_sec):
            s = i + 1
            if s not in sec_sym_rec or s not in leader_rec:
                continue
            old_name = sec_old_names[i]
            if old_name.startswith(comdat_prefixes):
                off = sec_off + i * 40
                sc = struct.unpack_from("<I", data, off + 36)[0]
                struct.pack_into("<I", data, off + 36, sc | IMAGE_SCN_LNK_COMDAT)
                struct.pack_into("<B", records[sec_sym_rec[s]]["blob"], 18 + 14, IMAGE_COMDAT_SELECT_NODUPLICATES)
                pinned_leaders[sec_sym_rec[s]] = leader_rec[s]
                used_as_leader.add(leader_rec[s])
                comdat_count += 1
                if is_x64 and old_name.startswith(".text."):
                    comdat_text_secs.add(s)

        if is_x64:
            for i in range(num_sec):
                s = i + 1
                if s not in sec_sym_rec:
                    continue
                old_name = sec_old_names[i]
                if old_name.startswith(".pdata."):
                    assoc = text_suffix_to_secnum.get(old_name[7:])
                    if assoc is not None and assoc in comdat_text_secs:
                        off = sec_off + i * 40
                        sc = struct.unpack_from("<I", data, off + 36)[0]
                        struct.pack_into("<I", data, off + 36, sc | IMAGE_SCN_LNK_COMDAT)
                        ss_blob = records[sec_sym_rec[s]]["blob"]
                        struct.pack_into("<H", ss_blob, 18 + 12, assoc)
                        struct.pack_into("<B", ss_blob, 18 + 14, IMAGE_COMDAT_SELECT_ASSOCIATIVE)
                        comdat_count += 1

        new_records = []
        for ri, rec in enumerate(records):
            if ri in used_as_leader:
                continue
            new_records.append(rec)
            if ri in pinned_leaders:
                new_records.append(records[pinned_leaders[ri]])
        records = new_records

    old_to_new: dict[int, int] = {}
    new_symtab = bytearray()
    cur_idx = 0
    for rec in records:
        old_to_new[rec["old_idx"]] = cur_idx
        new_symtab.extend(rec["blob"])
        cur_idx += 1 + rec["num_aux"]

    # Remap relocation SymbolTableIndex AND strip dummy type=0x0 relocations
    stripped_zero_relocs = 0
    for i in range(num_sec):
        off = sec_off + i * 40
        ptr_reloc, ptr_line, n_reloc, n_line, sc = struct.unpack_from("<IIHHI", data, off + 24)
        if ptr_reloc == 0:
            continue
        ovfl = bool((sc & IMAGE_SCN_LNK_NRELOC_OVFL) and n_reloc == 0xFFFF)
        actual = struct.unpack_from("<I", data, ptr_reloc)[0] if ovfl else n_reloc
        start = 1 if ovfl else 0
        kept = []
        for r in range(start, actual):
            roff = ptr_reloc + r * 10
            va, old_si, rtype = struct.unpack_from("<IIH", data, roff)
            if rtype == 0:
                stripped_zero_relocs += 1
                continue
            kept.append(struct.pack("<IIH", va, old_to_new[old_si], rtype))

        if ovfl:
            if 1 + len(kept) < 0xFFFF:
                struct.pack_into("<I", data, off + 36, sc & ~IMAGE_SCN_LNK_NRELOC_OVFL)
                struct.pack_into("<H", data, off + 32, len(kept))
                for k, e in enumerate(kept):
                    data[ptr_reloc + k * 10 : ptr_reloc + (k + 1) * 10] = e
            else:
                struct.pack_into("<I", data, ptr_reloc, 1 + len(kept))
                for k, e in enumerate(kept):
                    data[ptr_reloc + (1 + k) * 10 : ptr_reloc + (2 + k) * 10] = e
        else:
            struct.pack_into("<H", data, off + 32, len(kept))
            if len(kept) == 0:
                struct.pack_into("<I", data, off + 24, 0)
            else:
                for k, e in enumerate(kept):
                    data[ptr_reloc + k * 10 : ptr_reloc + (k + 1) * 10] = e

    struct.pack_into("<I", strtab_new, 0, len(strtab_new))
    os.makedirs(os.path.dirname(dst_path), exist_ok=True)
    with open(dst_path, "wb") as f:
        f.write(bytes(data[:ptr_sym]) + bytes(new_symtab) + bytes(strtab_new))
    return num_sec, comdat_count, stripped_zero_relocs


def main() -> int:
    ap = argparse.ArgumentParser(description="Convert FPC COFF .o files into MSVC/Clang/MinGW universal static .o files")
    ap.add_argument("--arch", choices=["x64", "x86"], required=True)
    ap.add_argument("--rsp-in", required=True)
    ap.add_argument("--out-dir", required=True)
    ap.add_argument("--rsp-out", required=True)
    ap.add_argument("--sdk-x86-dir", default="", help="Windows SDK um/x86 lib dir (auto-detected if empty)")
    ap.add_argument("--anchor", action="append", default=[], help="Basenames to keep non-COMDAT")
    args = ap.parse_args()

    x86_sym_map = None
    if args.arch == "x86":
        sdk_dir = args.sdk_x86_dir
        if not sdk_dir:
            dirs = sorted(glob.glob(r"C:\Program Files (x86)\Windows Kits\10\Lib\*\um\x86"))
            if not dirs:
                print("ERROR: Could not locate Windows SDK um/x86 directory", file=sys.stderr)
                return 2
            sdk_dir = dirs[-1]
        x86_sym_map = index_x86_sdk_imports(sdk_dir)
        print(f"[convert_fpc_coff] Indexed {len(x86_sym_map)} x86 SDK symbols from {sdk_dir}")

    anchors = {a.lower() for a in args.anchor}
    os.makedirs(args.out_dir, exist_ok=True)
    out_lines: list[str] = []
    dll_set: set[str] = set()
    missing_imports: set[str] = set()
    tot_sec = tot_comdat = tot_zrel = 0

    with open(args.rsp_in, "r", encoding="utf-8") as f:
        for idx, line in enumerate(f):
            p = line.strip().strip('"')
            if not p or not p.lower().endswith(".o"):
                continue
            base = os.path.basename(p)
            dst = os.path.join(args.out_dir, f"{idx:03d}_{base}")
            # Note: input may already be prefixed like 000_poc_sysinit_win64.o
            is_anchor = any(base.lower().endswith(a) for a in anchors)
            ns, nc, nz = convert_coff(
                p, dst, args.arch, enable_comdat=(not is_anchor),
                x86_sym_map=x86_sym_map, dll_set=dll_set, missing_imports=missing_imports,
            )
            tot_sec += ns
            tot_comdat += nc
            tot_zrel += nz
            out_lines.append(f'"{dst}"')

    with open(args.rsp_out, "w", encoding="ascii") as f:
        f.write("\n".join(out_lines) + "\n")

    print(
        f"[convert_fpc_coff] {args.arch}: converted {len(out_lines)} .o files "
        f"({tot_comdat}/{tot_sec} COMDAT, stripped {tot_zrel} type-0 relocs)"
    )
    print(f"[convert_fpc_coff] Windows SDK libs ({len(dll_set)}): {' '.join(sorted(d + '.lib' for d in dll_set))}")
    if missing_imports:
        print(f"ERROR: Unmapped x86 Win32 imports: {sorted(missing_imports)}", file=sys.stderr)
        return 3
    return 0


if __name__ == "__main__":
    sys.exit(main())

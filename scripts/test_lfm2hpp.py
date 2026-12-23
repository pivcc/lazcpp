#!/usr/bin/env python3
"""Unit tests for scripts/lfm2hpp.py (stdlib unittest)."""
from __future__ import annotations

import json
import pathlib
import subprocess
import sys
import tempfile
import unittest

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import lfm2hpp  # noqa: E402

ROOT = pathlib.Path(__file__).resolve().parent.parent
SDK_INC = ROOT / "include"


class Lfm2HppTests(unittest.TestCase):
    def test_complex_lfm_parser_and_inline_ownership(self) -> None:
        lfm = (
            b"\xef\xbb\xbfobject MainForm: TForm [0]\r\n"
            b"  Caption = 'don''t stop at end'\r\n"
            b"  Foo.end = True\r\n"
            b"  Items.Strings = (\r\n"
            b"    'end'\r\n"
            b"    'ok'\r\n"
            b"  )\r\n"
            b"  Picture.Data = { 010203 }\r\n"
            b"  Columns = <\r\n"
            b"    item\r\n"
            b"      Title.Caption = 'Col'\r\n"
            b"    end>\r\n"
            b"  object BtnOk: TButton\r\n"
            b"  end\r\n"
            b"  object class: TEdit\r\n"
            b"  end\r\n"
            b"  object lfmData: TLabel\r\n"
            b"  end\r\n"
            b"  inline SubFrame: TFrame\r\n"
            b"    object InnerBtn: TStringGrid\r\n"
            b"    end\r\n"
            b"  end\r\n"
            b"  object TTimer\r\n"
            b"  end\r\n"
            b"end"  # intentionally no trailing newline
        )
        parsed = lfm2hpp.parse_lfm_text(lfm)
        self.assertEqual(parsed.root_name, "MainForm")
        self.assertEqual(parsed.root_class, "TForm")
        bind_names = [c.name for c in parsed.components]
        self.assertEqual(bind_names, ["BtnOk", "class", "lfmData", "SubFrame"])
        self.assertNotIn("InnerBtn", bind_names)
        self.assertIn("TStringGrid", parsed.classes)
        self.assertIn("TTimer", parsed.classes)
        self.assertIn("TFrame", parsed.classes)

    def test_case_insensitive_duplicate_warning_and_strict(self) -> None:
        lfm = (
            b"object F: TForm\n"
            b"  object OkBtn: TButton\n  end\n"
            b"  object okbtn: TButton\n  end\n"
            b"end\n"
        )
        parsed = lfm2hpp.parse_lfm_text(lfm, strict_duplicates=False)
        self.assertEqual(len(parsed.components), 1)
        self.assertEqual(len(parsed.warnings), 1)
        with self.assertRaises(lfm2hpp.LfmParseError):
            lfm2hpp.parse_lfm_text(lfm, strict_duplicates=True)

    def test_tpf0_rejected(self) -> None:
        with self.assertRaises(lfm2hpp.LfmParseError):
            lfm2hpp.parse_lfm_text(b"TPF0\x05TForm")

    def test_end_property_assignment_ignored(self) -> None:
        lfm = (
            b"object F: TForm\n"
            b"  end = 1\n"
            b"  end.Sub = 2\n"
            b"  Item = 0\n"
            b"  Item.Caption = 'hi'\n"
            b"  object = 3\n"
            b"  object B: TButton\n  end\n"
            b"end\n"
        )
        parsed = lfm2hpp.parse_lfm_text(lfm)
        self.assertEqual([c.name for c in parsed.components], ["B"])

    def test_root_inline_owns_direct_children(self) -> None:
        lfm = (
            b"inline MyFrame: TFrame\n"
            b"  object Btn: TButton\n  end\n"
            b"  inline Nested: TFrame\n"
            b"    object DeepBtn: TButton\n    end\n"
            b"  end\n"
            b"end\n"
        )
        parsed = lfm2hpp.parse_lfm_text(lfm)
        self.assertEqual(parsed.root_name, "MyFrame")
        self.assertEqual([c.name for c in parsed.components], ["Btn", "Nested"])

    def test_shadowed_and_macro_names_and_empty_form(self) -> None:
        cmap = lfm2hpp.scan_sdk_widget_headers(SDK_INC)
        lfm = (
            b"object F: TForm\n"
            b"  object ok: TButton\n  end\n"
            b"  object form: TPanel\n  end\n"
            b"  object missing: TLabel\n  end\n"
            b"  object ERROR: TLabel\n  end\n"
            b"  object DELETE: TLabel\n  end\n"
            b"end\n"
        )
        hpp, _ = lfm2hpp.generate_cpp_bundle(
            lfm2hpp.parse_lfm_text(lfm), "UiF", "", cmap, lfm, False, None, [], None, "bytes", False, False
        )
        self.assertIn("this->ok = _laz_form.find<", hpp)
        self.assertIn("this->form = _laz_form.find<", hpp)
        self.assertIn("this->missing = _laz_form.find<", hpp)
        self.assertIn("ERROR_{nullptr};", hpp)
        self.assertIn("DELETE_{nullptr};", hpp)

        empty = b"object EmptyForm: TForm\nend\n"
        empty_hpp, _ = lfm2hpp.generate_cpp_bundle(
            lfm2hpp.parse_lfm_text(empty), "UiEmpty", "", cmap, empty, True, None, [], None, "bytes", False, False
        )
        self.assertIn("(void)_laz_form;", empty_hpp)
        self.assertIn("(void)_laz_missing;", empty_hpp)

        with self.assertRaisesRegex(ValueError, "empty segment"):
            lfm2hpp.generate_cpp_bundle(
                lfm2hpp.parse_lfm_text(empty), "UiEmpty", "a::::b", cmap, empty, True, None, [], None, "bytes", False, False
            )

    def test_static_reg_uses_comment_note_and_non_empty_tu(self) -> None:
        import io
        from contextlib import redirect_stderr
        err = io.StringIO()
        with redirect_stderr(err):
            reg = lfm2hpp.generate_static_reg_cpp(["TForm", "TChart"], {"TStringGrid"}, False)
        self.assertIn("// NOTE: lazcpp sdk_static: LFM class TChart", reg)
        self.assertNotIn("#warning", reg)
        self.assertNotIn("#pragma message", reg)
        self.assertIn("TChart", err.getvalue())
        self.assertIn("extern void laz_static_reg_tu_anchor_();", reg)

    def test_wrap_format_raw_guards_and_delimiter_collision(self) -> None:
        cmap = lfm2hpp.scan_sdk_widget_headers(SDK_INC)
        small = b'\xef\xbb\xbfobject F: TForm\n  Caption = \')LAZ_LFM"\'\n  object B: TButton\n  end\nend\n'
        parsed = lfm2hpp.parse_lfm_text(small)
        hpp, cpp = lfm2hpp.generate_cpp_bundle(
            parsed, "UiF", "", cmap, small, False, None,
            ["my_crypt.hpp"], "MY_CRYPT", "raw", False, False,
        )
        self.assertIsNone(cpp)
        self.assertIn('#include "my_crypt.hpp"', hpp)
        self.assertIn('MY_CRYPT(R"LAZ_LFM_1(', hpp)
        self.assertNotIn("lfmBytes()", hpp)
        self.assertNotIn("lfmData()", hpp)
        self.assertNotIn("Decoder &&decode", hpp)

        # Trigraph rejected
        tri = b"object F: TForm\n  Caption = '??='\nend\n"
        with self.assertRaisesRegex(ValueError, "trigraph"):
            lfm2hpp.generate_cpp_bundle(
                lfm2hpp.parse_lfm_text(tri), "UiF", "", cmap, tri, False, None,
                [], "MY_CRYPT", "raw", False, False,
            )

        # >15360 B rejected
        huge = b"object F: TForm\n  Caption = '" + (b"A" * 16000) + b"'\nend\n"
        with self.assertRaisesRegex(ValueError, "15360"):
            lfm2hpp.generate_cpp_bundle(
                lfm2hpp.parse_lfm_text(huge), "UiF", "", cmap, huge, False, None,
                [], "MY_CRYPT", "raw", False, False,
            )

        # NUL rejected
        with self.assertRaisesRegex(ValueError, "NUL"):
            lfm2hpp.generate_cpp_bundle(
                parsed, "UiF", "", cmap, b"object F: TForm\x00\nend\n", False, None,
                [], "MY_CRYPT", "raw", False, False,
            )

    def test_transform_cmd_and_emit_cpp_cli(self) -> None:
        with tempfile.TemporaryDirectory() as td:
            d = pathlib.Path(td)
            lfm_path = d / "Main.lfm"
            lfm_path.write_text(
                "object MainForm: TForm\n  object Btn: TButton\n  end\n  object Grid: TStringGrid\n  end\nend\n",
                encoding="utf-8",
            )
            out_h = d / "UiMain.hpp"
            out_c = d / "UiMain.cpp"
            out_cls = d / "Main.classes"
            out_reg = d / "Main_reg.cpp"
            manifest = d / "static_reg_classes.txt"
            manifest.write_text("TStringGrid\n", encoding="utf-8")

            cmd = f'"{sys.executable}" -c "import sys; d=sys.stdin.buffer.read(); sys.stdout.buffer.write(bytes(b^0x5A for b in d))"'
            rc = lfm2hpp.main([
                str(lfm_path), "-o", str(out_h),
                "--namespace", "app::ui",
                "--emit-cpp", str(out_c),
                "--emit-classes", str(out_cls),
                "--emit-static-reg", str(out_reg),
                "--static-manifest", str(manifest),
                "--wrap-call", "myDecode",
                "--transform-cmd", cmd,
            ])
            self.assertEqual(rc, 0)
            hpp = out_h.read_text(encoding="utf-8")
            cpp = out_c.read_text(encoding="utf-8")
            reg = out_reg.read_text(encoding="utf-8")
            self.assertIn("kLfmTransformed = true", hpp)
            self.assertIn("myDecode(lfmData(), lfmSize())", hpp)
            self.assertNotIn("lfmBytes()", hpp)
            self.assertIn('#include "UiMain.hpp"', cpp)
            self.assertIn("app::ui::UiMainForm::lfmData()", cpp)
            self.assertEqual(out_cls.read_text(encoding="utf-8").splitlines(), ["TButton", "TForm", "TStringGrid"])
            self.assertIn("laz_reg_TStringGrid();", reg)
            self.assertNotIn("laz_reg_TButton", reg)

    def test_scada_studio_real_lfm(self) -> None:
        scada = ROOT / "examples" / "scada-studio" / "forms" / "ScadaStudio.lfm"
        if not scada.is_file():
            self.skipTest("ScadaStudio.lfm missing")
        parsed = lfm2hpp.parse_lfm_text(scada.read_bytes())
        self.assertEqual(parsed.root_class, "TForm")
        self.assertGreater(len(parsed.components), 10)
        cmap = lfm2hpp.scan_sdk_widget_headers(SDK_INC)
        hpp, _ = lfm2hpp.generate_cpp_bundle(
            parsed, "UiScadaStudio", "", cmap, scada.read_bytes(), False, None,
            [], None, "bytes", False, False,
        )
        self.assertIn("bool loadAndBind(::laz::Form &_laz_form", hpp)

    def test_custom_class_map_and_strict_types(self) -> None:
        with tempfile.TemporaryDirectory() as td:
            d = pathlib.Path(td)
            cm_path = d / "map.json"
            cm_path.write_text(
                json.dumps({"TMyCustom": {"type": "my::Custom", "include": "my_custom.hpp"}}),
                encoding="utf-8",
            )
            parsed = lfm2hpp.parse_lfm_text(
                b"object F: TForm\n  object C: TMyCustom\n  end\n  object U: TUnknown\n  end\nend\n"
            )
            cm = lfm2hpp.load_class_map_json(cm_path)
            hpp, _ = lfm2hpp.generate_cpp_bundle(
                parsed, "UiF", "", cm, b"", True, None, [], None, "bytes", False, False
            )
            self.assertIn('#include "my_custom.hpp"', hpp)
            self.assertIn("my::Custom C{nullptr};", hpp)
            self.assertIn("::laz::Widget U{nullptr}; // unmapped: TUnknown", hpp)
            with self.assertRaises(ValueError):
                lfm2hpp.generate_cpp_bundle(
                    parsed, "UiF", "", cm, b"", True, None, [], None, "bytes", False, True
                )

    def test_no_embed_cli_rejects_wrap_and_allows_emit_classes(self) -> None:
        with tempfile.TemporaryDirectory() as td:
            d = pathlib.Path(td)
            lfm_path = d / "F.lfm"
            lfm_path.write_text("object F: TForm\n  object B: TButton\n  end\nend\n", encoding="utf-8")
            out_h = d / "UiF.hpp"
            out_cls = d / "F.classes"
            rc = lfm2hpp.main([str(lfm_path), "-o", str(out_h), "--no-embed", "--emit-classes", str(out_cls)])
            self.assertEqual(rc, 0)
            self.assertNotIn("loadAndBind(", out_h.read_text(encoding="utf-8"))
            self.assertEqual(out_cls.read_text(encoding="utf-8").splitlines(), ["TButton", "TForm"])
            proc = subprocess.run(
                [sys.executable, str(ROOT / "scripts" / "lfm2hpp.py"), str(lfm_path), "-o", str(out_h), "--no-embed", "--wrap-call", "X"],
                capture_output=True, text=True,
            )
            self.assertNotEqual(proc.returncode, 0)


if __name__ == "__main__":
    unittest.main()

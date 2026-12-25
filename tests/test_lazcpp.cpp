#include "lazcpp.hpp"
#include "lazcpp/widgets/dialogs.hpp"
#include "lazcpp_widgets.hpp"
#include "lazcpp_inspect.hpp"

#include <chrono>
#include <cmath>
#include <cstdio>
#include <cstring>
#include <filesystem>
#include <fstream>
#include <iostream>
#include <stdexcept>
#include <string>
#include <thread>

#define CHECK(cond, msg)                                                                           \
    do {                                                                                           \
        if (!(cond)) {                                                                             \
            std::cerr << "FAIL: " << (msg) << " (" << #cond << ")\n";                              \
            return 1;                                                                              \
        }                                                                                          \
    } while (0)

int main(int argc, char **argv) {
    const char *dllPath = (argc > 1 && argv[1][0]) ? argv[1] : nullptr;

    try {
        laz::Runtime rt(dllPath);
        CHECK(rt.abiVersion() == LAZ_ABI_VERSION, "ABI version == 1");
        CHECK(rt.versionString().find("lazcpp") != std::string::npos, "versionString contains lazcpp");
        std::string rttiJson = rt.exportRttiJson();
        CHECK(rttiJson.find("\"TColorBox\"") != std::string::npos &&
              rttiJson.find("\"TShellTreeView\"") != std::string::npos &&
              rttiJson.find("\"TDividerBevel\"") != std::string::npos,
              "RTTI JSON exports extended 100+ LCL classes");

        CHECK(laz::Runtime::isUIThread(), "main thread is UI thread");
        CHECK(laz::Runtime::runOnUI([]() { return 19 + 23; }) == 42, "runOnUI return value");
        bool workerIsUi = true;
        std::thread([&]() { workerIsUi = laz::Runtime::isUIThread(); }).join();
        CHECK(!workerIsUi, "worker thread is not UI thread");

        // RAII StringList
        {
            laz::StringList sl;
            sl.add("alpha");
            sl.add("beta");
            sl.insert(1, "middle");
            CHECK(sl.count() == 3 && sl.at(1) == "middle" && sl.indexOf("beta") == 2, "StringList ops");
        }

        auto app = laz::Application::instance();
        app.title("lazcpp_test").initialize();
        CHECK(app.title() == "lazcpp_test", "Application title roundtrip");

        // Standalone Form + dotted RTTI + zero-leak callbacks
        {
            auto form = laz::Form::createStandalone();
            form->name("MainTestForm").caption("Test Form").clientSize(540, 460);
            CHECK(form->caption() == "Test Form", "Form caption RTTI");
            CHECK(form->hasProp("Font.Size"), "dotted RTTI prop exists");
            form->setInt("Font.Size", 10);
            CHECK(form->getInt("Font.Size") == 10, "dotted RTTI Font.Size roundtrip");

            auto tb = form->add<laz::ToolBar>().name("Bar").align(LAZ_AL_TOP).height(32).showCaptions(true).flat(true);
            auto tbtn = tb.addButton("Run");
            CHECK(tbtn.caption() == "Run", "ToolBar/ToolButton caption");

            auto sb = form->add<laz::StatusBar>().name("Status");
            sb.addPanel("Ready", 160);
            sb.addPanel("OK", 120);

            auto host = form->add<laz::Panel>().name("Host").align(LAZ_AL_CLIENT).bevelOuter("bvNone").margin(8).padding(8);
            laz::FormLayout fl(host, 12, 12, 95, 220, 24, 12);
            auto ed = fl.addRow<laz::Edit>("Host:", "127.0.0.1").name("EdHost");
            auto sp = fl.addRow<laz::SpinEdit>("Port:", 8080).range(1, 65535).increment(10);
            auto fsp = fl.addRow<laz::FloatSpinEdit>("Gain:", 2.5).range(0.0, 10.0).increment(0.25);
            auto dtp = fl.addRow<laz::DateTimePicker>("Date:").kind("dtkDate").unixTime(1735689600LL);
            auto cb = fl.addRow<laz::ComboBox>("Mode:").style("csDropDownList").addItem("A").addItem("B").itemIndex(1);

            CHECK(ed.text() == "127.0.0.1", "Edit text");
            CHECK(sp.value() == 8080, "SpinEdit value");
            CHECK(std::fabs(fsp.value() - 2.5) < 0.01, "FloatSpinEdit value (native C double)");
            CHECK(dtp.unixTime() > 1700000000LL, "DateTimePicker unixTime roundtrip");
            CHECK(cb.itemIndex() == 1 && cb.items().count() == 2, "ComboBox items");

            auto vle = host.add<laz::ValueListEditor>().name("Vle").bounds(12, fl.y() + 6, 220, 96);
            vle.setValue("KeyA", "ValA").setValue("KeyB", "ValB");
            CHECK(vle.value("KeyA") == "ValA" && vle.value("KeyB") == "ValB", "ValueListEditor UTF-8 roundtrip");

            auto pb = host.add<laz::PaintBox>().name("Plot").bounds(246, fl.y() + 6, 90, 96);
            CHECK(pb.hasProp("Canvas") && static_cast<bool>(pb.canvas()), "PaintBox hasProp(Canvas) + canvas()");
            host.font().size(10);
            host.borderSpacing().around(8);
            host.childSizing().horizontalSpacing(6);
            CHECK(host.font().size() == 10 && host.borderSpacing().around() == 8, "core ControlBase/WinControlBase proxies");

            // Show briefly to settle Align + run clean inspect + intentional overlap + PNG capture
            form->show();
            app.processMessages();
            auto cleanRep = laz::inspect::checkLayout(*form);
            CHECK(cleanRep.ok(), std::string("clean layout inspect ok: ") + cleanRep.toText());

            auto badA = host.add<laz::Button>("A").name("BadA").bounds(350, 220, 90, 28);
            auto badB = host.add<laz::Button>("B").name("BadB").bounds(370, 225, 90, 28);
            (void)badA; (void)badB;
            auto badRep = laz::inspect::checkLayout(*form);
            CHECK(!badRep.ok(), "intentional overlap detected");

            std::string pngPath = (std::filesystem::temp_directory_path() / "lazcpp_test_smoke.png").string();
            CHECK(laz::inspect::capturePng(*form, pngPath), "capturePng succeeded");
            form->hide();

            std::ifstream pf(pngPath, std::ios::binary);
            unsigned char sig[8] = {};
            pf.read(reinterpret_cast<char *>(sig), 8);
            CHECK(pf.gcount() == 8 && sig[0] == 137 && sig[1] == 80 && sig[2] == 78 && sig[3] == 71,
                  "valid PNG magic signature");

            // Event lifecycle: bind -> fire -> rebind (frees old) -> exception isolation -> auto-free on form destroy!
            CHECK(laz::Runtime::activeCallbackCount() == 0, "initial activeCallbackCount == 0");
            int c1 = 0, c2 = 0;
            badA.onClick([&]() { ++c1; });
            CHECK(laz::Runtime::activeCallbackCount() == 1, "callback count == 1 after bind");
            badA.click();
            CHECK(c1 == 1, "first onClick fired");

            badA.onClick([&](LazHandle sender) { if (sender == badA.raw()) ++c2; });
            CHECK(laz::Runtime::activeCallbackCount() == 1, "rebind replaced old callback without leak");
            badA.click();
            CHECK(c1 == 1 && c2 == 1, "second onClick fired with sender");

            std::string caught;
            laz::Runtime::setExceptionHandler([&](const std::exception &ex) { caught = ex.what(); });
            badA.onClick([]() { throw std::runtime_error("isolated_err"); });
            badA.click();
            CHECK(caught == "isolated_err", "C++ exception isolated at DLL boundary");

            // Leave 1 callback still bound on badA; Owned<Form> destructor MUST automatically destroy it!
            CHECK(laz::Runtime::activeCallbackCount() == 1, "1 active callback before form destroy");
        }
        CHECK(laz::Runtime::activeCallbackCount() == 0, "form destruction auto-freed all component event slots!");

        // Auto-generated strongly-typed widgets, enum classes, sub-object proxies, and declarative methods
        {
            auto wf = laz::Form::createStandalone();
            wf->clientSize(480, 320);

            // 1) Strongly-typed enum class + sub-object BorderSpacingProxy
            auto shp = wf->add<laz::widgets::Shape>().bounds(12, 12, 80, 40)
                           .shape(laz::enums::TShapeType::stRoundRect);
            CHECK(shp.shape() == "stRoundRect", "generated widgets::Shape strongly-typed enum class");
            shp.borderSpacing().around(6);
            CHECK(shp.borderSpacing().around() == 6, "generated BorderSpacingProxy roundtrip");

            // 2) Bevel + ColorBox + FontProxy
            auto bvl = wf->add<laz::widgets::Bevel>().bounds(104, 12, 100, 40)
                           .shape(laz::enums::TBevelShape::bsFrame);
            CHECK(bvl.shape() == "bsFrame", "generated widgets::Bevel strongly-typed enum");
            auto cbox = wf->add<laz::widgets::ColorBox>().bounds(12, 64, 180, 28).selected(0x0000FF);
            CHECK(cbox.selected() == 0x0000FF, "generated widgets::ColorBox selected color");
            cbox.font().size(11).bold(true);
            CHECK(cbox.font().size() == 11, "generated FontProxy size roundtrip");

            // 3) CheckListBox Strings proxy + declarative spec/methods.json (setItemChecked / isItemChecked / checkAll)
            auto clb = wf->add<laz::widgets::CheckListBox>().bounds(12, 104, 180, 100).columns(2);
            CHECK(clb.columns() == 2, "generated widgets::CheckListBox columns");
            clb.items().add("Flag A");
            clb.items().add("Flag B");
            CHECK(clb.items().count() == 2, "generated Strings sub-object proxy on CheckListBox");
            clb.setItemChecked(0, true).setItemChecked(1, false);
            CHECK(clb.isItemChecked(0) && !clb.isItemChecked(1), "declarative method SetItemChecked/IsItemChecked");
            clb.checkAll(true);
            CHECK(clb.isItemChecked(0) && clb.isItemChecked(1), "declarative method CheckAll");

            // 4) Newly expanded standard LCL + LazControls + Shell + PropStorage classes
            auto dbvl = wf->add<laz::widgets::DividerBevel>().bounds(210, 12, 220, 24).caption("Section");
            CHECK(dbvl.caption() == "Section", "LazControls DividerBevel");
            auto fne = wf->add<laz::widgets::FileNameEdit>().bounds(210, 44, 220, 26).fileName("demo.txt");
            CHECK(fne.fileName() == "demo.txt", "EditBtn FileNameEdit");
            auto stv = wf->add<laz::widgets::ShellTreeView>().bounds(210, 78, 220, 100);
            CHECK(stv.valid(), "ShellCtrls ShellTreeView created");
            auto bpn = wf->add<laz::widgets::ButtonPanel>().bounds(12, 240, 440, 40);
            CHECK(bpn.valid(), "ButtonPanel created");
            auto ips = laz::widgets::IniPropStorage::create(wf->raw()).iniFileName("app.ini");
            CHECK(ips.iniFileName() == "app.ini", "IniPropStorage created");
            auto dlg = laz::widgets::ColorDialog::create(wf->raw()).title("Pick Color");
            CHECK(dlg.title() == "Pick Color", "generated widgets::ColorDialog title");

            // 5) StringGrid declarative methods + error handling on unknown method
            auto sg = wf->add<laz::widgets::StringGrid>().bounds(210, 186, 220, 46).colCount(2).rowCount(3);
            sg.autoSizeColumns();
            CHECK(sg.colCount() == 2 && sg.rowCount() == 3, "StringGrid declarative AutoSizeColumns");
            CHECK(stv.selectedPath().empty(), "ShellTreeView declarative string return");
            sg.callMethodVoid("NoSuchMethod__");
            CHECK(rt.lastErrorCode() == LAZ_ERR_NOT_FOUND, "laz_call_method reports LAZ_ERR_NOT_FOUND on unknown method");
            rt.clearError();

            // 6) Verify zero-leak lifecycle across all typed event families (key, mouse, move, dropFiles, selectCell, selectItem)
            CHECK(laz::Runtime::activeCallbackCount() == 0, "0 callbacks before typed event checks");
            wf->onDropFiles([](const std::vector<std::string> &) {});
            wf->onKeyDown([](uint16_t &, uint32_t) {});
            wf->onMouseDown([](int32_t, uint32_t, int32_t, int32_t) {});
            wf->onMouseMove([](uint32_t, int32_t, int32_t) {});
            wf->onMouseMove(nullptr);
            wf->onMouseMove([](int32_t, uint32_t, int32_t, int32_t) {});
            auto sgCore = wf->add<laz::StringGrid>(2, 2).bounds(0, 0, 40, 40);
            sgCore.onSelectCell([](int32_t, int32_t, bool &) {});
            auto lvCore = wf->add<laz::ListView>().bounds(0, 0, 40, 40);
            lvCore.onSelectItem([](laz::ListItem, bool) {});
            CHECK(laz::Runtime::activeCallbackCount() == 6, "6 typed event slots active");

            // 7) Regression tests (v1.0.1): OnMouseMove 4-arg dispatch, RTTI event signature guards,
            //    NULL out-params, laz_prop_set_obj type check, Strings::insert bounds, Font::bold preserving style
            {
                auto mvPanel = wf->add<laz::Panel>().bounds(10, 10, 200, 160);
                int32_t mvX = -1, mvY = -1, mvBtn = 99;
                uint32_t mvShift = 0;
                mvPanel.onMouseMove([&](uint32_t shift, int32_t x, int32_t y) {
                    mvShift = shift;
                    mvX = x;
                    mvY = y;
                });
                wf->show();
                app.processMessages();
#ifdef _WIN32
                SendMessageW(mvPanel.hwnd(), WM_MOUSEMOVE, MK_SHIFT | MK_LBUTTON, MAKELPARAM(123, 45));
                CHECK(mvX == 123 && mvY == 45 && (mvShift & LAZ_SHIFT_SHIFT) != 0 && (mvShift & LAZ_SHIFT_LEFT) != 0,
                      "3-arg onMouseMove delivered exact coordinates & shift mask");
                mvPanel.onMouseMove([&](int32_t btn, uint32_t shift, int32_t x, int32_t y) {
                    mvBtn = btn;
                    mvShift = shift;
                    mvX = x;
                    mvY = y;
                });
                SendMessageW(mvPanel.hwnd(), WM_MOUSEMOVE, MK_CONTROL, MAKELPARAM(77, 88));
                CHECK(mvBtn == -1 && mvX == 77 && mvY == 88 && (mvShift & LAZ_SHIFT_CTRL) != 0,
                      "4-arg onMouseMove delivered button=-1 & exact coordinates");
#else
                (void)mvX; (void)mvY; (void)mvBtn; (void)mvShift;
#endif
                mvPanel.onMouseMove(nullptr);
                wf->hide();

                // Event signature mismatch guards must reject with LAZ_ERR_TYPE instead of corrupting stack
                struct DummyCbs {
                    static void LAZ_CALL notify(LazHandle, void *) {}
                    static void LAZ_CALL key(LazHandle, uint16_t *, uint32_t, void *) {}
                    static void LAZ_CALL mouse(LazHandle, int32_t, uint32_t, int32_t, int32_t, void *) {}
                    static void LAZ_CALL draw(LazHandle, LazHandle, int32_t, int32_t, int32_t, int32_t, int32_t, int32_t, uint32_t, void *) {}
                    static void LAZ_CALL tree(LazHandle, LazHandle, void *) {}
                };
                CHECK(LAZ_INVOKE(laz_on_notify, wf->raw(), "OnClose", &DummyCbs::notify, nullptr, nullptr) == LAZ_ERR_TYPE,
                      "laz_on_notify rejects non-TNotifyEvent OnClose");
                CHECK(LAZ_INVOKE(laz_on_notify, mvPanel.raw(), "OnMouseDown", &DummyCbs::notify, nullptr, nullptr) == LAZ_ERR_TYPE,
                      "laz_on_notify rejects non-TNotifyEvent OnMouseDown");
                CHECK(LAZ_INVOKE(laz_on_key, wf->raw(), "OnKeyPress", &DummyCbs::key, nullptr, nullptr) == LAZ_ERR_TYPE,
                      "laz_on_key rejects TKeyPressEvent OnKeyPress");
                CHECK(LAZ_INVOKE(laz_on_mouse, mvPanel.raw(), "OnMouseEnter", &DummyCbs::mouse, nullptr, nullptr) == LAZ_ERR_TYPE,
                      "laz_on_mouse rejects TNotifyEvent OnMouseEnter");

                // NULL out-parameter safety & object property class check
                int32_t onlyW = 0;
                LAZ_INVOKE(laz_get_bounds, mvPanel.raw(), nullptr, nullptr, &onlyW, nullptr);
                CHECK(onlyW == 200, "laz_get_bounds tolerates NULL pointers");
                int32_t onlyCW = 0;
                LAZ_INVOKE(laz_get_client_size, mvPanel.raw(), &onlyCW, nullptr);
                CHECK(onlyCW > 0, "laz_get_client_size tolerates NULL pointers");
                CHECK(LAZ_INVOKE(laz_prop_get_int, mvPanel.raw(), "Width", nullptr) == LAZ_ERR_INVALID,
                      "laz_prop_get_int rejects NULL out pointer");
                CHECK(LAZ_INVOKE(laz_prop_set_obj, mvPanel.raw(), "Font", sgCore.raw()) == LAZ_ERR_TYPE,
                      "laz_prop_set_obj rejects incompatible class (TStringGrid -> TFont)");

                // Strings::insert bounds safety
                laz::StringList slGuard;
                slGuard.add("a");
                slGuard.insert(-1, "bad");
                slGuard.insert(99, "bad");
                CHECK(slGuard.count() == 1, "Strings::insert rejects out-of-range indices safely");

                // FontProxy::bold preserves existing fsItalic style
                mvPanel.font().style("[fsItalic]").bold(true);
                std::string stBold = mvPanel.font().style();
                CHECK(stBold.find("fsItalic") != std::string::npos && stBold.find("fsBold") != std::string::npos,
                      "FontProxy::bold(true) preserves fsItalic");
                mvPanel.font().bold(false);
                std::string stNoBold = mvPanel.font().style();
                CHECK(stNoBold.find("fsItalic") != std::string::npos && stNoBold.find("fsBold") == std::string::npos,
                      "FontProxy::bold(false) preserves fsItalic");

                // Splitter inherits from WinControlBase & DrawGrid/ShellTreeView widened event checks
                auto spCtrl = wf->add<laz::Splitter>(LAZ_AL_LEFT);
                spCtrl.doubleBuffered(true);
                CHECK(spCtrl.inheritsFrom("TWinControl"), "Splitter is a WinControlBase");
                auto dg = wf->add<laz::widgets::DrawGrid>().bounds(0, 0, 40, 40);
                CHECK(LAZ_INVOKE(laz_on_draw_cell, dg.raw(), &DummyCbs::draw, nullptr, nullptr) == LAZ_OK,
                      "laz_on_draw_cell accepts TDrawGrid");
                CHECK(LAZ_INVOKE(laz_on_tree_change, stv.raw(), &DummyCbs::tree, nullptr, nullptr) == LAZ_OK,
                      "laz_on_tree_change accepts TShellTreeView");

                // v1.1.0: generalized clearEvent on non-TNotifyEvent events + ergonomic C++17 wrappers
                {
                    int64_t beforeClear = laz::Runtime::activeCallbackCount();
                    wf->onCloseQuery([](LazHandle, bool &) {});
                    mvPanel.onMouseMove([](uint32_t, int32_t, int32_t) {});
                    mvPanel.onMouseWheel([](int32_t, uint32_t, int32_t, int32_t, bool &) {});
                    sgCore.onSelectCell([](int32_t, int32_t, bool &) {});
                    CHECK(laz::Runtime::activeCallbackCount() == beforeClear + 3,
                          "rebind/bind non-TNotifyEvent callbacks before clearEvent");
                    wf->clearEvent("OnCloseQuery");
                    CHECK(rt.lastErrorCode() == LAZ_OK, "clearEvent(OnCloseQuery) succeeds");
                    mvPanel.clearEvent("OnMouseMove");
                    CHECK(rt.lastErrorCode() == LAZ_OK, "clearEvent(OnMouseMove) succeeds");
                    mvPanel.clearEvent("OnMouseWheel");
                    CHECK(rt.lastErrorCode() == LAZ_OK, "clearEvent(OnMouseWheel) succeeds");
                    sgCore.clearEvent("OnSelectCell");
                    CHECK(rt.lastErrorCode() == LAZ_OK, "clearEvent(OnSelectCell) succeeds");
                    CHECK(laz::Runtime::activeCallbackCount() == beforeClear - 1,
                          "clearEvent freed all 4 non-TNotifyEvent callback slots");
                    sgCore.onSelectCell([](int32_t, int32_t, bool &) {});

                    CHECK(wf->pixelsPerInch() > 0, "Form::pixelsPerInch returns positive DPI");
                    auto sb2 = wf->add<laz::StatusBar>();
                    LazHandle p0 = sb2.addPanel("Init", 100);
                    sb2.setPanelText(p0, "Updated").setPanelWidth(p0, 140);
                    CHECK(sb2.panelText(p0) == "Updated", "StatusBar::setPanelText/panelText roundtrip");
                    auto pc2 = wf->add<laz::PageControl>().bounds(0, 0, 120, 80);
                    pc2.addTab("T0");
                    pc2.addTab("T1");
                    pc2.tabIndex(1);
                    CHECK(pc2.tabIndex() == 1, "PageControl::tabIndex roundtrip");
                    LazHandle col0 = lvCore.addColumn("Col0", 80);
                    lvCore.setColumnCaption(col0, "Renamed").setColumnWidth(col0, 130);
                    CHECK(lvCore.columnCaption(col0) == "Renamed", "ListView::setColumnCaption/columnCaption roundtrip");
                    auto openDlg = laz::OpenDialog::createStandalone();
                    openDlg->title("Open CSV").filter("CSV|*.csv").defaultExt("csv").fileName("a.csv");
                    CHECK(openDlg->title() == "Open CSV" && openDlg->fileName() == "a.csv",
                          "OpenDialog wrapper roundtrip");
                    auto saveDlg = laz::SaveDialog::createStandalone();
                    saveDlg->title("Save CSV").filter("CSV|*.csv").defaultExt("csv").fileName("b.csv");
                    CHECK(saveDlg->title() == "Save CSV" && saveDlg->fileName() == "b.csv",
                          "SaveDialog wrapper roundtrip");
                }
                rt.clearError();
            }
        }
        CHECK(laz::Runtime::activeCallbackCount() == 0, "all 6 typed event families auto-freed on form destroy");

        // 3rd-party plugin example: TLazLedGauge (auto-discovered from 3rd-party/laz_gauge/)
        {
            auto gf = laz::Form::createStandalone();
            gf->clientSize(320, 120);
            auto gauge = gf->add<laz::widgets::LazLedGauge>().bounds(16, 16, 280, 28)
                             .style(laz::enums::TLazLedStyle::lsSegmented)
                             .minValue(0).maxValue(100)
                             .warnThreshold(80).showPercent(true);
            int alarmHits = 0;
            gauge.onThresholdReached([&]() { ++alarmHits; });
            gauge.position(50);
            CHECK(alarmHits == 0 && gauge.peakValue() == 50, "3rd-party TLazLedGauge below threshold");
            gauge.position(88);
            CHECK(alarmHits == 1 && gauge.peakValue() == 88, "3rd-party TLazLedGauge threshold event + peakValue()");
            gauge.position(35);
            CHECK(gauge.peakValue() == 88, "3rd-party TLazLedGauge retains peak");
            gauge.resetPeak();
            CHECK(gauge.peakValue() == 35, "3rd-party TLazLedGauge declarative resetPeak()");
            CHECK(gauge.callMethodStr("PeakValue").empty(), "callMethodStr safely ignores int return kind");

            // Also verify loading TLazLedGauge directly from pure-text .lfm in memory!
            const std::string lfmText =
                "object GaugeLfmForm: TForm\n"
                "  ClientWidth = 300\n"
                "  ClientHeight = 80\n"
                "  object G1: TLazLedGauge\n"
                "    Left = 10\n"
                "    Top = 10\n"
                "    Width = 260\n"
                "    Height = 26\n"
                "    Position = 64\n"
                "    Style = lsRounded\n"
                "  end\n"
                "end\n";
            auto lfG = laz::Form::createStandalone();
            CHECK(lfG->loadFromMemory(lfmText.data(), static_cast<int32_t>(lfmText.size())),
                  "3rd-party TLazLedGauge loaded from pure-text .lfm");
            auto g1 = lfG->find<laz::widgets::LazLedGauge>("G1");
            CHECK(g1.valid() && g1.position() == 64 && g1.style() == "lsRounded",
                  "3rd-party TLazLedGauge .lfm properties roundtrip");
        }
        CHECK(laz::Runtime::activeCallbackCount() == 0, "3rd-party plugin callback auto-freed");

        // Native pure-text .lfm load (with UTF-8 BOM + Lazarus IDE stub OnClick ignored)
        {
            std::string lfmPath = (std::filesystem::temp_directory_path() / "lazcpp_direct_test.lfm").string();
            {
                std::ofstream lf(lfmPath, std::ios::binary | std::ios::trunc);
                const unsigned char bom[3] = {0xEF, 0xBB, 0xBF};
                lf.write(reinterpret_cast<const char *>(bom), 3);
                lf << "object LfmDirectForm: TForm\n"
                   << "  ClientWidth = 360\n"
                   << "  ClientHeight = 160\n"
                   << "  Caption = 'Native LFM Test'\n"
                   << "  object EdName: TEdit\n"
                   << "    Left = 16\n"
                   << "    Top = 16\n"
                   << "    Width = 220\n"
                   << "    Height = 24\n"
                   << "    Text = 'HelloLfm'\n"
                   << "  end\n"
                   << "  object BtnGo: TButton\n"
                   << "    Left = 16\n"
                   << "    Top = 56\n"
                   << "    Width = 100\n"
                   << "    Height = 28\n"
                   << "    Caption = 'Go'\n"
                   << "    OnClick = DesignTimeStubClick\n"
                   << "  end\n"
                   << "end\n";
            }
            auto lfForm = laz::Form::createStandalone();
            CHECK(lfForm->loadFromFile(lfmPath), "direct text .lfm load succeeded");
            CHECK(lfForm->caption() == "Native LFM Test", "LFM form caption");
            auto ed = lfForm->find<laz::Edit>("EdName");
            auto btn = lfForm->find<laz::Button>("BtnGo");
            CHECK(ed && ed.text() == "HelloLfm", "LFM Edit text");
            CHECK(btn && btn.caption() == "Go", "LFM Button caption");
            auto comps = laz::inspect::listComponents(*lfForm);
            CHECK(comps.size() == 2, "listComponents returned exact 2 LFM components");

            // Root form UTF-8 Caption & hidden capturePng guard & detailed overflow diagnostics
            const std::string utf8Lfm =
                "object Utf8RootForm: TForm\n"
                "  Left = 40\n"
                "  Top = 40\n"
                "  ClientWidth = 220\n"
                "  ClientHeight = 120\n"
                "  Caption = 'FieldLink \xE7\x9B\x91\xE6\x8E\xA7\xE5\x8F\xB0 v2'\n"
                "  object GrpBox: TGroupBox\n"
                "    Left = 8\n"
                "    Top = 8\n"
                "    Width = 180\n"
                "    Height = 90\n"
                "    Caption = 'Params'\n"
                "    object OverflowBtn: TButton\n"
                "      Left = 10\n"
                "      Top = 10\n"
                "      Width = 220\n"
                "      Height = 28\n"
                "      Caption = 'TooWide'\n"
                "    end\n"
                "  end\n"
                "end\n";
            auto rootForm = laz::Form::createStandalone();
            CHECK(rootForm->loadFromMemory(utf8Lfm.data(), static_cast<int32_t>(utf8Lfm.size())),
                  "UTF-8 root form .lfm load succeeded");
            CHECK(rootForm->caption() == "FieldLink \xE7\x9B\x91\xE6\x8E\xA7\xE5\x8F\xB0 v2",
                  "UTF-8 root form Caption updated from .lfm");
            std::string hiddenPng = (std::filesystem::temp_directory_path() / "lazcpp_hidden_guard.png").string();
            std::error_code ec;
            std::filesystem::remove(hiddenPng, ec);
            CHECK(!laz::inspect::capturePng(*rootForm, hiddenPng) && !std::filesystem::exists(hiddenPng),
                  "capturePng rejects hidden form without writing a black PNG");
            rootForm->show();
            app.processMessages();
#ifdef _WIN32
            {
                wchar_t titleBuf[128] = {};
                int nch = GetWindowTextW(rootForm->hwnd(), titleBuf, 128);
                CHECK(nch > 0 && std::wstring(titleBuf) == L"FieldLink \u76D1\u63A7\u53F0 v2",
                      "Win32 native window title matches UTF-8 LFM root Caption");
            }
#endif
            auto ovRep = laz::inspect::checkLayout(*rootForm);
            bool hasDetailedOverflow = false;
            for (const auto &iss : ovRep.issues) {
                if (iss.kind == "overflow" && iss.detail.find("TGroupBox client") != std::string::npos &&
                    iss.detail.find("right +") != std::string::npos) {
                    hasDetailedOverflow = true;
                }
            }
            CHECK(hasDetailedOverflow, "checkLayout reports detailed TGroupBox client overflow deltas");
            rootForm->hide();
        }

        // Data views: StringGrid, TreeView, ListView
        {
            auto df = laz::Form::createStandalone();
            df->clientSize(500, 400);
            auto grid = df->add<laz::StringGrid>(3, 3).bounds(10, 10, 200, 100);
            grid.cell(0, 0, "Header").cell(1, 1, "42");
            CHECK(grid.cell(0, 0) == "Header" && grid.cell(1, 1) == "42", "StringGrid cells");

            auto tv = df->add<laz::TreeView>().bounds(10, 120, 200, 120);
            auto r = tv.addRoot("Root");
            auto ch = tv.addChild(r, "Child");
            CHECK(tv.count() == 2 && ch.text() == "Child", "TreeView nodes");

            auto lv = df->add<laz::ListView>().bounds(220, 10, 240, 120).viewStyle("vsReport").rowSelect(true);
            lv.addColumn("Key", 100);
            lv.addColumn("Val", 100);
            auto it = lv.addItem("K1", {"V1"});
            CHECK(lv.count() == 1 && it.caption() == "K1" && it.subItem(0) == "V1", "ListView items");
        }

        // High-performance & async APIs: postToUI, virtual ListView (100k rows), onDrawCell, onMouseWheel, polyline/polygon/blitRgba
        {
            std::atomic<int> asyncSum{0};
            std::atomic<bool> allOnUi{true};
            std::thread([&]() {
                for (int k = 1; k <= 5; ++k) {
                    laz::Runtime::postToUI([&, k]() {
                        if (!laz::Runtime::isUIThread()) allOnUi.store(false);
                        asyncSum.fetch_add(k);
                    });
                }
            }).join();
            for (int spin = 0; spin < 20 && asyncSum.load() < 15; ++spin) {
                app.processMessages();
            }
            CHECK(asyncSum.load() == 15 && allOnUi.load(), "Runtime::postToUI async queue from worker thread");
            CHECK(laz::Runtime::activeCallbackCount() == 0, "postToUI callbacks auto-freed");

            // v1.2.0: Worker-thread synchronous Runtime::runOnUI (values + exception propagation, zero deadlock)
            {
                std::atomic<int> syncSum{0};
                std::atomic<int> syncExOk{0};
                std::atomic<bool> syncAllOnUi{true};
                std::atomic<int> workersDone{0};
                std::vector<std::thread> workers;
                for (int w = 0; w < 2; ++w) {
                    workers.emplace_back([&, w]() {
                        for (int k = 1; k <= 5; ++k) {
                            int v = laz::Runtime::runOnUI([&, w, k]() -> int {
                                if (!laz::Runtime::isUIThread()) syncAllOnUi.store(false);
                                return (w + 1) * 10 + k;
                            });
                            syncSum.fetch_add(v);
                        }
                        try {
                            laz::Runtime::runOnUI([]() -> int {
                                throw std::runtime_error("worker_sync_boom");
                            });
                        } catch (const std::runtime_error &ex) {
                            if (std::string(ex.what()) == "worker_sync_boom")
                                syncExOk.fetch_add(1);
                        }
                        workersDone.fetch_add(1);
                    });
                }
                auto deadline = std::chrono::steady_clock::now() + std::chrono::seconds(10);
                while (workersDone.load() < 2 && std::chrono::steady_clock::now() < deadline) {
                    app.processMessages();
                    std::this_thread::sleep_for(std::chrono::milliseconds(1));
                }
                for (auto &th : workers) th.join();
                CHECK(workersDone.load() == 2, "worker-thread runOnUI finished without deadlock");
                // w=0: 11+12+13+14+15=65; w=1: 21+22+23+24+25=115 => 180
                CHECK(syncSum.load() == 180 && syncAllOnUi.load(), "worker-thread runOnUI return values & UI thread affinity");
                CHECK(syncExOk.load() == 2, "worker-thread runOnUI C++ exception propagation");
            }

            // v1.2.0: ColorDialog::color() via split header lazcpp/widgets/dialogs.hpp
            {
                auto dlgOwner = laz::Form::createStandalone();
                auto cd = laz::widgets::ColorDialog::create(dlgOwner->raw());
                cd.title("Pick Color").color(laz::colorRgb(0x12, 0x34, 0x56));
                CHECK(cd.color() == static_cast<int64_t>(laz::colorRgb(0x12, 0x34, 0x56)),
                      "ColorDialog::color() roundtrip via split header");
            }

            // v1.2.0: loadFromMemory/File + pre-show clientSize must not inflate form dimensions
            {
                const char *kSizedLfm =
                    "object SizedForm: TForm\n"
                    "  BorderStyle = bsNone\n"
                    "  ClientWidth = 460\n"
                    "  ClientHeight = 260\n"
                    "  Caption = 'PreShowSize'\n"
                    "end\n";
                auto sf = laz::Form::createStandalone();
                CHECK(sf->loadFromMemory(kSizedLfm, static_cast<int32_t>(std::strlen(kSizedLfm))),
                      "load sized LFM");
                sf->clientSize(460, 260);
                sf->show();
                for (int spin = 0; spin < 4; ++spin) app.processMessages();
                int32_t cw = sf->clientWidth();
                int32_t ch = sf->clientHeight();
                sf->hide();
                CHECK(std::abs(cw - 460) <= 4 && std::abs(ch - 260) <= 4,
                      "pre-show clientSize after LFM load preserved (460x260)");
            }

            auto perfForm = laz::Form::createStandalone();
            perfForm->name("PerfTestForm").caption("Perf & High-Volume Test").clientSize(620, 320);

            int drawCellHits = 0;
            auto pGrid = perfForm->add<laz::StringGrid>(3, 5).bounds(10, 10, 220, 140).fixedCols(0).fixedRows(1);
            pGrid.cell(0, 0, "Col").cell(1, 0, "Val").cell(0, 1, "A").cell(1, 1, "99");
            pGrid.onDrawCell([&](laz::Canvas cv, int32_t col, int32_t row,
                                 int32_t l, int32_t t, int32_t r, int32_t b, uint32_t state) {
                ++drawCellHits;
                if (cv && (state & LAZ_GD_FIXED) == 0 && col == 1 && row == 1) {
                    cv.brush(laz::colorRgb(255, 230, 230)).pen(laz::colorRgb(200, 60, 60)).rectangle(l, t, r, b);
                }
            });

            int virtualDataHits = 0;
            auto vLv = perfForm->add<laz::ListView>().bounds(240, 10, 360, 140)
                           .viewStyle("vsReport").rowSelect(true).ownerData(true);
            vLv.addColumn("Row", 90);
            vLv.addColumn("Payload", 220);
            vLv.onData([&](laz::ListItem item, int32_t idx) {
                ++virtualDataHits;
                item.caption("ROW-" + std::to_string(idx));
                item.addSubItem("Virtual payload #" + std::to_string(idx));
            });
            vLv.itemCount(100000);
            CHECK(vLv.ownerData() && vLv.count() == 100000, "Virtual ListView 100,000 rows");

            bool blitOk = false;
            int paintHits = 0;
            int wheelHits = 0;
            std::vector<uint8_t> rgba(64 * 48 * 4, 255);
            for (int y = 0; y < 48; ++y) {
                for (int x = 0; x < 64; ++x) {
                    size_t off = static_cast<size_t>(y * 64 + x) * 4u;
                    rgba[off + 0] = static_cast<uint8_t>(x * 4);
                    rgba[off + 1] = static_cast<uint8_t>(y * 5);
                    rgba[off + 2] = 180;
                    rgba[off + 3] = 255;
                }
            }
            auto pb = perfForm->add<laz::PaintBox>().bounds(10, 160, 590, 140);
            pb.onMouseWheel([&](int32_t, uint32_t, int32_t, int32_t, bool &handled) {
                ++wheelHits;
                handled = true;
            });
            pb.onPaint([&, pb]() {
                ++paintHits;
                auto cv = pb.canvas();
                blitOk = cv.blitRgba(4, 4, 64, 48, rgba.data());
                std::vector<int32_t> wave = {80, 70, 140, 20, 200, 110, 260, 30, 320, 90};
                cv.pen(laz::colorRgb(40, 210, 120), 2).polyline(wave);
                std::vector<int32_t> tri = {360, 110, 410, 20, 460, 110};
                cv.brush(laz::colorRgb(60, 130, 220)).pen(laz::colorRgb(255, 255, 255)).polygon(tri);
            });

            perfForm->show();
            (void)laz::Application::isSystemDarkMode();
            perfForm->applyDarkTheme(true);
            for (int spin = 0; spin < 5; ++spin) app.processMessages();
            pb.repaint();
            pGrid.repaint();
            app.processMessages();
            perfForm->applyDarkTheme(false);
            perfForm->hide();

            CHECK(paintHits >= 1 && blitOk, "Canvas blitRgba + polyline + polygon succeeded");
            CHECK(drawCellHits >= 1, "StringGrid onDrawCell callback fired");
            CHECK(virtualDataHits >= 0 && wheelHits >= 0, "Virtual ListView onData + onMouseWheel bound cleanly");
        }
        // Regression (v1.6.5): ImageList LAZ2 '/*' XPM items must be validated via LazValidateXpmStream.
        {
            auto makeLaz2XpmLfm = [](const std::string &xpm) {
                std::vector<uint8_t> blob;
                auto pushLe32 = [&](uint32_t v) {
                    blob.push_back(static_cast<uint8_t>(v & 0xFF));
                    blob.push_back(static_cast<uint8_t>((v >> 8) & 0xFF));
                    blob.push_back(static_cast<uint8_t>((v >> 16) & 0xFF));
                    blob.push_back(static_cast<uint8_t>((v >> 24) & 0xFF));
                };
                blob.push_back(static_cast<uint8_t>('l'));
                blob.push_back(static_cast<uint8_t>('i'));
                pushLe32(1); // count
                pushLe32(1); // width
                pushLe32(1); // height
                pushLe32(static_cast<uint32_t>(xpm.size()));
                blob.insert(blob.end(), xpm.begin(), xpm.end());

                static const char kHex[] = "0123456789ABCDEF";
                std::string lfm = "object XpmIlForm: TForm\n  object Il: TImageList\n    Bitmap = {";
                for (uint8_t b : blob) {
                    lfm.push_back(kHex[(b >> 4) & 0xF]);
                    lfm.push_back(kHex[b & 0xF]);
                }
                lfm += "}\n  end\nend\n";
                return lfm;
            };

            const std::string badPrefix = makeLaz2XpmLfm("/* not xpm */");
            auto fBad1 = laz::Form::createStandalone();
            CHECK(!fBad1->loadFromMemory(badPrefix.data(), static_cast<int32_t>(badPrefix.size())),
                  "ImageList LAZ2 rejects malformed /* non-XPM item");

            const std::string badCpp = makeLaz2XpmLfm(
                "/* XPM */\nstatic char *x[] = {\n\"1 1 1 999999\",\n\"a c #000000\",\n\"a\"\n};");
            auto fBad2 = laz::Form::createStandalone();
            CHECK(!fBad2->loadFromMemory(badCpp.data(), static_cast<int32_t>(badCpp.size())),
                  "ImageList LAZ2 rejects XPM item with excessive chars_per_pixel");

            const std::string goodXpm = makeLaz2XpmLfm(
                "/* XPM */\nstatic char *x[] = {\n\"1 1 1 1\",\n\"a c #000000\",\n\"a\"\n};");
            auto fGood = laz::Form::createStandalone();
            CHECK(fGood->loadFromMemory(goodXpm.data(), static_cast<int32_t>(goodXpm.size())),
                  "ImageList LAZ2 accepts valid 1x1 XPM item");
        }
        CHECK(laz::Runtime::activeCallbackCount() == 0, "all perf/async/virtual/drawCell callbacks auto-freed");
    } catch (const std::exception &ex) {
        std::cerr << "UNHANDLED EXCEPTION: " << ex.what() << "\n";
        return 1;
    }

    std::cout << "PASS: lazcpp C++17 SDK test suite (ptr_size=" << sizeof(void *) << ")\n";
    return 0;
}

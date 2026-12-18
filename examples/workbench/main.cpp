#include "lazcpp.hpp"
#include "lazcpp_inspect.hpp"

#include <atomic>
#include <chrono>
#include <cstdio>
#include <cstring>
#include <exception>
#include <string>
#include <thread>

namespace {

struct AppSettings {
    std::string host = "127.0.0.1";
    int32_t port = 8080;
    double intervalSec = 1.5;
    int32_t modeIndex = 0;
    bool autoReconnect = true;
};

bool showSettingsDialog(AppSettings &cfg) {
    auto dlg = laz::Form::createStandalone();
    dlg->caption("Settings").clientSize(420, 270).borderStyle("bsDialog").center();

    auto body = dlg->add<laz::Panel>().name("SettingsBody").align(LAZ_AL_CLIENT).bevelOuter("bvNone");
    laz::FormLayout fl(body, 20, 18, 110, 260, 26, 10);
    auto edHost = fl.addRow<laz::Edit>("Server Host:", cfg.host).name("edHost");
    auto spPort = fl.addRow<laz::SpinEdit>("Port:", cfg.port).range(1, 65535).name("spPort");
    auto spIntv = fl.addRow<laz::FloatSpinEdit>("Poll (sec):", cfg.intervalSec).range(0.1, 60.0).increment(0.5).name("spIntv");
    auto cbMode = fl.addRow<laz::ComboBox>("Mode:")
                      .style("csDropDownList")
                      .addItem("Standard").addItem("Low Latency").addItem("Diagnostic")
                      .itemIndex(cfg.modeIndex).name("cbMode");
    auto dpDate = fl.addRow<laz::DateTimePicker>("Schedule:").kind("dtkDate").name("dpDate");
    (void)dpDate;
    auto chkAuto = fl.addRow<laz::CheckBox>("Reconnect:", "Auto reconnect").checked(cfg.autoReconnect).name("chkAuto");

    auto footer = dlg->add<laz::Panel>().name("SettingsFooter").align(LAZ_AL_BOTTOM).height(48).bevelOuter("bvNone");
    laz::HBox btnRow(210, 10, 28, 10);
    auto btnOk = footer.add<laz::Button>("OK").defaultButton(true).modalResult(LAZ_MR_OK);
    auto btnCancel = footer.add<laz::Button>("Cancel").cancelButton(true).modalResult(LAZ_MR_CANCEL);
    btnRow.place(btnOk, 90);
    btnRow.place(btnCancel, 90);

    if (dlg->showModal() == LAZ_MR_OK) {
        cfg.host = edHost.text();
        cfg.port = spPort.value();
        cfg.intervalSec = spIntv.value();
        cfg.modeIndex = cbMode.itemIndex();
        cfg.autoReconnect = chkAuto.checked();
        return true;
    }
    return false;
}

} // namespace

int main(int argc, char **argv) {
    bool inspectMode = false;
    bool darkMode = false;
    std::string pngOut;
    for (int i = 1; i < argc; ++i) {
        if (std::strcmp(argv[i], "--inspect") == 0) {
            inspectMode = true;
            if (i + 1 < argc && argv[i + 1][0] != '-') pngOut = argv[++i];
        } else if (std::strcmp(argv[i], "--dark") == 0) {
            darkMode = true;
        }
    }

    try {
        laz::Runtime runtime;
        runtime.setExceptionHandler([](const std::exception &ex) {
            std::fprintf(stderr, "[lazcpp callback exception] %s\n", ex.what());
        });

        auto app = laz::Application::instance();
        app.title("lazcpp C++17 Workbench").initialize();

        AppSettings settings;
        auto form = app.createForm();
        form.name("WorkbenchForm")
            .caption("lazcpp C++17 Workbench (RTTI + Adaptive 3-Pane)")
            .clientSize(960, 600)
            .center()
            .doubleBuffered(true);

        auto status = form.add<laz::StatusBar>().name("StatusBar");
        status.addPanel("Ready", 240);
        status.addPanel("lazcpp ABI v1", 220);
        status.addPanel("127.0.0.1:8080", 220);

        auto toolbar = form.add<laz::ToolBar>()
                           .name("MainToolBar")
                           .align(LAZ_AL_TOP)
                           .height(34)
                           .showCaptions(true)
                           .flat(true)
                           .buttonSize(88, 28);

        auto navTree = form.add<laz::TreeView>().name("NavTree").align(LAZ_AL_LEFT).width(210).margin(6, 6, 0, 6);
        auto rootDev = navTree.addRoot("Devices");
        navTree.addChild(rootDev, "PLC-01 (Online)");
        navTree.addChild(rootDev, "Sensor-02 (Online)");
        auto rootDiag = navTree.addRoot("Diagnostics");
        navTree.addChild(rootDiag, "Telemetry");
        navTree.addChild(rootDiag, "Events");
        navTree.fullExpand();

        form.add<laz::Splitter>(LAZ_AL_LEFT).name("LeftSplitter").left(220).width(5);

        auto workspace = form.add<laz::Panel>().name("WorkspacePanel").align(LAZ_AL_CLIENT).bevelOuter("bvNone").margin(0, 6, 6, 6);
        auto logMemo = workspace.add<laz::Memo>()
                           .name("LogMemo")
                           .align(LAZ_AL_BOTTOM)
                           .height(120)
                           .readOnly(true)
                           .scrollBars("ssAutoVertical")
                           .clear();
        logMemo.append("[INFO] lazcpp C++17 RTTI workbench initialized.");

        workspace.add<laz::Splitter>(LAZ_AL_BOTTOM).name("LogSplitter").height(5);

        auto pages = workspace.add<laz::PageControl>().name("MainPages").align(LAZ_AL_CLIENT);

        auto tabGrid = pages.addTab("Data Grid").name("TabGrid");
        auto grid = tabGrid.add<laz::StringGrid>(4, 6).name("MetricsGrid").align(LAZ_AL_CLIENT).margin(6).fixedCols(0).fixedRows(1);
        grid.cell(0, 0, "Channel").cell(1, 0, "Value").cell(2, 0, "Unit").cell(3, 0, "Status");
        grid.cell(0, 1, "CH-01").cell(1, 1, "24.6").cell(2, 1, "V").cell(3, 1, "OK");
        grid.cell(0, 2, "CH-02").cell(1, 2, "1.82").cell(2, 2, "A").cell(3, 2, "OK");
        grid.cell(0, 3, "CH-03").cell(1, 3, "41.2").cell(2, 3, "C").cell(3, 3, "OK");
        grid.colWidth(0, 120).colWidth(1, 100).colWidth(2, 80).colWidth(3, 120);

        auto tabList = pages.addTab("Event List").name("TabList");
        auto lv = tabList.add<laz::ListView>().name("EventList").align(LAZ_AL_CLIENT).margin(6).viewStyle("vsReport").rowSelect(true).gridLines(true);
        lv.addColumn("Time", 120);
        lv.addColumn("Source", 140);
        lv.addColumn("Message", 340);
        lv.addItem("14:00:01", {"Core", "lazcpp ABI v1 handshake succeeded"});
        lv.addItem("14:00:02", {"PLC-01", "Polling loop active"});

        auto tabProps = pages.addTab("Properties").name("TabProps");
        auto props = tabProps.add<laz::ValueListEditor>().name("PropertyGrid").align(LAZ_AL_CLIENT).margin(6);
        props.setValue("Host", settings.host).setValue("Port", std::to_string(settings.port)).setValue("Protocol", "Modbus-TCP").colWidth(0, 160);

        auto tabPlot = pages.addTab("Signal Plot").name("TabPlot");
        auto plot = tabPlot.add<laz::PaintBox>().name("SignalPlot").align(LAZ_AL_CLIENT).margin(6);
        plot.onPaint([plot]() {
            auto cv = plot.canvas();
            int32_t w = plot.width(), h = plot.height();
            cv.brush(laz::colorRgb(24, 28, 36)).pen(laz::colorRgb(70, 80, 96)).rectangle(0, 0, w, h);
            cv.pen(laz::colorRgb(64, 210, 140), 2).moveTo(16, h / 2);
            for (int32_t x = 16; x < w - 16; x += 24) {
                cv.lineTo(x, (h / 2) + ((x / 24) % 2 == 0 ? -36 : 36));
            }
            cv.font("Segoe UI", 10, laz::kColorWhite, true).textOut(16, 12, "PaintBox + laz::Canvas");
        });

        auto mainMenu = laz::MainMenu::create(form.raw());
        auto mFile = mainMenu.addTopMenu("&File");
        auto openSettings = [&]() {
            if (showSettingsDialog(settings)) {
                props.setValue("Host", settings.host).setValue("Port", std::to_string(settings.port));
                logMemo.append("[CFG] Updated -> " + settings.host + ":" + std::to_string(settings.port));
            }
        };
        mFile.addSubItem("&Settings...", openSettings).shortCut("Ctrl+,");
        mFile.addSubItem("E&xit", [&]() { app.terminate(); }).shortCut("Alt+F4");
        form.menu(mainMenu.raw());

        std::atomic<bool> busy{false};
        auto startWorker = [&]() {
            if (busy.exchange(true)) return;
            logMemo.append("[TASK] Starting background scan...");
            std::thread([&, logMemo]() mutable {
                for (int step = 1; step <= 3; ++step) {
                    std::this_thread::sleep_for(std::chrono::milliseconds(100));
                    laz::Runtime::runOnUI([&, step]() {
                        logMemo.append("[TASK] Step " + std::to_string(step) + "/3 done on UI thread.");
                    });
                }
                busy.store(false);
            }).detach();
        };

        toolbar.addButton("Run Task", startWorker);
        toolbar.addSeparator();
        toolbar.addButton("Settings", openSettings);
        toolbar.addButton("Clear Log", [&]() { logMemo.clear(); });
        bool isDark = darkMode || laz::Application::isSystemDarkMode();
        if (darkMode) form.applyDarkTheme(true);
        toolbar.addButton("Dark Mode", [&, form]() mutable {
            isDark = !isDark;
            form.applyDarkTheme(isDark);
        });

        navTree.onChange([&](LazHandle, laz::TreeNode node) {
            if (node) logMemo.append("[NAV] Selected: " + node.text());
        });

        if (inspectMode) {
#ifndef _WIN32
            form.setStr("Position", "poDesigned").left(40).top(40);
#endif
            form.show();
            app.processMessages();
            auto rep = laz::inspect::checkLayout(form);
            std::printf("%s", rep.toText().c_str());
            std::fflush(stdout);
            if (!pngOut.empty()) {
                if (!laz::inspect::capturePng(form, pngOut)) {
                    std::fprintf(stderr, "FAIL: capturePng -> %s\n", pngOut.c_str());
                    return 2;
                }
                std::printf("CAPTURED: %s\n", pngOut.c_str());
                std::fflush(stdout);
            }
            form.hide();
            return rep.ok() ? 0 : 1;
        }

        app.run();
        return 0;
    } catch (const std::exception &ex) {
        std::fprintf(stderr, "FAIL: %s\n", ex.what());
        return 1;
    }
}

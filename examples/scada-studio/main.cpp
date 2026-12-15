#include "lazcpp.hpp"
#include "lazcpp_inspect.hpp"

#include <cmath>
#include <cstdio>
#include <cstring>
#include <exception>
#include <filesystem>
#include <string>

namespace {

std::string defaultLfmPath(const char *argv0) {
    namespace fs = std::filesystem;
    if (argv0 && *argv0) {
        fs::path beside = fs::path(argv0).parent_path() / "ScadaStudio.lfm";
        if (fs::exists(beside)) return beside.string();
    }
    if (fs::exists("ScadaStudio.lfm")) return "ScadaStudio.lfm";
    if (fs::exists("forms/ScadaStudio.lfm")) return "forms/ScadaStudio.lfm";
    return "ScadaStudio.lfm";
}

void bindScadaBusinessLogic(laz::Form &form, laz::Application &app) {
    auto logMemo = form.find<laz::Memo>("EventLogMemo");
    if (logMemo) {
        logMemo.clear()
               .append("[INFO] Loaded pure text ScadaStudio.lfm natively via lazcpp runtime.")
               .append("[INFO] PLC-LINE-01 online @ 192.168.10.21:502 (Modbus-TCP, RTT 1.4ms).")
               .append("[WARN] ALM-2041: Coolant return temp approached 65.0 C soft threshold.");
    }

    auto deviceTree = form.find<laz::TreeView>("DeviceTree");
    if (deviceTree) {
        auto site = deviceTree.addRoot("Plant-North (Online)");
        auto line1 = deviceTree.addChild(site, "PLC-LINE-01 [Active]");
        deviceTree.addChild(line1, "TT-101 Reactor Temp");
        deviceTree.addChild(line1, "PT-102 Line Pressure");
        deviceTree.addChild(line1, "FT-103 Coolant Flow");
        auto line2 = deviceTree.addChild(site, "PLC-LINE-02 [Standby]");
        deviceTree.addChild(line2, "VFD-201 Main Pump");
        deviceTree.addChild(line2, "RLY-204 Safety Trip");
        auto gw = deviceTree.addRoot("Edge Gateways");
        deviceTree.addChild(gw, "GW-Modbus-01 (1 Gbps)");
        deviceTree.addChild(gw, "GW-OPCUA-02 (TLS)");
        deviceTree.fullExpand();

        deviceTree.onChange([&, logMemo](LazHandle, laz::TreeNode node) mutable {
            if (node && logMemo) logMemo.append("[NAV] Selected node: " + node.text());
        });
    }

    auto grid = form.find<laz::StringGrid>("TelemetryGrid");
    if (grid) {
        grid.cell(0, 0, "Tag").cell(1, 0, "Description").cell(2, 0, "Value")
            .cell(3, 0, "Unit").cell(4, 0, "Setpoint").cell(5, 0, "State");
        const char *rows[][6] = {
            {"TT-101", "Reactor Core Temp", "64.8", "C", "65.0", "OK"},
            {"PT-102", "Main Line Pressure", "3.42", "MPa", "3.50", "OK"},
            {"FT-103", "Coolant Flow Rate", "128.4", "L/m", "125.0", "OK"},
            {"PW-104", "Active Power Draw", "42.6", "kW", "45.0", "OK"},
            {"VB-105", "Pump Shaft Vibration", "2.18", "mm/s", "2.50", "WARN"},
            {"LV-106", "Buffer Tank Level", "76.5", "%", "75.0", "OK"},
            {"PH-107", "Coolant Conductivity", "14.2", "uS", "15.0", "OK"},
            {"IO-108", "Safety Relay Bus", "24.1", "VDC", "24.0", "OK"},
        };
        for (int r = 0; r < 8; ++r) {
            for (int c = 0; c < 6; ++c) grid.cell(c, r + 1, rows[r][c]);
        }
        grid.colWidth(0, 82).colWidth(1, 178).colWidth(2, 84)
            .colWidth(3, 66).colWidth(4, 86).colWidth(5, 76);
    }

    auto wave = form.find<laz::PaintBox>("WavePaintBox");
    if (wave) {
        wave.onPaint([wave]() {
            auto cv = wave.canvas();
            int32_t w = wave.width(), h = wave.height();
            if (w <= 4 || h <= 4) return;
            cv.brush(laz::colorRgb(18, 24, 34)).pen(laz::colorRgb(46, 58, 76), 1).rectangle(0, 0, w, h);
            for (int32_t gx = 40; gx < w; gx += 60) cv.moveTo(gx, 0).lineTo(gx, h);
            for (int32_t gy = 30; gy < h; gy += 30) cv.moveTo(0, gy).lineTo(w, gy);

            int32_t mid = h / 2;
            std::vector<int32_t> ch1, ch2;
            ch1.reserve(static_cast<size_t>(w / 3) * 2u);
            ch2.reserve(static_cast<size_t>(w / 3) * 2u);
            for (int32_t x = 8; x < w - 8; x += 6) {
                double t1 = static_cast<double>(x) * 0.045;
                int32_t y1 = mid - static_cast<int32_t>(std::sin(t1) * (h * 0.28) + std::cos(t1 * 2.3) * 8.0);
                ch1.push_back(x); ch1.push_back(y1);
                double t2 = static_cast<double>(x) * 0.032 + 1.2;
                int32_t y2 = mid + static_cast<int32_t>(std::cos(t2) * (h * 0.20));
                ch2.push_back(x); ch2.push_back(y2);
            }
            cv.pen(laz::colorRgb(56, 224, 152), 2).polyline(ch1);
            cv.pen(laz::colorRgb(245, 180, 65), 2).polyline(ch2);
            cv.font("Segoe UI", 9, laz::kColorWhite, false)
              .textOut(12, 8, "Oscilloscope | CH1: Reactor Temp (64.8 C) | CH2: Line Pressure (3.42 MPa)");
        });
    }

    auto alarmList = form.find<laz::ListView>("AlarmList");
    auto alarmDetail = form.find<laz::Memo>("AlarmDetailMemo");
    if (alarmList) {
        alarmList.addColumn("Time", 88);
        alarmList.addColumn("Severity", 76);
        alarmList.addColumn("Code", 82);
        alarmList.addColumn("Message", 220);
        alarmList.addItem("15:10:04", {"WARNING", "ALM-2041", "Coolant return temp near 65.0 C"});
        alarmList.addItem("15:08:19", {"CRITICAL", "ALM-3012", "Pump P-01 vibration spike 2.41 mm/s"});
        alarmList.addItem("14:55:40", {"NOTICE", "EVT-1008", "Redundant bus failover check passed"});
    }
    if (alarmDetail) {
        alarmDetail.clear()
                   .append("Alarm Code: ALM-2041")
                   .append("Source Tag: TT-101")
                   .append("Threshold: 65.0 C (Current: 64.8 C)")
                   .append("Recommended Action: Verify Cooling Pump P-01 flow setpoint.");
    }

    auto propEditor = form.find<laz::ValueListEditor>("PropEditor");
    if (propEditor) {
        propEditor.setValue("Cluster.Name", "PLC-Cluster-A")
                  .setValue("Cluster.Endpoint", "192.168.10.21:502")
                  .setValue("Telemetry.RateMs", "250")
                  .setValue("Security.MutualTLS", "Enabled")
                  .setValue("Storage.RingBufferKB", "4096")
                  .setValue("Firmware.Protocol", "Modbus-TCP v1.1b");
    }

    auto consoleOut = form.find<laz::Memo>("ConsoleOutputMemo");
    auto consoleCmd = form.find<laz::Edit>("EdConsoleCmd");
    if (consoleOut) {
        consoleOut.clear()
                  .append("SCADA Diagnostic Shell (lazcpp ABI v1)")
                  .append("Type 'status', 'ping', or 'help' and click Send.");
    }
    if (auto btnSend = form.find<laz::Button>("BtnConsoleSend")) {
        btnSend.onClick([consoleCmd, consoleOut]() mutable {
            if (!consoleCmd || !consoleOut) return;
            std::string cmd = consoleCmd.text();
            if (cmd.empty()) return;
            consoleOut.append("scada> " + cmd);
            if (cmd == "status") consoleOut.append("  OK: 2 PLCs online, 8/8 tags healthy, RTT 1.4ms");
            else if (cmd == "ping") consoleOut.append("  PONG from 192.168.10.21 (1.3ms)");
            else consoleOut.append("  Available commands: status, ping, help");
            consoleCmd.clear();
        });
    }
    if (auto btnClearConsole = form.find<laz::Button>("BtnConsoleClear")) {
        btnClearConsole.onClick([consoleOut]() mutable { if (consoleOut) consoleOut.clear(); });
    }
    if (auto btnClearLog = form.find<laz::Button>("BtnClearLog")) {
        btnClearLog.onClick([logMemo]() mutable { if (logMemo) logMemo.clear(); });
    }

    auto tbTrim = form.find<laz::TrackBar>("TbPowerTrim");
    auto lblTrim = form.find<laz::Label>("LblPowerTrim");
    if (tbTrim && lblTrim) {
        tbTrim.onChange([tbTrim, lblTrim]() mutable {
            lblTrim.caption("Output Power Trim: " + std::to_string(tbTrim.position()) + "%");
        });
    }

    auto tabs = form.find<laz::PageControl>("MainTabs");
    if (tabs) {
        auto bindTab = [&](const char *nm, int32_t idx) {
            if (auto mi = form.find<laz::MenuItem>(nm)) {
                mi.onClick([tabs, idx]() mutable { tabs.activePageIndex(idx); });
            }
        };
        bindTab("MenuTabOverview", 0);
        bindTab("MenuTabConfig", 1);
        bindTab("MenuTabAlarms", 2);
        bindTab("MenuTabRegistry", 3);
        bindTab("MenuTabConsole", 4);
    }
    if (auto miExit = form.find<laz::MenuItem>("MenuExit")) {
        miExit.onClick([&app]() { app.terminate(); });
    }
}

} // namespace

int main(int argc, char **argv) {
    std::string lfmPath;
    bool inspectMode = false;
    std::string outDir;

    for (int i = 1; i < argc; ++i) {
        if (std::strcmp(argv[i], "--lfm") == 0 && i + 1 < argc) {
            lfmPath = argv[++i];
        } else if (std::strcmp(argv[i], "--inspect") == 0) {
            inspectMode = true;
            if (i + 1 < argc && argv[i + 1][0] != '-') outDir = argv[++i];
        }
    }
    if (lfmPath.empty()) lfmPath = defaultLfmPath(argc > 0 ? argv[0] : nullptr);

    try {
        laz::Runtime runtime;
        runtime.setExceptionHandler([](const std::exception &ex) {
            std::fprintf(stderr, "[lazcpp callback exception] %s\n", ex.what());
        });

        auto app = laz::Application::instance();
        app.title("lazcpp SCADA Studio").initialize();

        auto form = app.createForm();
        if (!form.loadFromFile(lfmPath)) {
            std::fprintf(stderr, "FAIL: loadFromFile(%s) error %d: %s\n",
                         lfmPath.c_str(), runtime.lastErrorCode(), runtime.lastErrorMessage().c_str());
            return 2;
        }

        bindScadaBusinessLogic(form, app);

        if (inspectMode) {
            namespace fs = std::filesystem;
            if (!outDir.empty()) fs::create_directories(outDir);

#ifndef _WIN32
            form.setStr("Position", "poDesigned").left(40).top(40);
#endif
            form.show();
            app.processMessages();

            auto comps = laz::inspect::listComponents(form);
            std::printf("%s", laz::inspect::formatComponents(comps).c_str());

            bool allOk = true;
            auto pages = form.find<laz::PageControl>("MainTabs");
            if (pages && pages.pageCount() > 0) {
                int32_t tabCount = pages.pageCount();
                for (int32_t i = 0; i < tabCount; ++i) {
                    pages.activePageIndex(i);
                    app.processMessages();
                    auto rep = laz::inspect::checkLayout(form);
                    std::printf("=== Tab %d ===\n%s", i, rep.toText().c_str());
                    if (!rep.ok()) allOk = false;
                    if (!outDir.empty()) {
                        std::string png = (fs::path(outDir) / ("tab" + std::to_string(i) + ".png")).string();
                        if (!laz::inspect::capturePng(form, png)) {
                            std::fprintf(stderr, "FAIL: capturePng -> %s\n", png.c_str());
                            allOk = false;
                        } else {
                            std::printf("CAPTURED: %s\n", png.c_str());
                        }
                    }
                }
                pages.activePageIndex(0);
                app.processMessages();
            } else {
                auto rep = laz::inspect::checkLayout(form);
                std::printf("%s", rep.toText().c_str());
                if (!rep.ok()) allOk = false;
                if (!outDir.empty()) {
                    std::string png = (fs::path(outDir) / "preview.png").string();
                    if (!laz::inspect::capturePng(form, png)) allOk = false;
                    else std::printf("CAPTURED: %s\n", png.c_str());
                }
            }

            form.hide();
            return allOk ? 0 : 1;
        }

        app.run();
        return 0;
    } catch (const std::exception &ex) {
        std::fprintf(stderr, "FAIL: %s\n", ex.what());
        return 1;
    }
}

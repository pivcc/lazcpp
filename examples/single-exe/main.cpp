#include "lazcpp.hpp"
#include "lazcpp_inspect.hpp"

#include <atomic>
#include <chrono>
#include <cmath>
#include <iostream>
#include <string>
#include <thread>
#include <vector>

int main(int argc, char **argv) {
    bool inspectMode = false;
    std::string inspectPng;
    bool startDark = false;
    for (int i = 1; i < argc; ++i) {
        std::string arg = argv[i];
        if (arg == "--inspect") {
            inspectMode = true;
            if (i + 1 < argc && argv[i + 1][0] != '-') {
                inspectPng = argv[++i];
            }
        } else if (arg == "--dark") {
            startDark = true;
        }
    }

    try {
        // With lazcpp::sdk_embedded, Runtime() automatically unpacks & verifies the
        // embedded runtime (Windows atomic cache; Linux memfd_create pure-memory first).
        // Zero external lazcpp.dll / liblazcpp.so needed beside this executable!
        laz::Runtime rt;
        auto app = laz::Application::instance();
        app.title("lazcpp Single-File Portable App").initialize();

        auto form = app.createForm();
        form.name("SingleExeForm")
            .caption("lazcpp Single-File Portable App (sdk_embedded)")
            .clientSize(760, 500)
            .center();

        // Top action toolbar
        auto topBar = form.add<laz::Panel>();
        topBar.name("TopBar").caption("").align(LAZ_AL_TOP).height(46).bevelOuter("bvNone");

        auto btnRun = topBar.add<laz::Button>("Run Async Job");
        btnRun.name("BtnRun").bounds(12, 8, 132, 30);

        auto btnTheme = topBar.add<laz::Button>("Toggle Dark");
        btnTheme.name("BtnTheme").bounds(154, 8, 120, 30);

        auto lblMode = topBar.add<laz::Label>(
#ifdef _WIN32
            "Mode: sdk_embedded (Windows Single-EXE)"
#elif defined(__APPLE__)
            "Mode: sdk_embedded (macOS Single-Binary / Cocoa)"
#else
            "Mode: sdk_embedded (Linux Single-Binary / memfd)"
#endif
        );
        lblMode.name("LblMode").bounds(290, 14, 450, 20);

        // Status bar at bottom
        auto statusBar = form.add<laz::StatusBar>();
        statusBar.name("StatusBar").align(LAZ_AL_BOTTOM);
        statusBar.addPanel("Single-Binary Ready", 190);
        statusBar.addPanel(rt.versionString() + " | ABI v" + std::to_string(rt.abiVersion()), 240);
        statusBar.addPanel("Zero external DLL/SO/DYLIB", 210);

        // Main content host
        auto body = form.add<laz::Panel>();
        body.name("BodyPanel").caption("").align(LAZ_AL_CLIENT).bevelOuter("bvNone").margin(10, 4, 10, 8);

        // Upper section: runtime summary grid + live waveform PaintBox
        auto upper = body.add<laz::Panel>();
        upper.name("UpperPanel").caption("").align(LAZ_AL_TOP).height(250).bevelOuter("bvNone");

        auto grid = upper.add<laz::StringGrid>(2, 6);
        grid.name("InfoGrid").align(LAZ_AL_LEFT).width(340).margin(0, 0, 10, 0);
        grid.colWidth(0, 130).colWidth(1, 195);
        grid.cell(0, 0, "Property").cell(1, 0, "Value");
        grid.cell(0, 1, "Link Mode").cell(1, 1, "lazcpp::sdk_embedded");
        grid.cell(0, 2, "Runtime").cell(1, 2, rt.versionString());
        grid.cell(0, 3, "ABI Version").cell(1, 3, std::to_string(rt.abiVersion()));
        grid.cell(0, 4, "Payload Check").cell(1, 4, "CRC32 + SHA-256 Verified");
        grid.cell(0, 5, "Thread Safety").cell(1, 5, "AliveToken + postToUI");

        auto plotBox = upper.add<laz::Panel>();
        plotBox.name("PlotPanel").caption("").align(LAZ_AL_CLIENT).bevelOuter("bvNone");

        auto lblPlot = plotBox.add<laz::Label>("Embedded 2D Canvas Signal");
        lblPlot.name("LblPlot").align(LAZ_AL_TOP).height(22).fontBold(true);

        auto paintBox = plotBox.add<laz::PaintBox>();
        paintBox.name("SignalPlot").align(LAZ_AL_CLIENT).margin(0, 4, 0, 0);

        double phase = 0.0;
        paintBox.onPaint([&]() {
            int32_t w = paintBox.width();
            int32_t h = paintBox.height();
            if (w <= 4 || h <= 4) return;
            auto cv = paintBox.canvas();
            cv.brush(laz::colorRgb(18, 24, 34)).pen(laz::colorRgb(52, 64, 82), 1)
              .rectangle(0, 0, w, h);

            std::vector<int32_t> pts;
            const int N = 160;
            pts.reserve(static_cast<size_t>(N) * 2);
            for (int i = 0; i < N; ++i) {
                int32_t x = (i * (w - 16)) / (N - 1) + 8;
                double t = static_cast<double>(i) * 0.14 + phase;
                int32_t y = static_cast<int32_t>(h * 0.5 - std::sin(t) * (h * 0.34));
                pts.push_back(x);
                pts.push_back(y);
            }
            cv.pen(laz::colorRgb(56, 214, 152), 2).polyline(pts);
            cv.font("Segoe UI", 9, laz::colorRgb(210, 224, 240), false)
              .textOut(10, 8, "Single-File Canvas Polyline");
        });

        // Progress bar + log memo at bottom (top=260 places ProgPanel cleanly below UpperPanel)
        auto progPanel = body.add<laz::Panel>();
        progPanel.name("ProgPanel").caption("").top(260).align(LAZ_AL_TOP).height(34).bevelOuter("bvNone").margin(0, 8, 0, 6);

        auto lblProg = progPanel.add<laz::Label>("Worker Progress:");
        lblProg.name("LblProg").bounds(2, 7, 118, 20);

        auto progBar = progPanel.add<laz::ProgressBar>();
        progBar.name("ProgBar").bounds(126, 6, 600, 22).range(0, 100).position(66).position(65);

        auto logMemo = body.add<laz::Memo>();
        logMemo.name("LogMemo").clear().align(LAZ_AL_CLIENT).readOnly(true).scrollBars("ssAutoVertical");
        logMemo.append("[INFO] Booted standalone executable via lazcpp::sdk_embedded (zero DLL/SO beside binary).");
        logMemo.append("[INFO] Click 'Run Async Job' to stream background worker updates via AliveToken + postToUI.");

        // Background worker demo using AliveToken to prevent dangling handles on window close
        auto formToken = form.aliveToken();
        std::atomic<bool> jobRunning{false};
        btnRun.onClick([&]() {
            if (jobRunning.exchange(true)) return;
            logMemo.append("[JOB] Started background std::thread worker...");
            std::thread([&, formToken]() {
                for (int step = 1; step <= 10; ++step) {
                    std::this_thread::sleep_for(std::chrono::milliseconds(60));
                    if (!formToken.alive()) break;
                    int pct = step * 10;
                    laz::Runtime::postToUI(formToken, [&, pct]() {
                        progBar.position(pct);
                        phase += 0.35;
                        paintBox.invalidate();
                        if (pct == 100) {
                            logMemo.append("[JOB] Completed 100% safely on UI thread.");
                            jobRunning.store(false);
                        }
                    });
                }
                if (!formToken.alive()) jobRunning.store(false);
            }).detach();
        });

        bool darkOn = startDark || laz::Application::isSystemDarkMode();
        if (darkOn) form.applyDarkTheme(true);
        btnTheme.onClick([&]() {
            darkOn = !darkOn;
            form.applyDarkTheme(darkOn);
            logMemo.append(darkOn ? "[UI] Switched to dark theme." : "[UI] Switched to light theme.");
        });

        if (inspectMode) {
#ifndef _WIN32
            form.setStr("Position", "poDesigned").left(40).top(40);
#endif
            form.show();
            for (int i = 0; i < 6; ++i) app.processMessages();
            auto rep = laz::inspect::checkLayout(form);
            std::cout << rep.toText();
            if (!inspectPng.empty()) {
                bool ok = laz::inspect::capturePng(form, inspectPng);
                if (!ok) {
                    std::cerr << "FAIL: capturePng failed -> " << inspectPng << "\n";
                    return 2;
                }
                std::cout << "CAPTURED: " << inspectPng << "\n";
            }
            form.hide();
            return rep.ok() ? 0 : 1;
        }

        app.run();
        return 0;
    } catch (const std::exception &ex) {
        std::cerr << "FATAL: " << ex.what() << "\n";
        return 1;
    }
}

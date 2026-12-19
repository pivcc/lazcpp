#include "lazcpp.hpp"

#include <atomic>
#include <chrono>
#include <cmath>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <iostream>
#include <stdexcept>
#include <string>
#include <thread>
#include <vector>

#ifdef _WIN32
#include <windows.h>
#include <psapi.h>
#elif defined(__APPLE__)
#include <dirent.h>
#include <mach/mach.h>
#include <unistd.h>
#else
#include <dirent.h>
#include <fstream>
#include <unistd.h>
#endif

static int g_pass = 0;
static int g_fail = 0;

static void check(bool cond, const char *what) {
    if (cond) {
        ++g_pass;
    } else {
        ++g_fail;
        std::cerr << "[FAIL] " << what << "\n";
    }
}

struct ProcMetrics {
    double rssMB = 0.0;
    long gdiObjs = -1;
    long userObjs = -1;
    long openFds = -1;
};

static ProcMetrics sampleMetrics() {
    ProcMetrics m;
#ifdef _WIN32
    HANDLE proc = GetCurrentProcess();
    m.gdiObjs = static_cast<long>(GetGuiResources(proc, GR_GDIOBJECTS));
    m.userObjs = static_cast<long>(GetGuiResources(proc, GR_USEROBJECTS));
    PROCESS_MEMORY_COUNTERS pmc{};
    if (GetProcessMemoryInfo(proc, &pmc, sizeof(pmc))) {
        m.rssMB = static_cast<double>(pmc.WorkingSetSize) / (1024.0 * 1024.0);
    }
#elif defined(__APPLE__)
    mach_task_basic_info_data_t info{};
    mach_msg_type_number_t count = MACH_TASK_BASIC_INFO_COUNT;
    if (task_info(mach_task_self(), MACH_TASK_BASIC_INFO,
                  reinterpret_cast<task_info_t>(&info), &count) == KERN_SUCCESS) {
        m.rssMB = static_cast<double>(info.resident_size) / (1024.0 * 1024.0);
    }
    if (DIR *d = opendir("/dev/fd")) {
        long cnt = 0;
        while (struct dirent *e = readdir(d)) {
            if (e->d_name[0] != '.') ++cnt;
        }
        closedir(d);
        m.openFds = cnt;
    }
#else
    long pages = 0, rssPages = 0;
    {
        std::ifstream f("/proc/self/statm");
        if (f >> pages >> rssPages) {
            long pageSize = sysconf(_SC_PAGESIZE);
            m.rssMB = (static_cast<double>(rssPages) * static_cast<double>(pageSize)) / (1024.0 * 1024.0);
        }
    }
    if (DIR *d = opendir("/proc/self/fd")) {
        long cnt = 0;
        while (struct dirent *e = readdir(d)) {
            if (e->d_name[0] != '.') ++cnt;
        }
        closedir(d);
        m.openFds = cnt;
    }
#endif
    return m;
}

static const char *kSoakLfm = R"(object SoakForm: TForm
  Left = 40
  Top = 40
  Width = 420
  Height = 280
  Caption = 'Soak Cycle Form'
  object PnlTop: TPanel
    Align = alTop
    Height = 44
    BevelOuter = bvNone
    object LblTitle: TLabel
      Left = 8
      Top = 12
      Caption = 'Soak Test'
    end
    object EdtInput: TEdit
      Left = 96
      Top = 8
      Width = 180
      Text = 'hello-soak'
    end
    object BtnAction: TButton
      Left = 288
      Top = 7
      Width = 100
      Height = 28
      Caption = 'Trigger'
    end
  end
  object ChkFlag: TCheckBox
    Left = 12
    Top = 52
    Caption = 'Enabled'
    Checked = True
  end
  object CbMode: TComboBox
    Left = 160
    Top = 50
    Width = 140
    Height = 24
    Style = csDropDownList
    Items.Strings = (
      'Auto'
      'Manual'
    )
    ItemIndex = 0
  end
  object MemLog: TMemo
    Left = 12
    Top = 80
    Width = 396
    Height = 90
  end
  object GrdData: TStringGrid
    Left = 12
    Top = 178
    Width = 396
    Height = 90
    ColCount = 4
    RowCount = 5
  end
end
)";

int main(int argc, char **argv) {
    try {
#ifdef LAZCPP_USE_IMPORT_LIB
        (void)argc; (void)argv;
        laz::Runtime rt;
#else
        const char *libPath = (argc > 1 && argv[1][0]) ? argv[1] : nullptr;
        laz::Runtime rt(libPath);
#endif
        std::cout << "=== lazcpp Production Stress & Soak Suite ===\n";
        std::cout << "Runtime: " << rt.versionString()
                  << " | ABI=" << rt.abiVersion() << "\n";

        auto app = laz::Application::instance().initialize();
        app.title("lazcpp Stress Suite");
        auto mainForm = app.createForm();
        mainForm.caption("Stress Host").clientSize(480, 320);

        const auto uiThreadId = std::this_thread::get_id();

        // --------------------------------------------------------------------
        // Suite 1: Re-entrant Callback UAF & Exception Barrier Stress
        // --------------------------------------------------------------------
        {
            std::cout << "[Suite 1] Re-entrant callback self-rebind / self-unbind / exception barrier...\n";
            auto btn = mainForm.add<laz::Button>("Reentrant");
            btn.bounds(10, 10, 140, 32);

            int rebindSteps = 0;
            bool payloadIntact = true;
            std::function<void()> attachNext;
            attachNext = [&]() {
                std::string capturedPayload(256, 'A' + static_cast<char>(rebindSteps % 26));
                btn.onClick([&, capturedPayload]() mutable {
                    ++rebindSteps;
                    if (rebindSteps < 200) {
                        attachNext(); // Destroys old Pascal slot & drops C++ CallbackBox ref while inside invoke!
                    } else {
                        btn.clearEvent("OnClick"); // Self-unbind mid-callback!
                    }
                    // Must still be valid memory because CallbackBox::Guard holds ref until invoke returns
                    for (char c : capturedPayload) {
                        if (c < 'A' || c > 'Z') { payloadIntact = false; break; }
                    }
                });
            };
            attachNext();
            for (int i = 0; i < 205; ++i) {
                btn.click();
            }
            app.processMessages();
            check(rebindSteps == 200, "re-entrant self-rebind executed exactly 200 times then self-unbound");
            check(payloadIntact, "captured C++ lambda payload remained valid after mid-callback rebind/unbind (no UAF)");

            // Exception barrier: both std::exception and unknown exception must not cross Pascal FFI
            int caughtStd = 0;
            int caughtUnknown = 0;
            laz::Runtime::setExceptionHandler([&](const std::exception &ex) {
                std::string msg = ex.what();
                if (msg.find("intentional-std-boom") != std::string::npos) ++caughtStd;
                else if (msg.find("unknown C++ exception") != std::string::npos) ++caughtUnknown;
            });
            btn.onClick([]() { throw std::runtime_error("intentional-std-boom"); });
            btn.click();
            btn.onClick([]() { throw 42; });
            btn.click();
            laz::Runtime::setExceptionHandler(nullptr);
            check(caughtStd == 1, "std::exception caught cleanly across Pascal FFI boundary");
            check(caughtUnknown == 1, "non-std::exception caught cleanly across Pascal FFI boundary");

            // Destroy sibling AND self-owning form inside callback (must not UAF TLazEventSlot or CallbackBox)
            auto tempForm = laz::Form::createStandalone();
            auto tempBtn = tempForm->add<laz::Button>("KillSelf");
            auto victimLbl = tempForm->add<laz::Label>("Victim");
            auto victimTok = victimLbl.aliveToken();
            auto formTok = tempForm->aliveToken();
            bool selfDestroyedOk = false;
            std::string keepAliveStr(128, 'Z');
            tempBtn.onClick([&, keepAliveStr]() {
                LAZ_INVOKE(laz_free, victimLbl.raw());
                bool vicDead = !victimTok.alive();
                tempForm.reset(); // Destroys the form & button & TLazEventSlot while inside its own OnClick!
                selfDestroyedOk = vicDead && !formTok.alive() && (keepAliveStr.size() == 128 && keepAliveStr[0] == 'Z');
            });
            check(victimTok.alive() && formTok.alive(), "AliveTokens initially true before destroy");
            tempBtn.click();
            check(selfDestroyedOk && !victimTok.alive() && !formTok.alive(),
                  "self-destroying owner form inside OnClick completed without UAF");
            app.processMessages();
        }

        // --------------------------------------------------------------------
        // Suite 2: 16-Thread Concurrency & AliveToken Destroy Chaos (8,000 posts)
        // --------------------------------------------------------------------
        {
            std::cout << "[Suite 2] 16-thread postToUI + AliveToken destroy chaos (8000 posts)...\n";
            auto liveLbl = mainForm.add<laz::Label>("Live");
            auto liveTok = liveLbl.aliveToken();

            auto doomedForm = laz::Form::createStandalone();
            auto doomedLbl = doomedForm->add<laz::Label>("Doomed");
            auto doomedTok = doomedLbl.aliveToken();

            std::atomic<int> liveExec{0};
            std::atomic<int> wrongThread{0};
            std::atomic<int> doomedExecBeforeDestroy{0};
            std::atomic<int> doomedExecAfterDestroy{0};
            std::atomic<bool> destroyedFlag{false};
            std::atomic<int> workersDone{0};

            constexpr int kThreads = 16;
            constexpr int kPerThread = 250; // 4000 live + 4000 doomed = 8000 total
            std::vector<std::thread> workers;
            workers.reserve(kThreads);
            for (int t = 0; t < kThreads; ++t) {
                workers.emplace_back([&, t]() {
                    for (int i = 0; i < kPerThread; ++i) {
                        laz::Runtime::postToUI(liveTok, [&, t, i]() {
                            if (std::this_thread::get_id() != uiThreadId) {
                                wrongThread.fetch_add(1, std::memory_order_relaxed);
                            }
                            if ((i & 31) == 0) {
                                liveLbl.caption("T" + std::to_string(t) + ":" + std::to_string(i));
                            }
                            liveExec.fetch_add(1, std::memory_order_relaxed);
                        });
                        laz::Runtime::postToUI(doomedTok, [&]() {
                            if (destroyedFlag.load(std::memory_order_acquire)) {
                                doomedExecAfterDestroy.fetch_add(1, std::memory_order_relaxed);
                            } else {
                                doomedExecBeforeDestroy.fetch_add(1, std::memory_order_relaxed);
                            }
                        });
                        if ((i % 25) == 0) std::this_thread::yield();
                    }
                    workersDone.fetch_add(1, std::memory_order_release);
                });
            }

            // Pump UI loop while workers blast postToUI; destroy doomedForm halfway through!
            auto t0 = std::chrono::steady_clock::now();
            bool didDestroy = false;
            while (true) {
                app.processMessages();
                if (!didDestroy && liveExec.load(std::memory_order_relaxed) >= 800) {
                    doomedForm.reset();
                    destroyedFlag.store(true, std::memory_order_release);
                    didDestroy = true;
                }
                if (workersDone.load(std::memory_order_acquire) == kThreads &&
                    liveExec.load(std::memory_order_acquire) == kThreads * kPerThread) {
                    if (!didDestroy) {
                        doomedForm.reset();
                        destroyedFlag.store(true, std::memory_order_release);
                        didDestroy = true;
                    }
                    break;
                }
                if (std::chrono::steady_clock::now() - t0 > std::chrono::seconds(30)) break;
                std::this_thread::sleep_for(std::chrono::milliseconds(1));
            }
            for (auto &w : workers) w.join();
            for (int k = 0; k < 20; ++k) app.processMessages();

            std::cout << "  liveExec=" << liveExec.load() << "/" << (kThreads * kPerThread)
                      << " doomedBefore=" << doomedExecBeforeDestroy.load()
                      << " doomedAfter=" << doomedExecAfterDestroy.load()
                      << " wrongThread=" << wrongThread.load() << "\n";
            check(liveExec.load() == kThreads * kPerThread, "all 4000 live postToUI tasks executed");
            check(wrongThread.load() == 0, "all postToUI tasks ran strictly on UI thread");
            check(!doomedTok.alive(), "doomed AliveToken is false after form destruction");
            check(doomedExecAfterDestroy.load() == 0, "zero callbacks executed on destroyed form (no dangling handle)");
        }

        // --------------------------------------------------------------------
        // Suite 3: 1,000-Cycle LFM + Widget + Event Soak & Resource Leak Gate
        // --------------------------------------------------------------------
        {
            std::cout << "[Suite 3] 1000-cycle LFM/widget/event soak + GDI/USER/FD/RSS leak check...\n";
            auto runOneCycle = [&](int idx) -> bool {
                auto f = laz::Form::createStandalone();
                if (!f->loadFromMemory(kSoakLfm, static_cast<int32_t>(std::strlen(kSoakLfm)))) {
                    return false;
                }
                auto btn = f->find<laz::Button>("BtnAction");
                auto edt = f->find<laz::Edit>("EdtInput");
                auto tok = f->aliveToken();
                int clicked = 0;
                btn.onClick([&]() {
                    ++clicked;
                    edt.text("cycle-" + std::to_string(idx));
                });
                btn.click();
                bool ok = (clicked == 1) && (edt.text() == ("cycle-" + std::to_string(idx))) && tok.alive();
                f.reset();
                ok = ok && !tok.alive();
                return ok;
            };

            // Warmup 50 cycles to settle allocator & widgetset pools
            bool warmOk = true;
            for (int i = 0; i < 50; ++i) {
                warmOk = warmOk && runOneCycle(i);
                if ((i % 10) == 0) app.processMessages();
            }
            for (int k = 0; k < 10; ++k) app.processMessages();
            ProcMetrics before = sampleMetrics();
            int64_t cbsBefore = laz::Runtime::activeCallbackCount();

            constexpr int kCycles = 1000;
            int passedCycles = 0;
            auto t0 = std::chrono::steady_clock::now();
            for (int i = 0; i < kCycles; ++i) {
                if (runOneCycle(100 + i)) ++passedCycles;
                if ((i % 20) == 0) app.processMessages();
            }
            for (int k = 0; k < 20; ++k) app.processMessages();
            double elapsedMs = std::chrono::duration<double, std::milli>(
                std::chrono::steady_clock::now() - t0).count();
            ProcMetrics after = sampleMetrics();
            int64_t cbsAfter = laz::Runtime::activeCallbackCount();

            double deltaRss = after.rssMB - before.rssMB;
            std::cout << "  cycles=" << passedCycles << "/" << kCycles
                      << " elapsed=" << elapsedMs << " ms (" << (elapsedMs / kCycles) << " ms/form)"
                      << " callbacks: " << cbsBefore << " -> " << cbsAfter
                      << " RSS: " << before.rssMB << " -> " << after.rssMB << " MB (delta=" << deltaRss << " MB)";
#ifdef _WIN32
            long deltaGdi = after.gdiObjs - before.gdiObjs;
            long deltaUser = after.userObjs - before.userObjs;
            std::cout << " | GDI: " << before.gdiObjs << " -> " << after.gdiObjs << " (delta=" << deltaGdi << ")"
                      << " | USER: " << before.userObjs << " -> " << after.userObjs << " (delta=" << deltaUser << ")\n";
            check(deltaGdi <= 16, "Win32 GDI handle delta <= 16 after 1000 form cycles");
            check(deltaUser <= 16, "Win32 USER handle delta <= 16 after 1000 form cycles");
            check(deltaRss < 32.0, "Win32 RSS delta < 32 MB after 1000 form cycles");
#else
            long deltaFd = after.openFds - before.openFds;
            std::cout << " | FD: " << before.openFds << " -> " << after.openFds << " (delta=" << deltaFd << ")\n";
            check(deltaFd <= 4, "POSIX open FD delta <= 4 after 1000 form cycles");
            check(deltaRss < 48.0, "POSIX RSS delta < 48 MB after 1000 form cycles");
#endif
            check(cbsAfter == cbsBefore, "zero C++ CallbackBox leaks after 1000 form cycles");
            check(warmOk && passedCycles == kCycles, "all 1000 LFM/widget/event soak cycles passed");
        }

        // --------------------------------------------------------------------
        // Suite 4: High-Frequency 2D Canvas blitRgba + 500-pt Polyline Benchmark
        // --------------------------------------------------------------------
        {
            std::cout << "[Suite 4] 200-frame 320x240 blitRgba + 500-pt polyline benchmark...\n";
            auto pf = laz::Form::createStandalone();
            pf->caption("Canvas Bench").clientSize(360, 260);
            auto pb = pf->add<laz::PaintBox>();
            pb.bounds(20, 10, 320, 240);

            constexpr int W = 320, H = 240;
            std::vector<uint8_t> rgba(static_cast<size_t>(W) * H * 4, 255);
            std::vector<int32_t> wave(500 * 2);
            int paintFrames = 0;

            pb.onPaint([&]() {
                ++paintFrames;
                uint8_t phase = static_cast<uint8_t>((paintFrames * 7) & 0xFF);
                for (int y = 0; y < H; ++y) {
                    uint8_t *row = rgba.data() + static_cast<size_t>(y) * W * 4;
                    uint8_t g = static_cast<uint8_t>((y + phase) & 0xFF);
                    for (int x = 0; x < W; ++x) {
                        row[x * 4 + 0] = static_cast<uint8_t>((x + phase) & 0xFF);
                        row[x * 4 + 1] = g;
                        row[x * 4 + 2] = 96;
                        row[x * 4 + 3] = 255;
                    }
                }
                for (int i = 0; i < 500; ++i) {
                    wave[i * 2 + 0] = (i * W) / 500;
                    wave[i * 2 + 1] = static_cast<int32_t>(120.0 + 90.0 * std::sin(i * 0.08 + paintFrames * 0.15));
                }
                auto cv = pb.canvas();
                cv.blitRgba(0, 0, W, H, rgba.data(), W * 4);
                cv.pen(laz::colorRgb(255, 220, 60), 2).polyline(wave);
            });

            pf->show();
            for (int spin = 0; spin < 5; ++spin) app.processMessages();
            paintFrames = 0;

#ifdef __APPLE__
            // macOS AppKit/CoreAnimation coalesces layer-backed NSView repaints to the display refresh (~60 Hz).
            constexpr int kFrames = 25;
            constexpr int kMinFrames = 12;
            auto t0 = std::chrono::steady_clock::now();
            for (int f = 0; f < kFrames; ++f) {
                pb.repaint();
                app.processMessages();
                std::this_thread::sleep_for(std::chrono::milliseconds(18));
                app.processMessages();
            }
#else
            constexpr int kFrames = 200;
            constexpr int kMinFrames = 100;
            auto t0 = std::chrono::steady_clock::now();
            for (int f = 0; f < kFrames; ++f) {
                pb.repaint();
                app.processMessages();
            }
#endif
            double ms = std::chrono::duration<double, std::milli>(
                std::chrono::steady_clock::now() - t0).count();
            double fps = (paintFrames > 0 && ms > 0.0) ? (paintFrames * 1000.0 / ms) : 0.0;
            std::cout << "  frames=" << paintFrames << " elapsed=" << ms << " ms ("
                      << fps << " FPS, " << (paintFrames > 0 ? ms / paintFrames : 0.0) << " ms/frame)\n";
            check(paintFrames >= kMinFrames, "PaintBox rendered blitRgba + polyline frames");
            pf.reset();
            app.processMessages();
        }

        // --------------------------------------------------------------------
        // Suite 5: 500,000-Row Virtual ListView + StringGrid onDrawCell Soak
        // --------------------------------------------------------------------
        {
            std::cout << "[Suite 5] 500,000-row virtual ListView + StringGrid onDrawCell...\n";
            auto df = laz::Form::createStandalone();
            df->caption("Data Stress").clientSize(640, 420);

            auto lv = df->add<laz::ListView>();
            lv.bounds(8, 8, 624, 190).viewStyle("vsReport").rowSelect(true).gridLines(true);
            lv.addColumn("Row", 90);
            lv.addColumn("Tag", 160);
            lv.addColumn("Value", 140);
            lv.addColumn("Status", 120);

            int dataCallbacks = 0;
            lv.ownerData(true).onData([&](laz::ListItem it, int32_t idx) {
                ++dataCallbacks;
                it.caption("R" + std::to_string(idx));
                it.addSubItem("SENSOR_" + std::to_string(idx % 997));
                it.addSubItem(std::to_string((idx % 1000) * 0.1));
                it.addSubItem((idx % 17 == 0) ? "ALARM" : "OK");
            });

            auto t0 = std::chrono::steady_clock::now();
            lv.itemCount(500000);
            double setMs = std::chrono::duration<double, std::milli>(
                std::chrono::steady_clock::now() - t0).count();

            auto grid = df->add<laz::StringGrid>(6, 500);
            grid.bounds(8, 208, 624, 200);
            int drawCells = 0;
            grid.onDrawCell([&](laz::Canvas cv, int32_t col, int32_t row,
                                int32_t l, int32_t t, int32_t r, int32_t b, uint32_t) {
                ++drawCells;
                if (row > 0 && col == 1) {
                    cv.brush(laz::colorRgb(230, 245, 255)).rectangle(l + 1, t + 1, r - 1, b - 1);
                }
            });
            for (int r = 1; r < 20; ++r) {
                grid.cell(0, r, "Ch-" + std::to_string(r));
                grid.cell(1, r, std::to_string(r * 3.14));
            }

            df->show();
            for (int k = 0; k < 5; ++k) {
                grid.repaint();
                app.processMessages();
            }
            std::cout << "  lv.count=" << lv.count() << " set500k=" << setMs
                      << " ms onDataHits=" << dataCallbacks << " onDrawCellHits=" << drawCells << "\n";
            check(lv.ownerData(), "ListView OwnerData enabled");
            check(lv.count() == 500000, "ListView virtual itemCount == 500,000");
            check(setMs < 500.0, "setting 500,000 virtual rows completed in < 500 ms");
            lv.itemCount(250000);
            check(lv.count() == 250000, "ListView virtual resize 500k -> 250k succeeded");
            check(drawCells > 0, "StringGrid onDrawCell fired during paint");
            df.reset();
            app.processMessages();
        }

        // --------------------------------------------------------------------
        // Suite 6: Fuzz / Malformed .lfm / Null-Handle / 2MB UTF-8 Resilience
        // --------------------------------------------------------------------
        {
            std::cout << "[Suite 6] Fuzz / malformed .lfm / null-handle / 2MB UTF-8 roundtrip...\n";
            const char *badLfms[] = {
                "",
                "not an lfm at all !!! \x01\x02\x03",
                "object Broken: TForm\n  Width = 'not-an-int'\nend\n",
                "object Evil: TForm\n  object Bad: TNonExistentClass9999\n  end\nend\n",
                "object Trunc: TForm\n  object Child: TButton\n"
            };
            int rejected = 0;
            for (const char *bad : badLfms) {
                auto f = laz::Form::createStandalone();
                bool ok = f->loadFromMemory(bad, static_cast<int32_t>(std::strlen(bad)));
                if (!ok) ++rejected;
                f.reset();
            }
            check(rejected == 5, "all 5 malformed .lfm payloads safely rejected without crash");

            // Null/invalid handles must fail gracefully
            int64_t dummy = 0;
            check(LAZ_INVOKE(laz_prop_get_int, nullptr, "Width", &dummy) != LAZ_OK, "null handle prop_get_int rejected");
            check(LAZ_INVOKE(laz_watch_destroy, nullptr, nullptr, nullptr) != LAZ_OK, "null handle watch_destroy rejected");
            check(LAZ_INVOKE(laz_canvas_blit_rgba, nullptr, 0, 0, 10, 10, nullptr, 0) != LAZ_OK, "null canvas blit_rgba rejected");
            check(LAZ_INVOKE(laz_call_method, mainForm.raw(), "NonExistentMethod999", nullptr, 0, nullptr) != LAZ_OK,
                  "unknown call_method rejected cleanly");

            // 2 MB multi-byte UTF-8 roundtrip
            std::string unit = "工业监控SCADA-温度42.5℃-状态正常-αβγδε-1234567890\n";
            std::string bigUtf8;
            bigUtf8.reserve(2 * 1024 * 1024 + 1024);
            while (bigUtf8.size() < 2 * 1024 * 1024) bigUtf8 += unit;

            laz::StringList sl;
            sl.text(bigUtf8);
            std::string roundtrip = sl.text();
            // Normalize CRLF -> LF for cross-platform line-ending comparison
            std::string norm;
            norm.reserve(roundtrip.size());
            for (char c : roundtrip) if (c != '\r') norm.push_back(c);
            check(norm == bigUtf8, "2 MB multi-byte UTF-8 StringList roundtrip exact match");
        }

        std::cout << "=== Stress Summary: " << g_pass << " passed, " << g_fail << " failed ===\n";
        return g_fail == 0 ? 0 : 1;
    } catch (const std::exception &ex) {
        std::cerr << "[FATAL] " << ex.what() << "\n";
        return 2;
    }
}

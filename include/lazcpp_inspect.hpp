#ifndef LAZCPP_INSPECT_HPP
#define LAZCPP_INSPECT_HPP

// Automated layout verification & zero-dependency PNG screenshot helper for AI/CI QA.

#include "lazcpp.hpp"

#include <algorithm>
#include <cstdint>
#include <cstdio>
#include <cstring>
#include <fstream>
#include <sstream>
#include <string>
#include <vector>
#ifndef _WIN32
#  include <errno.h>
#  include <sys/types.h>
#  include <sys/wait.h>
#  include <unistd.h>
#endif

namespace laz {
namespace inspect {

struct Rect {
    int32_t left = 0, top = 0, width = 0, height = 0;
    int32_t right() const noexcept { return left + width; }
    int32_t bottom() const noexcept { return top + height; }
};

struct NodeInfo {
    std::string path;
    std::string className;
    std::string name;
    Rect rect;
    bool visible = true;
    int32_t depth = 0;

    NodeInfo() = default;
    NodeInfo(std::string p, std::string cls, std::string nm, Rect r, bool vis, int32_t d)
        : path(std::move(p)), className(std::move(cls)), name(std::move(nm)),
          rect(r), visible(vis), depth(d) {}
};

struct LayoutIssue {
    std::string kind; // "overlap" | "overflow" | "zero_size"
    std::string detail;
};

struct LayoutReport {
    std::vector<NodeInfo> nodes;
    std::vector<LayoutIssue> issues;

    bool ok() const noexcept { return issues.empty(); }

    std::string toText() const {
        std::ostringstream os;
        os << "LayoutReport: nodes=" << nodes.size() << ", issues=" << issues.size() << "\n";
        for (const auto &n : nodes) {
            for (int32_t i = 0; i < n.depth; ++i) os << "  ";
            os << n.className;
            if (!n.name.empty()) os << " (" << n.name << ")";
            os << " [" << n.rect.left << "," << n.rect.top << " "
               << n.rect.width << "x" << n.rect.height << "]";
            if (!n.visible) os << " [hidden]";
            os << "\n";
        }
        if (!issues.empty()) {
            os << "--- Issues ---\n";
            for (const auto &iss : issues) {
                os << "[" << iss.kind << "] " << iss.detail << "\n";
            }
        }
        return os.str();
    }
};

struct ComponentEntry {
    std::string name;
    std::string className;
};

namespace detail {

inline bool rectsOverlap(const Rect &a, const Rect &b, int32_t minOverlapPx) noexcept {
    int32_t ox = (std::min)(a.right(), b.right()) - (std::max)(a.left, b.left);
    int32_t oy = (std::min)(a.bottom(), b.bottom()) - (std::max)(a.top, b.top);
    return ox >= minOverlapPx && oy >= minOverlapPx;
}

inline std::string labelFor(const std::string &cls, const std::string &name, int32_t idx) {
    return !name.empty() ? (cls + "(" + name + ")") : (cls + "#" + std::to_string(idx));
}

inline bool isUserContainer(const std::string &cls) {
    return cls == "TForm" || cls == "TFrame" || cls == "TPanel" ||
           cls == "TGroupBox" || cls == "TScrollBox" || cls == "TPageControl" ||
           cls == "TTabSheet" || cls == "TFlowPanel" || cls == "TToolBar" ||
           cls == "TCoolBar";
}

inline void walkContainer(LazHandle parent, const std::string &parentPath, int32_t depth,
                          LayoutReport &report, int32_t minOverlapPx, int32_t overflowTolPx) {
    int32_t count = LAZ_INVOKE(laz_control_count, parent);
    int32_t pcw = 0, pch = 0;
    LAZ_INVOKE(laz_get_client_size, parent, &pcw, &pch);
    std::string parentCls = ::laz::detail::copyStr(LAZ_INVOKE(laz_class_name, parent));

    struct ChildRec { std::string label; Rect rect; bool visible; };
    std::vector<ChildRec> children;

    int32_t activeTabIdx = (parentCls == "TPageControl") ? LAZ_INVOKE(laz_pc_get_active_index, parent) : -1;

    for (int32_t i = 0; i < count; ++i) {
        LazHandle c = LAZ_INVOKE(laz_control_at, parent, i);
        if (!c) continue;
        std::string cls = ::laz::detail::copyStr(LAZ_INVOKE(laz_class_name, c));
        std::string nm = ::laz::detail::copyStr(LAZ_INVOKE(laz_prop_get_str, c, "Name"));
        bool vis = true;
        if (parentCls == "TPageControl" && cls == "TTabSheet") {
            int64_t pageIdx = i;
            LAZ_INVOKE(laz_prop_get_int, c, "PageIndex", &pageIdx);
            vis = (static_cast<int32_t>(pageIdx) == activeTabIdx);
        } else {
            int64_t visVal = 1;
            if (LAZ_INVOKE(laz_prop_get_int, c, "Visible", &visVal) == LAZ_OK) {
                vis = (visVal != 0);
            }
        }

        Rect r{};
        LAZ_INVOKE(laz_get_bounds, c, &r.left, &r.top, &r.width, &r.height);
        std::string lbl = labelFor(cls, nm, i);
        std::string path = parentPath + "/" + lbl;
        report.nodes.push_back({path, cls, nm, r, vis, depth});

        if (vis) {
            if (r.width <= 0 || r.height <= 0) {
                report.issues.push_back({"zero_size", path + " size " +
                                                          std::to_string(r.width) + "x" + std::to_string(r.height)});
            }
            if (pcw > 0 && pch > 0 && cls != "TSplitter" && parentCls != "TScrollBox") {
                if (r.left < -overflowTolPx || r.top < -overflowTolPx ||
                    r.right() > pcw + overflowTolPx || r.bottom() > pch + overflowTolPx) {
                    std::ostringstream detail;
                    detail << path << " [" << r.left << "," << r.top << ".." << r.right() << "," << r.bottom()
                           << "] exceeds " << parentCls << " client " << pcw << "x" << pch << " (";
                    bool first = true;
                    auto addDelta = [&](const char *edge, int32_t px) {
                        if (!first) detail << ", ";
                        detail << edge << px << "px";
                        first = false;
                    };
                    if (r.left < -overflowTolPx) addDelta("left ", r.left);
                    if (r.top < -overflowTolPx) addDelta("top ", r.top);
                    if (r.right() > pcw + overflowTolPx) addDelta("right +", r.right() - pcw);
                    if (r.bottom() > pch + overflowTolPx) addDelta("bottom +", r.bottom() - pch);
                    detail << ")";
                    report.issues.push_back({"overflow", detail.str()});
                }
            }
        }

        children.push_back({lbl, r, vis});

        if (vis && isUserContainer(cls) && LAZ_INVOKE(laz_inherits_from, c, "TWinControl") != 0) {
            walkContainer(c, path, depth + 1, report, minOverlapPx, overflowTolPx);
        }
    }

    if (parentCls != "TPageControl") {
        for (size_t i = 0; i < children.size(); ++i) {
            if (!children[i].visible) continue;
            for (size_t j = i + 1; j < children.size(); ++j) {
                if (!children[j].visible) continue;
                if (rectsOverlap(children[i].rect, children[j].rect, minOverlapPx)) {
                    report.issues.push_back({"overlap", parentPath + ": " + children[i].label +
                                                            " overlaps " + children[j].label});
                }
            }
        }
    }
}

inline uint32_t crc32(const uint8_t *data, size_t len) noexcept {
    static const struct Table {
        uint32_t v[256]{};
        Table() noexcept {
            for (uint32_t n = 0; n < 256u; ++n) {
                uint32_t c = n;
                for (int k = 0; k < 8; ++k) c = (c & 1u) ? (0xEDB88320u ^ (c >> 1)) : (c >> 1);
                v[n] = c;
            }
        }
    } tbl;
    uint32_t c = 0xFFFFFFFFu;
    for (size_t i = 0; i < len; ++i) c = tbl.v[(c ^ data[i]) & 0xFFu] ^ (c >> 8);
    return c ^ 0xFFFFFFFFu;
}

inline void putBE32(std::vector<uint8_t> &out, uint32_t v) {
    out.push_back(static_cast<uint8_t>((v >> 24) & 0xFFu));
    out.push_back(static_cast<uint8_t>((v >> 16) & 0xFFu));
    out.push_back(static_cast<uint8_t>((v >> 8) & 0xFFu));
    out.push_back(static_cast<uint8_t>(v & 0xFFu));
}

inline void putChunk(std::vector<uint8_t> &out, const char type[4], const std::vector<uint8_t> &payload) {
    putBE32(out, static_cast<uint32_t>(payload.size()));
    size_t pos = out.size();
    out.insert(out.end(), type, type + 4);
    out.insert(out.end(), payload.begin(), payload.end());
    putBE32(out, crc32(out.data() + pos, 4 + payload.size()));
}

inline bool writeRgbPng(const std::string &path, int32_t w, int32_t h, const std::vector<uint8_t> &rgb) {
    if (w <= 0 || h <= 0) return false;
    size_t rowBytes = static_cast<size_t>(w) * 3u;
    if (rgb.size() < rowBytes * static_cast<size_t>(h)) return false;
    std::vector<uint8_t> raw;
    raw.reserve(static_cast<size_t>(h) * (rowBytes + 1u));
    for (int32_t y = 0; y < h; ++y) {
        raw.push_back(0u);
        const uint8_t *row = rgb.data() + static_cast<size_t>(y) * rowBytes;
        raw.insert(raw.end(), row, row + rowBytes);
    }

    std::vector<uint8_t> z;
    z.reserve(raw.size() + (raw.size() / 65535u + 2u) * 5u + 6u);
    z.push_back(0x78u);
    z.push_back(0x01u);
    uint32_t s1 = 1u, s2 = 0u;
    for (size_t pos = 0; pos < raw.size();) {
        size_t chunk = (std::min)(static_cast<size_t>(65535u), raw.size() - pos);
        z.push_back((pos + chunk == raw.size()) ? 0x01u : 0x00u);
        uint16_t len16 = static_cast<uint16_t>(chunk);
        uint16_t nlen16 = static_cast<uint16_t>(~len16);
        z.push_back(static_cast<uint8_t>(len16 & 0xFFu));
        z.push_back(static_cast<uint8_t>(len16 >> 8));
        z.push_back(static_cast<uint8_t>(nlen16 & 0xFFu));
        z.push_back(static_cast<uint8_t>(nlen16 >> 8));
        for (size_t i = 0; i < chunk; ++i) {
            uint8_t b = raw[pos + i];
            z.push_back(b);
            s1 = (s1 + b) % 65521u;
            s2 = (s2 + s1) % 65521u;
        }
        pos += chunk;
    }
    putBE32(z, (s2 << 16) | s1);

    std::vector<uint8_t> png = {137, 80, 78, 71, 13, 10, 26, 10};
    std::vector<uint8_t> ihdr;
    putBE32(ihdr, static_cast<uint32_t>(w));
    putBE32(ihdr, static_cast<uint32_t>(h));
    ihdr.insert(ihdr.end(), {8u, 2u, 0u, 0u, 0u});
    putChunk(png, "IHDR", ihdr);
    putChunk(png, "IDAT", z);
    putChunk(png, "IEND", {});

    std::ofstream ofs(path, std::ios::binary | std::ios::trunc);
    if (!ofs) return false;
    ofs.write(reinterpret_cast<const char *>(png.data()), static_cast<std::streamsize>(png.size()));
    return ofs.good();
}

} // namespace detail

inline LayoutReport checkLayout(LazHandle root, int32_t minOverlapPx = 2, int32_t overflowTolPx = 2) {
    LayoutReport rep;
    if (!root) return rep;
    std::string cls = ::laz::detail::copyStr(LAZ_INVOKE(laz_class_name, root));
    std::string nm = ::laz::detail::copyStr(LAZ_INVOKE(laz_prop_get_str, root, "Name"));
    Rect r{};
    LAZ_INVOKE(laz_get_bounds, root, &r.left, &r.top, &r.width, &r.height);
    int64_t visVal = 1;
    LAZ_INVOKE(laz_prop_get_int, root, "Visible", &visVal);
    std::string lbl = detail::labelFor(cls, nm, 0);
    rep.nodes.push_back({lbl, cls, nm, r, visVal != 0, 0});
    detail::walkContainer(root, lbl, 1, rep, minOverlapPx, overflowTolPx);
    return rep;
}

template <typename W>
inline LayoutReport checkLayout(const W &root, int32_t minOverlapPx = 2, int32_t overflowTolPx = 2) {
    return checkLayout(root.raw(), minOverlapPx, overflowTolPx);
}

inline std::vector<ComponentEntry> listComponents(LazHandle root) {
    std::vector<ComponentEntry> out;
    if (!root) return out;
    int32_t n = LAZ_INVOKE(laz_component_count, root);
    for (int32_t i = 0; i < n; ++i) {
        LazHandle c = LAZ_INVOKE(laz_component_at, root, i);
        if (!c) continue;
        std::string cls = ::laz::detail::copyStr(LAZ_INVOKE(laz_class_name, c));
        if (cls == "TLazEventSlot") continue; // skip internal event bridge slots
        std::string nm = ::laz::detail::copyStr(LAZ_INVOKE(laz_prop_get_str, c, "Name"));
        out.push_back({std::move(nm), std::move(cls)});
    }
    return out;
}

template <typename W>
inline std::vector<ComponentEntry> listComponents(const W &root) {
    return listComponents(root.raw());
}

inline std::string formatComponents(const std::vector<ComponentEntry> &entries) {
    std::ostringstream os;
    os << "Components: total=" << entries.size() << "\n";
    for (const auto &e : entries) {
        os << "  " << (e.name.empty() ? "<unnamed>" : e.name) << " : " << e.className << "\n";
    }
    return os.str();
}

#ifdef _WIN32
inline bool capturePng(HWND hwnd, const std::string &outputPngPath) {
    if (!hwnd || !IsWindow(hwnd)) return false;
    if (!IsWindowVisible(hwnd)) {
        std::fprintf(stderr, "[lazcpp_inspect] capturePng: target window is hidden; call form.show() first.\n");
        return false;
    }
    RECT rc{};
    if (!GetWindowRect(hwnd, &rc)) return false;
    int32_t w = rc.right - rc.left;
    int32_t h = rc.bottom - rc.top;
    if (w <= 0 || h <= 0) return false;

    HDC screenDc = GetDC(nullptr);
    if (!screenDc) return false;
    HDC memDc = CreateCompatibleDC(screenDc);
    HBITMAP bmp = CreateCompatibleBitmap(screenDc, w, h);
    if (!memDc || !bmp) {
        if (bmp) DeleteObject(bmp);
        if (memDc) DeleteDC(memDc);
        ReleaseDC(nullptr, screenDc);
        return false;
    }

    // LAB-09: Ensure first-frame child controls (e.g. TTabSheet) have completed painting
    // before PrintWindow snapshots the window surface.
    RedrawWindow(hwnd, nullptr, nullptr,
                 RDW_INVALIDATE | RDW_ERASE | RDW_ALLCHILDREN | RDW_UPDATENOW);

    // LAB-22: RedrawWindow updates GDI surfaces synchronously, but PrintWindow(...,
    // PW_RENDERFULLCONTENT) reads DWM's redirection bitmap, which can still contain
    // uninitialized RGB(0,0,0) pixels for newly shown child windows (e.g. TTabSheet)
    // until DWM commits the next frame.
    {
        using DwmFlushFn = HRESULT (WINAPI *)(void);
        using DwmIsCompFn = HRESULT (WINAPI *)(BOOL *);
        struct DwmApi {
            DwmFlushFn flush = nullptr;
            DwmIsCompFn isCompositionEnabled = nullptr;
            DwmApi() noexcept {
                // Hold a dedicated refcount once for the cached function pointers so
                // unloading lazcpp.dll (FreeDwmLibrary) cannot invalidate them.
                HMODULE dwm = LoadLibraryA("dwmapi.dll");
                if (!dwm) return;
                FARPROC pFlush = GetProcAddress(dwm, "DwmFlush");
                FARPROC pComp = GetProcAddress(dwm, "DwmIsCompositionEnabled");
                static_assert(sizeof(DwmFlushFn) == sizeof(FARPROC), "DwmFlushFn size mismatch");
                static_assert(sizeof(DwmIsCompFn) == sizeof(FARPROC), "DwmIsCompFn size mismatch");
                if (pFlush) std::memcpy(&flush, &pFlush, sizeof(flush));
                if (pComp) std::memcpy(&isCompositionEnabled, &pComp, sizeof(isCompositionEnabled));
            }
        };
        static const DwmApi dwm;
        BOOL compEnabled = FALSE;
        if (dwm.isCompositionEnabled &&
            SUCCEEDED(dwm.isCompositionEnabled(&compEnabled)) &&
            compEnabled &&
            dwm.flush &&
            !IsIconic(hwnd)) {
            (void)dwm.flush();
        }
    }

    HGDIOBJ oldObj = SelectObject(memDc, bmp);
    RECT fillRc{0, 0, w, h};
    FillRect(memDc, &fillRc, reinterpret_cast<HBRUSH>(COLOR_WINDOW + 1));
    if (!PrintWindow(hwnd, memDc, 0x00000002u)) {
        PrintWindow(hwnd, memDc, 0u);
    }

    BITMAPINFO bmi{};
    bmi.bmiHeader.biSize = sizeof(BITMAPINFOHEADER);
    bmi.bmiHeader.biWidth = w;
    bmi.bmiHeader.biHeight = -h;
    bmi.bmiHeader.biPlanes = 1;
    bmi.bmiHeader.biBitCount = 24;
    bmi.bmiHeader.biCompression = BI_RGB;

    size_t stride = (static_cast<size_t>(w) * 3u + 3u) & ~static_cast<size_t>(3u);
    std::vector<uint8_t> bgr(stride * static_cast<size_t>(h));
    // MSDN: hbm must not be selected into a DC when GetDIBits is called.
    SelectObject(memDc, oldObj);
    int lines = GetDIBits(memDc, bmp, 0, static_cast<UINT>(h), bgr.data(), &bmi, DIB_RGB_COLORS);

    DeleteObject(bmp);
    DeleteDC(memDc);
    ReleaseDC(nullptr, screenDc);
    if (lines <= 0) return false;

    std::vector<uint8_t> rgb(static_cast<size_t>(w) * static_cast<size_t>(h) * 3u);
    for (int32_t y = 0; y < h; ++y) {
        const uint8_t *src = bgr.data() + static_cast<size_t>(y) * stride;
        uint8_t *dst = rgb.data() + static_cast<size_t>(y) * static_cast<size_t>(w) * 3u;
        for (int32_t x = 0; x < w; ++x) {
            dst[x * 3 + 0] = src[x * 3 + 2];
            dst[x * 3 + 1] = src[x * 3 + 1];
            dst[x * 3 + 2] = src[x * 3 + 0];
        }
    }
    return detail::writeRgbPng(outputPngPath, w, h, rgb);
}

template <typename W>
inline bool capturePng(const W &widget, const std::string &outputPngPath) {
    return capturePng(widget.hwnd(), outputPngPath);
}
#else
namespace detail {

inline bool runCaptureTool(const std::vector<std::string> &args) {
    if (args.empty()) return false;
    std::vector<char *> argv;
    argv.reserve(args.size() + 1);
    for (const auto &s : args) argv.push_back(const_cast<char *>(s.c_str()));
    argv.push_back(nullptr);
    pid_t pid = fork();
    if (pid < 0) return false;
    if (pid == 0) {
        execvp(argv[0], argv.data());
        _exit(127);
    }
    int status = 0;
    pid_t wr;
    do {
        wr = waitpid(pid, &status, 0);
    } while (wr < 0 && errno == EINTR);
    if (wr < 0) return false;
    return WIFEXITED(status) && WEXITSTATUS(status) == 0;
}

inline bool isValidPngFile(const std::string &path) {
    std::ifstream ifs(path, std::ios::binary);
    if (!ifs) return false;
    unsigned char sig[8] = {};
    ifs.read(reinterpret_cast<char *>(sig), 8);
    return ifs.gcount() == 8 && sig[0] == 137 && sig[1] == 80 && sig[2] == 78 && sig[3] == 71;
}

} // namespace detail

inline bool capturePng(LazHandle widget, const std::string &outputPngPath) {
    if (!widget || outputPngPath.empty()) return false;
    for (LazHandle cur = widget; cur != nullptr; cur = LAZ_INVOKE(laz_get_parent, cur)) {
        int64_t visVal = 1;
        if (LAZ_INVOKE(laz_prop_get_int, cur, "Visible", &visVal) == LAZ_OK && visVal == 0) {
            std::fprintf(stderr, "[lazcpp_inspect] capturePng: target widget or ancestor is hidden; call form.show() first.\n");
            return false;
        }
    }
    for (int i = 0; i < 6; ++i) {
        LAZ_INVOKE0(laz_app_process_messages);
        usleep(20000);
    }
    int32_t l = 0, t = 0, w = 0, h = 0;
    bool gotNativeRect = false;
    {
        std::string wr = ::laz::detail::copyStr(LAZ_INVOKE(laz_prop_get_str, widget, "__laz_window_rect"));
        int wl = 0, wt = 0, ww = 0, wh = 0;
        if (!wr.empty() && std::sscanf(wr.c_str(), "%d,%d,%d,%d", &wl, &wt, &ww, &wh) == 4 && ww > 0 && wh > 0) {
            l = wl;
            t = wt;
            w = ww;
            h = wh;
            gotNativeRect = true;
        }
    }
    if (!gotNativeRect) {
        LAZ_INVOKE(laz_get_bounds, widget, &l, &t, &w, &h);
        if (w <= 0 || h <= 0) return false;
        for (LazHandle anc = LAZ_INVOKE(laz_get_parent, widget); anc != nullptr; anc = LAZ_INVOKE(laz_get_parent, anc)) {
            int32_t al = 0, at = 0, aw = 0, ah = 0;
            LAZ_INVOKE(laz_get_bounds, anc, &al, &at, &aw, &ah);
            l += al;
            t += at;
        }
    }
    if (l < 0) { w += l; l = 0; }
    if (t < 0) { h += t; t = 0; }
    if (w <= 0 || h <= 0) return false;
    int32_t x = l;
    int32_t y = t;

#ifdef __APPLE__
    std::string rectArg = std::to_string(x) + "," + std::to_string(y) + "," +
                          std::to_string(w) + "," + std::to_string(h);
    if (detail::runCaptureTool({"screencapture", "-x", "-R", rectArg, outputPngPath}) &&
        detail::isValidPngFile(outputPngPath)) {
        return true;
    }
    if (detail::runCaptureTool({"screencapture", "-x", outputPngPath}) &&
        detail::isValidPngFile(outputPngPath)) {
        return true;
    }
    return false;
#else
    std::string geom = std::to_string(w) + "x" + std::to_string(h) + "+" +
                       std::to_string(x) + "+" + std::to_string(y);
    if (detail::runCaptureTool({"import", "-window", "root", "-crop", geom, "+repage", outputPngPath}) &&
        detail::isValidPngFile(outputPngPath)) {
        return true;
    }
    std::string area = std::to_string(x) + "," + std::to_string(y) + "," +
                       std::to_string(w) + "," + std::to_string(h);
    if (detail::runCaptureTool({"scrot", "-o", "-a", area, outputPngPath}) &&
        detail::isValidPngFile(outputPngPath)) {
        return true;
    }
    if (detail::runCaptureTool({"import", "-window", "root", outputPngPath}) &&
        detail::isValidPngFile(outputPngPath)) {
        return true;
    }
    return false;
#endif
}

template <typename W>
inline bool capturePng(const W &widget, const std::string &outputPngPath) {
    return capturePng(widget.raw(), outputPngPath);
}
#endif

} // namespace inspect
} // namespace laz

#endif // LAZCPP_INSPECT_HPP

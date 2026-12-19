#ifndef LAZCPP_EMBEDDED_HPP
#define LAZCPP_EMBEDDED_HPP

#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <cwchar>
#include <stdexcept>
#include <string>
#include <thread>
#include <vector>

#ifdef _WIN32
#  ifndef WIN32_LEAN_AND_MEAN
#    define WIN32_LEAN_AND_MEAN
#  endif
#  ifndef NOMINMAX
#    define NOMINMAX
#  endif
#  include <windows.h>
#else
#  include <dlfcn.h>
#  include <errno.h>
#  include <fcntl.h>
#  include <sys/stat.h>
#  ifdef __linux__
#    include <sys/syscall.h>
#  endif
#  include <sys/types.h>
#  include <unistd.h>
#endif

extern "C" {
extern const unsigned char lazcpp_embed_payload_start[];
extern const unsigned char lazcpp_embed_payload_end[];
}

namespace laz {
namespace detail {
namespace embed {

constexpr uint16_t kFlagPrimary = 0x0001u;
constexpr uint16_t kFlagPreload = 0x0002u;
constexpr uint16_t kFlagDeflate = 0x0004u;

inline uint16_t readU16(const uint8_t *p) noexcept {
    return static_cast<uint16_t>(p[0]) | (static_cast<uint16_t>(p[1]) << 8);
}

inline uint32_t readU32(const uint8_t *p) noexcept {
    return static_cast<uint32_t>(p[0]) |
           (static_cast<uint32_t>(p[1]) << 8) |
           (static_cast<uint32_t>(p[2]) << 16) |
           (static_cast<uint32_t>(p[3]) << 24);
}

inline const uint32_t *crc32Table() noexcept {
    static const struct Table {
        uint32_t v[256]{};
        Table() noexcept {
            for (uint32_t i = 0; i < 256u; ++i) {
                uint32_t c = i;
                for (int b = 0; b < 8; ++b) {
                    c = (c >> 1) ^ (0xEDB88320u & (0u - (c & 1u)));
                }
                v[i] = c;
            }
        }
    } tbl;
    return tbl.v;
}

inline uint32_t crc32Bytes(const uint8_t *data, size_t len) noexcept {
    const uint32_t *tbl = crc32Table();
    uint32_t crc = 0xFFFFFFFFu;
    for (size_t i = 0; i < len; ++i) {
        crc = tbl[(crc ^ data[i]) & 0xFFu] ^ (crc >> 8);
    }
    return ~crc;
}

// ============================================================================
// Self-Contained RFC 1951 Raw DEFLATE Inflater (Zero External Dependencies)
// ============================================================================
struct BitReader {
    const uint8_t *data;
    size_t size;
    size_t pos = 0;
    uint32_t bitBuf = 0;
    int bitCount = 0;

    BitReader(const uint8_t *d, size_t n) noexcept : data(d), size(n) {}

    bool ensure(int n) noexcept {
        while (bitCount < n) {
            if (pos >= size) return false;
            bitBuf |= static_cast<uint32_t>(data[pos++]) << bitCount;
            bitCount += 8;
        }
        return true;
    }

    bool readBits(int n, uint32_t &out) noexcept {
        if (n == 0) { out = 0; return true; }
        if (!ensure(n)) return false;
        out = bitBuf & ((1u << n) - 1u);
        bitBuf >>= n;
        bitCount -= n;
        return true;
    }

    void alignByte() noexcept {
        int drop = bitCount & 7;
        bitBuf >>= drop;
        bitCount -= drop;
    }

    bool readBytesRaw(uint8_t *dst, size_t n) noexcept {
        alignByte();
        while (bitCount >= 8 && n > 0) {
            *dst++ = static_cast<uint8_t>(bitBuf & 0xFFu);
            bitBuf >>= 8;
            bitCount -= 8;
            --n;
        }
        if (n == 0) return true;
        if (pos + n > size) return false;
        std::memcpy(dst, data + pos, n);
        pos += n;
        return true;
    }
};

struct HuffTable {
    static constexpr int kMaxBits = 15;
    int count[kMaxBits + 1]{};
    int symbol[288]{};

    bool build(const uint8_t *lengths, int numSyms) noexcept {
        for (int i = 0; i <= kMaxBits; ++i) count[i] = 0;
        for (int i = 0; i < numSyms; ++i) {
            if (lengths[i] > kMaxBits) return false;
            count[lengths[i]]++;
        }
        if (count[0] == numSyms) return true;

        int left = 1;
        for (int len = 1; len <= kMaxBits; ++len) {
            left <<= 1;
            left -= count[len];
            if (left < 0) return false;
        }

        int offs[kMaxBits + 1]{};
        for (int len = 1; len < kMaxBits; ++len) {
            offs[len + 1] = offs[len] + count[len];
        }
        for (int sym = 0; sym < numSyms; ++sym) {
            if (lengths[sym] != 0) {
                symbol[offs[lengths[sym]]++] = sym;
            }
        }
        return true;
    }

    bool decode(BitReader &br, int &outSym) const noexcept {
        int code = 0;
        int first = 0;
        int index = 0;
        for (int len = 1; len <= kMaxBits; ++len) {
            uint32_t bit = 0;
            if (!br.readBits(1, bit)) return false;
            code |= static_cast<int>(bit);
            int cnt = count[len];
            if (code - cnt < first) {
                outSym = symbol[index + (code - first)];
                return true;
            }
            index += cnt;
            first += cnt;
            first <<= 1;
            code <<= 1;
        }
        return false;
    }
};

inline bool inflateRaw(const uint8_t *src, size_t srcLen,
                       std::vector<uint8_t> &out, size_t expectedSize) {
    static constexpr uint16_t kLenBase[29] = {
        3, 4, 5, 6, 7, 8, 9, 10, 11, 13, 15, 17, 19, 23, 27, 31,
        35, 43, 51, 59, 67, 83, 99, 115, 131, 163, 195, 227, 258
    };
    static constexpr uint8_t kLenExtra[29] = {
        0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 2, 2, 2, 2,
        3, 3, 3, 3, 4, 4, 4, 4, 5, 5, 5, 5, 0
    };
    static constexpr uint16_t kDistBase[30] = {
        1, 2, 3, 4, 5, 7, 9, 13, 17, 25, 33, 49, 65, 97, 129, 193,
        257, 385, 513, 769, 1025, 1537, 2049, 3073, 4097, 6145, 8193, 12289, 16385, 24577
    };
    static constexpr uint8_t kDistExtra[30] = {
        0, 0, 0, 0, 1, 1, 2, 2, 3, 3, 4, 4, 5, 5, 6, 6,
        7, 7, 8, 8, 9, 9, 10, 10, 11, 11, 12, 12, 13, 13
    };
    static constexpr uint8_t kClOrder[19] = {
        16, 17, 18, 0, 8, 7, 9, 6, 10, 5, 11, 4, 12, 3, 13, 2, 14, 1, 15
    };

    out.clear();
    out.reserve(expectedSize);
    BitReader br{src, srcLen};

    HuffTable fixedLit, fixedDist;
    bool fixedBuilt = false;

    uint32_t bfinal = 0;
    do {
        uint32_t btype = 0;
        if (!br.readBits(1, bfinal) || !br.readBits(2, btype)) return false;

        if (btype == 0) {
            uint8_t hdr[4]{};
            if (!br.readBytesRaw(hdr, 4)) return false;
            uint16_t len = readU16(hdr);
            uint16_t nlen = readU16(hdr + 2);
            if (static_cast<uint16_t>(len ^ 0xFFFFu) != nlen) return false;
            if (len > expectedSize - out.size()) return false;
            size_t oldSz = out.size();
            out.resize(oldSz + len);
            if (len > 0 && !br.readBytesRaw(out.data() + oldSz, len)) return false;
        } else if (btype == 1 || btype == 2) {
            HuffTable dynLit, dynDist;
            const HuffTable *litTab = nullptr;
            const HuffTable *distTab = nullptr;

            if (btype == 1) {
                if (!fixedBuilt) {
                    uint8_t ll[288];
                    for (int i = 0; i <= 143; ++i) ll[i] = 8;
                    for (int i = 144; i <= 255; ++i) ll[i] = 9;
                    for (int i = 256; i <= 279; ++i) ll[i] = 7;
                    for (int i = 280; i <= 287; ++i) ll[i] = 8;
                    uint8_t dl[32];
                    for (int i = 0; i < 32; ++i) dl[i] = 5;
                    if (!fixedLit.build(ll, 288) || !fixedDist.build(dl, 32)) return false;
                    fixedBuilt = true;
                }
                litTab = &fixedLit;
                distTab = &fixedDist;
            } else {
                uint32_t hlit = 0, hdist = 0, hclen = 0;
                if (!br.readBits(5, hlit) || !br.readBits(5, hdist) || !br.readBits(4, hclen)) return false;
                int nLit = static_cast<int>(hlit) + 257;
                int nDist = static_cast<int>(hdist) + 1;
                int nCl = static_cast<int>(hclen) + 4;
                if (nLit > 286 || nDist > 30) return false;

                uint8_t clLens[19]{};
                for (int i = 0; i < nCl; ++i) {
                    uint32_t v = 0;
                    if (!br.readBits(3, v)) return false;
                    clLens[kClOrder[i]] = static_cast<uint8_t>(v);
                }
                HuffTable clTab;
                if (!clTab.build(clLens, 19)) return false;

                uint8_t allLens[286 + 30]{};
                int idx = 0;
                int total = nLit + nDist;
                while (idx < total) {
                    int sym = 0;
                    if (!clTab.decode(br, sym)) return false;
                    if (sym < 16) {
                        allLens[idx++] = static_cast<uint8_t>(sym);
                    } else if (sym == 16) {
                        if (idx == 0) return false;
                        uint32_t extra = 0;
                        if (!br.readBits(2, extra)) return false;
                        int rep = static_cast<int>(extra) + 3;
                        if (idx + rep > total) return false;
                        uint8_t prev = allLens[idx - 1];
                        for (int r = 0; r < rep; ++r) allLens[idx++] = prev;
                    } else if (sym == 17) {
                        uint32_t extra = 0;
                        if (!br.readBits(3, extra)) return false;
                        int rep = static_cast<int>(extra) + 3;
                        if (idx + rep > total) return false;
                        for (int r = 0; r < rep; ++r) allLens[idx++] = 0;
                    } else if (sym == 18) {
                        uint32_t extra = 0;
                        if (!br.readBits(7, extra)) return false;
                        int rep = static_cast<int>(extra) + 11;
                        if (idx + rep > total) return false;
                        for (int r = 0; r < rep; ++r) allLens[idx++] = 0;
                    } else {
                        return false;
                    }
                }
                if (!dynLit.build(allLens, nLit) || !dynDist.build(allLens + nLit, nDist)) return false;
                litTab = &dynLit;
                distTab = &dynDist;
            }

            while (true) {
                int sym = 0;
                if (!litTab->decode(br, sym)) return false;
                if (sym < 256) {
                    if (out.size() >= expectedSize) return false;
                    out.push_back(static_cast<uint8_t>(sym));
                } else if (sym == 256) {
                    break;
                } else {
                    int li = sym - 257;
                    if (li < 0 || li >= 29) return false;
                    uint32_t lenExtra = 0;
                    if (!br.readBits(kLenExtra[li], lenExtra)) return false;
                    size_t matchLen = static_cast<size_t>(kLenBase[li]) + lenExtra;

                    int dsym = 0;
                    if (!distTab->decode(br, dsym) || dsym < 0 || dsym >= 30) return false;
                    uint32_t distExtra = 0;
                    if (!br.readBits(kDistExtra[dsym], distExtra)) return false;
                    size_t dist = static_cast<size_t>(kDistBase[dsym]) + distExtra;

                    if (dist == 0 || dist > out.size() || matchLen > expectedSize - out.size()) return false;
                    size_t srcPos = out.size() - dist;
                    for (size_t k = 0; k < matchLen; ++k) {
                        out.push_back(out[srcPos + k]);
                    }
                }
            }
        } else {
            return false;
        }
    } while (!bfinal);

    return out.size() == expectedSize;
}

struct Entry {
    std::string name;
    uint16_t flags = 0;
    uint32_t rawSize = 0;
    uint32_t compSize = 0;
    uint32_t crc32 = 0;
    const uint8_t *data = nullptr;
};

struct Container {
    std::string tagHex;
    std::vector<Entry> entries;
};

inline Container parseContainer() {
    const uint8_t *begin = lazcpp_embed_payload_start;
    const uint8_t *end = lazcpp_embed_payload_end;
    if (!begin || !end || end <= begin || static_cast<size_t>(end - begin) < 28) {
        throw std::runtime_error("lazcpp_embedded: invalid or empty embedded payload");
    }
    const size_t totalSize = static_cast<size_t>(end - begin);
    if (std::memcmp(begin, "LAZEMB01", 8) != 0) {
        throw std::runtime_error("lazcpp_embedded: bad container magic");
    }
    Container c;
    uint32_t count = readU32(begin + 8);
    if (count == 0 || count > 32) {
        throw std::runtime_error("lazcpp_embedded: invalid entry count");
    }
    c.tagHex.assign(reinterpret_cast<const char *>(begin + 12), 16);

    size_t off = 28;
    c.entries.reserve(count);
    for (uint32_t i = 0; i < count; ++i) {
        if (off + 16 > totalSize) {
            throw std::runtime_error("lazcpp_embedded: truncated entry header");
        }
        Entry e;
        uint16_t nameLen = readU16(begin + off);
        e.flags = readU16(begin + off + 2);
        e.rawSize = readU32(begin + off + 4);
        e.compSize = readU32(begin + off + 8);
        e.crc32 = readU32(begin + off + 12);
        off += 16;

        if (nameLen == 0 || nameLen > totalSize - off || e.compSize > totalSize - off - nameLen) {
            throw std::runtime_error("lazcpp_embedded: truncated entry data");
        }
        e.name.assign(reinterpret_cast<const char *>(begin + off), nameLen);
        off += nameLen;
        e.data = begin + off;
        off += e.compSize;
        c.entries.push_back(std::move(e));
    }
    return c;
}

inline std::vector<uint8_t> decodeEntry(const Entry &e) {
    std::vector<uint8_t> raw;
    if (e.flags & kFlagDeflate) {
        if (!inflateRaw(e.data, e.compSize, raw, e.rawSize)) {
            throw std::runtime_error("lazcpp_embedded: deflate decompression failed for " + e.name);
        }
    } else {
        if (e.compSize != e.rawSize) {
            throw std::runtime_error("lazcpp_embedded: uncompressed size mismatch for " + e.name);
        }
        raw.assign(e.data, e.data + e.compSize);
    }
    if (raw.size() != e.rawSize || crc32Bytes(raw.data(), raw.size()) != e.crc32) {
        throw std::runtime_error("lazcpp_embedded: CRC32 verification failed for " + e.name);
    }
    return raw;
}

#ifdef _WIN32

inline std::wstring utf8ToWide(const std::string &s) {
    if (s.empty()) return std::wstring();
    int n = MultiByteToWideChar(CP_UTF8, 0, s.data(), static_cast<int>(s.size()), nullptr, 0);
    if (n <= 0) return std::wstring();
    std::wstring w(static_cast<size_t>(n), L'\0');
    MultiByteToWideChar(CP_UTF8, 0, s.data(), static_cast<int>(s.size()), &w[0], n);
    return w;
}

inline void ensureDirRecursiveW(const std::wstring &dir) {
    if (dir.empty()) return;
    DWORD attr = GetFileAttributesW(dir.c_str());
    if (attr != INVALID_FILE_ATTRIBUTES && (attr & FILE_ATTRIBUTE_DIRECTORY)) return;
    size_t slash = dir.find_last_of(L"\\/");
    if (slash != std::wstring::npos && slash > 0 && dir[slash - 1] != L':') {
        ensureDirRecursiveW(dir.substr(0, slash));
    }
    CreateDirectoryW(dir.c_str(), nullptr);
}

inline bool verifyDiskFileWin(const std::wstring &path, uint32_t expectedSize, uint32_t expectedCrc) {
    HANDLE fh = CreateFileW(path.c_str(), GENERIC_READ, FILE_SHARE_READ | FILE_SHARE_DELETE,
                            nullptr, OPEN_EXISTING, FILE_ATTRIBUTE_NORMAL, nullptr);
    if (fh == INVALID_HANDLE_VALUE) return false;
    LARGE_INTEGER li{};
    bool ok = false;
    if (GetFileSizeEx(fh, &li) && static_cast<uint64_t>(li.QuadPart) == expectedSize) {
        std::vector<uint8_t> buf(expectedSize);
        size_t done = 0;
        while (done < expectedSize) {
            DWORD chunk = 0;
            DWORD want = static_cast<DWORD>((expectedSize - done > 1048576u) ? 1048576u : (expectedSize - done));
            if (!ReadFile(fh, buf.data() + done, want, &chunk, nullptr) || chunk == 0) break;
            done += chunk;
        }
        if (done == expectedSize && crc32Bytes(buf.data(), buf.size()) == expectedCrc) {
            ok = true;
        }
    }
    CloseHandle(fh);
    return ok;
}

inline bool writeAtomicFileWin(const std::wstring &dst, const std::vector<uint8_t> &bytes, uint32_t expectedCrc) {
    wchar_t suffix[64];
    swprintf(suffix, 64, L".%lu.%lu.tmp",
             static_cast<unsigned long>(GetCurrentProcessId()),
             static_cast<unsigned long>(GetCurrentThreadId()));
    std::wstring tmp = dst + suffix;

    HANDLE fh = CreateFileW(tmp.c_str(), GENERIC_WRITE, 0, nullptr, CREATE_ALWAYS, FILE_ATTRIBUTE_NORMAL, nullptr);
    if (fh == INVALID_HANDLE_VALUE) return false;

    size_t done = 0;
    bool wroteAll = true;
    while (done < bytes.size()) {
        DWORD chunk = 0;
        DWORD want = static_cast<DWORD>((bytes.size() - done > 1048576u) ? 1048576u : (bytes.size() - done));
        if (!WriteFile(fh, bytes.data() + done, want, &chunk, nullptr) || chunk == 0) {
            wroteAll = false;
            break;
        }
        done += chunk;
    }
    CloseHandle(fh);

    if (!wroteAll) {
        DeleteFileW(tmp.c_str());
        return false;
    }
    if (!MoveFileExW(tmp.c_str(), dst.c_str(), MOVEFILE_REPLACE_EXISTING | MOVEFILE_WRITE_THROUGH)) {
        // Another process may have already materialized and loaded dst concurrently.
        DeleteFileW(tmp.c_str());
        return verifyDiskFileWin(dst, static_cast<uint32_t>(bytes.size()), expectedCrc);
    }
    return true;
}

inline std::vector<std::wstring> candidateCacheDirsWin(const std::string &tagHex) {
    std::vector<std::wstring> dirs;
    std::wstring wTag = utf8ToWide(tagHex);
    std::vector<wchar_t> envBuf(32768);
    DWORD n = GetEnvironmentVariableW(L"LAZCPP_EMBED_CACHE_DIR", envBuf.data(), static_cast<DWORD>(envBuf.size()));
    if (n > 0 && n < envBuf.size()) {
        dirs.push_back(std::wstring(envBuf.data(), n) + L"\\" + wTag);
    }
    n = GetEnvironmentVariableW(L"LOCALAPPDATA", envBuf.data(), static_cast<DWORD>(envBuf.size()));
    if (n > 0 && n < envBuf.size()) {
        dirs.push_back(std::wstring(envBuf.data(), n) + L"\\lazcpp-cache\\" + wTag);
    }
    n = GetTempPathW(static_cast<DWORD>(envBuf.size()), envBuf.data());
    if (n > 0 && n < envBuf.size()) {
        std::wstring t(envBuf.data(), n);
        while (!t.empty() && (t.back() == L'\\' || t.back() == L'/')) t.pop_back();
        dirs.push_back(t + L"\\lazcpp-cache\\" + wTag);
    }
    return dirs;
}

inline std::string wideToUtf8(const std::wstring &w) {
    if (w.empty()) return std::string();
    int n = WideCharToMultiByte(CP_UTF8, 0, w.data(), static_cast<int>(w.size()), nullptr, 0, nullptr, nullptr);
    if (n <= 0) return std::string();
    std::string s(static_cast<size_t>(n), '\0');
    WideCharToMultiByte(CP_UTF8, 0, w.data(), static_cast<int>(w.size()), &s[0], n, nullptr, nullptr);
    return s;
}

inline HMODULE loadEmbeddedModule() {
    Container c = parseContainer();
    auto dirs = candidateCacheDirsWin(c.tagHex);
    std::string lastErr = "no writable cache directory";

    for (const auto &dir : dirs) {
        ensureDirRecursiveW(dir);
        bool allReady = true;
        std::wstring primaryPath;
        std::vector<std::wstring> preloadPaths;

        for (const auto &e : c.entries) {
            std::wstring dst = dir + L"\\" + utf8ToWide(e.name);
            if (!verifyDiskFileWin(dst, e.rawSize, e.crc32)) {
                auto raw = decodeEntry(e);
                if (!writeAtomicFileWin(dst, raw, e.crc32)) {
                    allReady = false;
                    lastErr = "failed to write embedded binary to '" + wideToUtf8(dst) +
                              "' (check directory permissions or set LAZCPP_EMBED_CACHE_DIR to an allowlisted directory)";
                    break;
                }
            }
            if (e.flags & kFlagPreload) preloadPaths.push_back(dst);
            if (e.flags & kFlagPrimary) primaryPath = dst;
        }
        if (!allReady || primaryPath.empty()) continue;

        for (const auto &p : preloadPaths) {
            LoadLibraryW(p.c_str());
        }
        HMODULE mod = LoadLibraryW(primaryPath.c_str());
        if (mod) return mod;
        DWORD winErr = GetLastError();
        lastErr = "LoadLibraryW failed for '" + wideToUtf8(primaryPath) + "' (err=" + std::to_string(winErr) +
                  "; if blocked by AppLocker/antivirus policy, set LAZCPP_EMBED_CACHE_DIR to an allowlisted directory or use lazcpp::sdk_import)";
    }
    throw std::runtime_error("lazcpp_embedded: " + lastErr);
}

#else

inline void ensureDirRecursivePosix(const std::string &dir) {
    if (dir.empty()) return;
    struct stat st{};
    if (stat(dir.c_str(), &st) == 0 && S_ISDIR(st.st_mode)) return;
    size_t slash = dir.find_last_of('/');
    if (slash != std::string::npos && slash > 0) {
        ensureDirRecursivePosix(dir.substr(0, slash));
    }
    mkdir(dir.c_str(), 0755);
}

inline bool verifyDiskFilePosix(const std::string &path, uint32_t expectedSize, uint32_t expectedCrc) {
    struct stat st{};
    if (stat(path.c_str(), &st) != 0 || !S_ISREG(st.st_mode) ||
        static_cast<uint64_t>(st.st_size) != expectedSize) {
        return false;
    }
    int fd = open(path.c_str(), O_RDONLY);
    if (fd < 0) return false;
    std::vector<uint8_t> buf(expectedSize);
    size_t done = 0;
    while (done < expectedSize) {
        ssize_t r = read(fd, buf.data() + done, expectedSize - done);
        if (r < 0 && errno == EINTR) continue;
        if (r <= 0) break;
        done += static_cast<size_t>(r);
    }
    close(fd);
    return done == expectedSize && crc32Bytes(buf.data(), buf.size()) == expectedCrc;
}

inline bool writeAtomicFilePosix(const std::string &dst, const std::vector<uint8_t> &bytes, uint32_t expectedCrc) {
    size_t tidHash = std::hash<std::thread::id>{}(std::this_thread::get_id());
    std::string tmp = dst + "." + std::to_string(static_cast<long>(getpid())) + "." +
                      std::to_string(tidHash) + ".tmp";
    int fd = open(tmp.c_str(), O_WRONLY | O_CREAT | O_TRUNC, 0755);
    if (fd < 0) return false;
    size_t done = 0;
    bool ok = true;
    while (done < bytes.size()) {
        ssize_t w = write(fd, bytes.data() + done, bytes.size() - done);
        if (w < 0 && errno == EINTR) continue;
        if (w <= 0) { ok = false; break; }
        done += static_cast<size_t>(w);
    }
    fchmod(fd, 0755);
    close(fd);
    if (!ok) {
        unlink(tmp.c_str());
        return false;
    }
    if (rename(tmp.c_str(), dst.c_str()) != 0) {
        unlink(tmp.c_str());
        return verifyDiskFilePosix(dst, static_cast<uint32_t>(bytes.size()), expectedCrc);
    }
    return true;
}

inline void *tryLoadViaMemfd(const Container &c) {
#if defined(__linux__) && defined(SYS_memfd_create)
    const char *modeEnv = std::getenv("LAZCPP_EMBED_MODE");
    if (modeEnv && std::strcmp(modeEnv, "disk") == 0) return nullptr;

    int dlFlags = RTLD_NOW | RTLD_GLOBAL;
#  ifdef RTLD_NODELETE
    dlFlags |= RTLD_NODELETE;
#  endif

    struct FdGuard {
        std::vector<int> fds;
        ~FdGuard() {
            for (int fd : fds) {
                if (fd >= 0) close(fd);
            }
        }
    } guard;

    auto openMemEntry = [&](const Entry &e) -> void * {
        auto raw = decodeEntry(e);
        int fd = static_cast<int>(syscall(SYS_memfd_create, e.name.c_str(), 1u /* MFD_CLOEXEC */));
        if (fd < 0) return nullptr;
        guard.fds.push_back(fd);
        size_t done = 0;
        while (done < raw.size()) {
            ssize_t w = write(fd, raw.data() + done, raw.size() - done);
            if (w < 0 && errno == EINTR) continue;
            if (w <= 0) return nullptr;
            done += static_cast<size_t>(w);
        }
        std::string fdPath = "/proc/self/fd/" + std::to_string(fd);
        return dlopen(fdPath.c_str(), dlFlags);
    };

    // Preload dependencies (e.g., libQt5Pas.so.1) first so DT_SONAME registers globally.
    // Keep all memfds open until all dlopen calls complete so fd numbers (and /proc/self/fd/N paths) are unique!
    for (const auto &e : c.entries) {
        if (e.flags & kFlagPreload) {
            if (!openMemEntry(e)) return nullptr;
        }
    }
    void *primary = nullptr;
    for (const auto &e : c.entries) {
        if (e.flags & kFlagPrimary) {
            primary = openMemEntry(e);
            break;
        }
    }
    return primary;
#else
    (void)c;
#endif
    return nullptr;
}

inline std::vector<std::string> candidateCacheDirsPosix(const std::string &tagHex) {
    std::vector<std::string> dirs;
    const char *ov = std::getenv("LAZCPP_EMBED_CACHE_DIR");
    if (ov && *ov) {
        dirs.push_back(std::string(ov) + "/" + tagHex);
    }
    const char *xdg = std::getenv("XDG_CACHE_HOME");
    if (xdg && *xdg) {
        dirs.push_back(std::string(xdg) + "/lazcpp/" + tagHex);
    }
    const char *home = std::getenv("HOME");
    if (home && *home) {
#ifdef __APPLE__
        dirs.push_back(std::string(home) + "/Library/Caches/lazcpp/" + tagHex);
#endif
        dirs.push_back(std::string(home) + "/.cache/lazcpp/" + tagHex);
    }
    dirs.push_back("/tmp/lazcpp-" + std::to_string(static_cast<unsigned long>(getuid())) + "/" + tagHex);
    return dirs;
}

inline void *loadEmbeddedModule() {
    Container c = parseContainer();

    // Fast path on Linux: pure-memory memfd_create (zero disk footprint)
    void *memMod = tryLoadViaMemfd(c);
    if (memMod) {
        return memMod;
    }

    int dlFlags = RTLD_NOW | RTLD_GLOBAL;
#ifdef RTLD_NODELETE
    dlFlags |= RTLD_NODELETE;
#endif

    auto dirs = candidateCacheDirsPosix(c.tagHex);
    std::string lastErr = "no writable/executable cache directory (set LAZCPP_EMBED_CACHE_DIR to a writable executable path)";

    for (const auto &dir : dirs) {
        ensureDirRecursivePosix(dir);
        bool allReady = true;
        std::string primaryPath;
        std::vector<std::string> preloadPaths;

        for (const auto &e : c.entries) {
            std::string dst = dir + "/" + e.name;
            if (!verifyDiskFilePosix(dst, e.rawSize, e.crc32)) {
                auto raw = decodeEntry(e);
                if (!writeAtomicFilePosix(dst, raw, e.crc32)) {
                    allReady = false;
                    lastErr = "failed to write embedded runtime library to '" + dst +
                              "' (check permissions/noexec or set LAZCPP_EMBED_CACHE_DIR)";
                    break;
                }
            }
            if (e.flags & kFlagPreload) preloadPaths.push_back(dst);
            if (e.flags & kFlagPrimary) primaryPath = dst;
        }
        if (!allReady || primaryPath.empty()) continue;

        std::string preloadErr;
        for (const auto &p : preloadPaths) {
            dlerror();
            if (!dlopen(p.c_str(), dlFlags)) {
                const char *pe = dlerror();
                if (pe && *pe && preloadErr.empty()) {
                    preloadErr = pe;
                }
            }
        }
        dlerror();
        void *mod = dlopen(primaryPath.c_str(), dlFlags);
        if (mod) return mod;
        const char *err = dlerror();
        std::string primaryErr = err ? std::string(err) : "dlopen failed";
        if (!preloadErr.empty()) {
            lastErr = "dlopen failed for '" + primaryPath + "': " + primaryErr +
                      " (preload failed: " + preloadErr +
                      "; set LAZCPP_EMBED_CACHE_DIR to an executable directory or use lazcpp::sdk_import)";
        } else {
            lastErr = "dlopen failed for '" + primaryPath + "': " + primaryErr +
                      " (set LAZCPP_EMBED_CACHE_DIR to an executable directory or use lazcpp::sdk_import)";
        }
    }
    throw std::runtime_error("lazcpp_embedded: " + lastErr);
}

#endif

} // namespace embed
} // namespace detail
} // namespace laz

#endif // LAZCPP_EMBEDDED_HPP

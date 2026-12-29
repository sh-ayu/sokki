// OS 標準機能への薄い橋渡し。TLS は Blood の未監査実装ではなく WinHTTP を使う。
#include <windows.h>
#include <winhttp.h>
#include <wincred.h>
#include <shellapi.h>
#include <dwmapi.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>

#define MAX_REPLY (16u * 1024u * 1024u)

static wchar_t *widen(const uint8_t *s, size_t n) {
    int len = n ? MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS, (const char *)s, (int)n, NULL, 0) : 0;
    if (n && len <= 0) return NULL;
    wchar_t *w = calloc((size_t)len + 1u, sizeof *w);
    if (w && len) MultiByteToWideChar(CP_UTF8, 0, (const char *)s, (int)n, w, len);
    return w;
}

// 実行ファイルのあるフォルダを UTF-8 で返す。
uint64_t sokki_win_app_dir(uint8_t *out, size_t cap) {
    wchar_t p[MAX_PATH * 4];
    DWORD n = GetModuleFileNameW(NULL, p, sizeof p / sizeof *p);
    while (n && p[n - 1] != L'\\') n--;
    if (n < 2) return 0;
    int len = WideCharToMultiByte(CP_UTF8, 0, p, (int)n - 1, (char *)out, (int)cap, NULL, NULL);
    return len > 0 ? (uint64_t)len : 0;
}

// 枠とタイトルバーを画面の地色に合わせる。古い Windows では無視される。
static COLORREF ground, ink;
static uint32_t backdrop; // 0 は塗り。ほかは DWM_SYSTEMBACKDROP_TYPE の値

// 背景の材質を選べるのは Windows 11 22H2（22621）から。
int32_t sokki_win_materials(void) {
    LONG (WINAPI *version)(OSVERSIONINFOW *) = (LONG (WINAPI *)(OSVERSIONINFOW *))(void *)GetProcAddress(GetModuleHandleW(L"ntdll.dll"), "RtlGetVersion");
    OSVERSIONINFOW v = { .dwOSVersionInfoSize = sizeof v };
    return version && version(&v) == 0 && v.dwBuildNumber >= 22621u;
}

static void dress(HWND h, bool panel) {
    DWORD corner = 2; // DWMWCP_ROUND
    DwmSetWindowAttribute(h, 33, &corner, sizeof corner);
    DwmSetWindowAttribute(h, 34, &ground, sizeof ground);
    DWORD behind = backdrop ? backdrop : 2u;
    DwmSetWindowAttribute(h, 38, &behind, sizeof behind);
    if (panel) return;
    COLORREF caption = backdrop == 2u ? 0xFFFFFFFFu : ground; // Mica だけは OS の既定に戻す。すりガラスは題名が読めなくなるため塗る
    DwmSetWindowAttribute(h, 35, &caption, sizeof caption);
    DwmSetWindowAttribute(h, 36, &ink, sizeof ink);
    if (SendMessageW(h, WM_GETICON, ICON_BIG, 0)) return;
    wchar_t p[MAX_PATH * 4];
    DWORD n = GetModuleFileNameW(NULL, p, sizeof p / sizeof *p - 16);
    while (n && p[n - 1] != L'\\') n--;
    if (!n) return;
    wcscpy(p + n, L"sokki.ico");
    for (int big = 0; big < 2; big++) {
        int px = GetSystemMetrics(big ? SM_CXICON : SM_CXSMICON);
        HANDLE i = LoadImageW(NULL, p, IMAGE_ICON, px, px, LR_LOADFROMFILE);
        if (i) SendMessageW(h, WM_SETICON, big ? ICON_BIG : ICON_SMALL, (LPARAM)i);
    }
}

// 二重起動なら 0。起動済みの方に一覧を開かせる（ホットキー 2 と同じ扱い）。
int32_t sokki_win_single_instance(void) {
    HANDLE h = CreateMutexW(NULL, TRUE, L"Local\\sokki.single-instance");
    if (h && GetLastError() != ERROR_ALREADY_EXISTS) return 1;
    HWND w = FindWindowW(NULL, L"sokki 入力");
    DWORD pid = 0;
    if (w && GetWindowThreadProcessId(w, &pid)) {
        AllowSetForegroundWindow(pid);
        PostMessageW(w, WM_HOTKEY, 2, 0);
    }
    return 0;
}

int32_t sokki_win_open_url(const uint8_t *url, size_t n) {
    if (n < 8 || (memcmp(url, "https://", 8) != 0 && memcmp(url, "http://", 7) != 0)) return 0;
    wchar_t *w = widen(url, n);
    if (!w) return 0;
    INT_PTR r = (INT_PTR)ShellExecuteW(NULL, L"open", w, NULL, NULL, SW_SHOWNORMAL);
    free(w);
    return r > 32;
}

typedef struct { HWND hwnd; const wchar_t *title; } Find;
static BOOL CALLBACK find_window(HWND h, LPARAM lp) {
    Find *f = (Find *)lp;
    DWORD pid = 0;
    wchar_t t[128];
    GetWindowThreadProcessId(h, &pid);
    if (pid == GetCurrentProcessId() && GetWindowTextW(h, t, 128) > 0 && wcscmp(t, f->title) == 0) { f->hwnd = h; return FALSE; }
    return TRUE;
}

static HWND window_titled(const uint8_t *title, size_t n) {
    wchar_t *w = widen(title, n);
    if (!w) return NULL;
    Find f = { NULL, w };
    EnumWindows(find_window, (LPARAM)&f);
    free(w);
    return f.hwnd;
}

// 0xRRGGBB で受け取り、開いている窓にもすぐ反映する。
static COLORREF bgr(uint32_t c) { return RGB(c >> 16 & 255, c >> 8 & 255, c & 255); }
void sokki_win_colors(uint32_t g, uint32_t i, uint32_t kind) {
    static const char capture[] = "sokki 入力", list[] = "sokki";
    ground = bgr(g); ink = bgr(i); backdrop = kind;
    HWND a = window_titled((const uint8_t *)capture, sizeof capture - 1u), b = window_titled((const uint8_t *)list, sizeof list - 1u);
    if (a) dress(a, true);
    if (b) dress(b, false);
}

// ポインターのあるモニターの上から約1/4へ。物理ピクセルで計算し、負座標や混在 DPI でもずれないようにする。
int32_t sokki_win_place(const uint8_t *title, size_t n) {
    HWND h = window_titled(title, n);
    POINT p;
    RECT r;
    MONITORINFO mi = { .cbSize = sizeof mi };
    if (!h || !GetCursorPos(&p) || !GetMonitorInfoW(MonitorFromPoint(p, MONITOR_DEFAULTTONEAREST), &mi)) return 0;
    dress(h, true);
    // 先にモニターを移すと WM_DPICHANGED で大きさが変わるため、移動後の寸法で中央を取り直す。
    for (int i = 0; i < 2; i++) {
        if (!GetWindowRect(h, &r)) return 0;
        LONG w = r.right - r.left;
        LONG x = mi.rcWork.left + (mi.rcWork.right - mi.rcWork.left - w) / 2;
        LONG y = mi.rcWork.top + (mi.rcWork.bottom - mi.rcWork.top) / 4;
        SetWindowPos(h, NULL, x, y, 0, 0, SWP_NOSIZE | SWP_NOZORDER | SWP_NOACTIVATE);
    }
    return 1;
}

static HWND previous;
void sokki_win_remember_focus(void) {
    HWND h = GetForegroundWindow();
    DWORD pid = 0;
    if (h) GetWindowThreadProcessId(h, &pid);
    if (pid != GetCurrentProcessId()) previous = h;
}
void sokki_win_restore_focus(void) {
    if (previous && IsWindow(previous)) SetForegroundWindow(previous);
    previous = NULL;
}
// 前面でキー入力を受けられる状態なら 1。まだ非表示なら 0 を返し、呼び出し側が次の周回で再試行する。
int32_t sokki_win_activate(const uint8_t *title, size_t n) {
    HWND h = window_titled(title, n);
    if (!h || !IsWindowVisible(h)) return 0;
    if (IsIconic(h)) ShowWindow(h, SW_RESTORE);
    if ((GetWindowLongW(h, GWL_EXSTYLE) & WS_EX_TOPMOST) == 0) dress(h, false);
    HWND front = GetForegroundWindow();
    if (front != h && !SetForegroundWindow(h) && front) {
        // 前面化の権利がない場合は、今の前面スレッドと入力状態を一時的に共有して切り替える。
        DWORD other = GetWindowThreadProcessId(front, NULL), self = GetCurrentThreadId();
        if (other && other != self && AttachThreadInput(self, other, TRUE)) {
            BringWindowToTop(h);
            SetForegroundWindow(h);
            AttachThreadInput(self, other, FALSE);
        }
    }
    if (GetForegroundWindow() != h) return 0;
    if (GetFocus() != h) SetFocus(h);
    return 1;
}

// --- 同期 HTTP。1本だけ別スレッドで走らせ、UI はポーリングで受け取る。
enum { IDLE, RUNNING, DONE };
static volatile LONG state = IDLE;
static wchar_t *job_url;
static char *job_body;
static DWORD job_len;
static uint8_t *reply;
static size_t reply_len;
static DWORD reply_status;

static wchar_t *auth_header(void) {
    PCREDENTIALW c = NULL;
    if (!CredReadW(L"sokki", CRED_TYPE_GENERIC, 0, &c)) return NULL;
    size_t chars = c->CredentialBlobSize / sizeof(wchar_t);
    static const wchar_t prefix[] = L"Authorization: Bearer ";
    size_t pre = sizeof prefix / sizeof *prefix - 1u;
    wchar_t *h = calloc(pre + chars + 1u, sizeof *h);
    if (h) {
        memcpy(h, prefix, pre * sizeof *h);
        memcpy(h + pre, c->CredentialBlob, chars * sizeof *h);
    }
    CredFree(c);
    return h;
}

static void run_job(void) {
    URL_COMPONENTS u = { .dwStructSize = sizeof u, .dwHostNameLength = (DWORD)-1, .dwUrlPathLength = (DWORD)-1 };
    HINTERNET s = NULL, c = NULL, r = NULL;
    wchar_t *host = NULL, *auth = auth_header();
    DWORD status = 0, size = sizeof status;
    if (!auth) { status = 401; goto out; }
    if (!WinHttpCrackUrl(job_url, 0, 0, &u)) goto out;
    host = calloc(u.dwHostNameLength + 1u, sizeof *host);
    if (!host) goto out;
    memcpy(host, u.lpszHostName, u.dwHostNameLength * sizeof *host);
    // 平文 HTTP はローカル試験用のループバックだけ許す。
    bool tls = u.nScheme == INTERNET_SCHEME_HTTPS;
    if (!tls && wcscmp(host, L"127.0.0.1") != 0) goto out;
    s = WinHttpOpen(L"sokki", WINHTTP_ACCESS_TYPE_AUTOMATIC_PROXY, NULL, NULL, 0);
    if (!s) goto out;
    WinHttpSetTimeouts(s, 5000, 5000, 15000, 15000);
    DWORD never = WINHTTP_OPTION_REDIRECT_POLICY_NEVER;
    WinHttpSetOption(s, WINHTTP_OPTION_REDIRECT_POLICY, &never, sizeof never);
    c = WinHttpConnect(s, host, u.nPort, 0);
    if (!c) goto out;
    r = WinHttpOpenRequest(c, L"POST", u.lpszUrlPath, NULL, NULL, NULL, tls ? WINHTTP_FLAG_SECURE : 0);
    if (!r || !WinHttpSendRequest(r, auth, (DWORD)-1, job_body, job_len, job_len, 0) || !WinHttpReceiveResponse(r, NULL)) goto out;
    if (!WinHttpQueryHeaders(r, WINHTTP_QUERY_STATUS_CODE | WINHTTP_QUERY_FLAG_NUMBER, NULL, &status, &size, NULL)) goto out;
    for (;;) {
        DWORD avail = 0, got = 0;
        if (!WinHttpQueryDataAvailable(r, &avail)) { status = 0; goto out; }
        if (!avail) break;
        if (reply_len + avail > MAX_REPLY) { status = 0; goto out; }
        uint8_t *grown = realloc(reply, reply_len + avail);
        if (!grown) { status = 0; goto out; }
        reply = grown;
        if (!WinHttpReadData(r, reply + reply_len, avail, &got)) { status = 0; goto out; }
        reply_len += got;
    }
out:
    reply_status = status;
    if (r) WinHttpCloseHandle(r);
    if (c) WinHttpCloseHandle(c);
    if (s) WinHttpCloseHandle(s);
    if (auth) { SecureZeroMemory(auth, wcslen(auth) * sizeof *auth); free(auth); }
    free(host);
}

static DWORD WINAPI worker(LPVOID unused) {
    (void)unused;
    run_job();
    InterlockedExchange(&state, DONE);
    return 0;
}

int32_t sokki_win_post(const uint8_t *url, size_t url_len, const uint8_t *body, size_t body_len) {
    if (InterlockedCompareExchange(&state, IDLE, IDLE) != IDLE || body_len > UINT32_MAX) return 0;
    free(job_url); free(job_body); free(reply);
    reply = NULL; reply_len = 0; reply_status = 0;
    job_url = widen(url, url_len);
    job_body = malloc(body_len ? body_len : 1u);
    if (!job_url || !job_body) return 0;
    memcpy(job_body, body, body_len);
    job_len = (DWORD)body_len;
    InterlockedExchange(&state, RUNNING);
    HANDLE t = CreateThread(NULL, 0, worker, NULL, 0, NULL);
    if (!t) { InterlockedExchange(&state, IDLE); return 0; }
    CloseHandle(t);
    return 1;
}
int32_t sokki_win_post_done(void) { return InterlockedCompareExchange(&state, DONE, DONE) == DONE; }
uint32_t sokki_win_post_status(void) { return reply_status; }
uint64_t sokki_win_post_len(void) { return reply_len; }
void sokki_win_post_take(uint8_t *out, size_t n) {
    if (reply && n) memcpy(out, reply, n < reply_len ? n : reply_len);
    InterlockedExchange(&state, IDLE);
}

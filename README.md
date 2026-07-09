# RemoteTV — LAN remote + air mouse (Flutter client + Python server)

Toolchain (Flutter / Android / JDK) lives in a **separate** repo:
[flutter-android-sdk](https://github.com/fizzy-1111/flutter-android-sdk) → typically `C:\tools\flutter-android-sdk`.

```
RemoteTV/
  client/                 # Flutter Android app
  server/                 # FastAPI + WebSocket + UDP discovery
  activate.ps1            # thin wrapper → flutter-android-sdk
  build-and-install.ps1   # thin wrapper → SDK build script
  connect-phone.ps1       # thin wrapper → SDK scrcpy helper
```

## Prerequisites

1. Clone and bootstrap the SDK once:

```powershell
cd C:\tools
git clone https://github.com/fizzy-1111/flutter-android-sdk.git
cd flutter-android-sdk
.\setup-sdk.ps1
```

2. Optional: `$env:FLUTTER_ANDROID_SDK = 'C:\tools\flutter-android-sdk'`

## Quick start

### 1. Server (PC) — chạy ngầm trong system tray

```powershell
cd C:\tools\RemoteTV\server
.\setup.ps1                 # lần đầu (tạo .venv + cài deps)
.\install-autostart.ps1     # tự chạy khi đăng nhập Windows
# hoặc double-click: start-hidden.vbs / start-hidden.bat
```

- Không hiện cửa sổ / tab CMD.
- Icon **RemoteTV** nằm ở khay hệ thống (mũi tên ^ cạnh đồng hồ) → chuột phải → **Exit** để tắt.
- Log: `server\server.log`
- Debug có console: `.\start.ps1` / `start.bat`
- Tắt autostart: `.\uninstall-autostart.ps1`

### 2. Client (phone)

```powershell
cd C:\tools\RemoteTV
. .\activate.ps1
.\build-and-install.ps1
```

Mở app → bấm **Tìm PC (cùng Wi-Fi)** (hoặc app tự scan lúc mở) → Connected.

Cùng mạng Wi-Fi là đủ; không cần gõ IP thủ công (vẫn nhập tay được nếu muốn).

## Ports

| Service | Port |
|---|---|
| WebSocket control | TCP `8080` (`/ws`) |
| Auto-detect | UDP `18080` |

Cho phép inbound Private network trên Windows Firewall nếu phone không tìm thấy PC.

## Protocol

| Client gửi | Server làm |
|---|---|
| `UP` `DOWN` `LEFT` `RIGHT` | mũi tên |
| `OK` | Enter |
| `BACK` | Backspace |
| `EXIT` | Escape |
| `QUIT` | Đóng app đang focus; Stremio/Kodi force-kill (bỏ qua Playnite) |
| `VOL_UP` `VOL_DOWN` | Volume |
| `SCREEN_OFF` / `SCREEN_ON` | Tắt / bật màn hình (không lock, không sign-out, game vẫn chạy) |
| `FORCE_SHUTDOWN` | Tắt máy ngay, không hỏi lại |
| `0`–`9` | phím số (Kodi channel) |
| `CLICK` `RCLICK` | chuột trái / phải |
| `{"type":"mouse","dx":..,"dy":..}` | `moveRel` |
| UDP `REMOTETV_DISCOVER` | reply `REMOTETV_SERVER` + host/port |

## scrcpy mirror

```powershell
.\connect-phone.ps1
```

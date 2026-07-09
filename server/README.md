# RemoteTV Server (Windows)

Lightweight FastAPI + WebSocket server that injects keyboard / mouse input
via **pydirectinput** (works with fullscreen apps like Playnite).

## Setup (once)

Tạo **venv riêng** trong `server\.venv` — không cài package vào Python hệ thống.

```powershell
cd C:\tools\RemoteTV\server
.\setup.ps1
```

`start.ps1` / `start-hidden.*` chỉ chạy `.venv\Scripts\python(w).exe`. Nếu chưa có venv sẽ báo lỗi (không fallback system Python).

## Run

Nhanh nhất: double-click `start.bat` (hiện console + IP).

| File | Cách dùng |
|---|---|
| `start.bat` | Double-click — console hiện IP |
| `start-hidden.bat` / `start-hidden.vbs` | Chạy ẩn, không cửa sổ |
| `.\start.ps1` | PowerShell (tương đương start.bat) |

## Phone connection (auto-detect)

Server lắng nghe:

- TCP `8080` — WebSocket `/ws`
- UDP `18080` — discovery (`REMOTETV_DISCOVER` → reply host/port)

Phone cùng Wi-Fi bấm **Tìm PC** (hoặc app tự scan lúc mở). Vẫn có thể nhập tay `IP:8080`.

## Protocol

**Keys** (plain string or JSON):

```
UP | DOWN | LEFT | RIGHT | OK | BACK | EXIT
{"type":"key","command":"OK"}
```

**Air mouse**:

```json
{"type":"mouse","dx":12.5,"dy":-3.0}
```

## Firewall

Allow inbound TCP **8080** and UDP **18080** on Private networks if the phone cannot connect / discover.

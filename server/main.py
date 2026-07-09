"""
RemoteTV Server — lightweight WebSocket control for Windows PC.

Receives D-pad / key commands and air-mouse deltas from the Flutter client,
then injects keyboard / mouse input via pydirectinput (DirectInput — works
with fullscreen apps such as Playnite).

Run (visible console):
    python main.py

Run hidden (no CMD window):
    pythonw main.py
    # or double-click start-hidden.vbs
"""

from __future__ import annotations

import json
import logging
import os
import socket
import subprocess
import sys
import threading
import time
from ctypes import byref, create_unicode_buffer, windll
from ctypes.wintypes import DWORD, HANDLE, HWND, MAX_PATH
from typing import Any

import pydirectinput
import uvicorn
from fastapi import FastAPI, WebSocket, WebSocketDisconnect
from fastapi.responses import PlainTextResponse

# Fail-fast key presses; relative mouse moves feel snappier for air mouse.
pydirectinput.FAILSAFE = False
pydirectinput.PAUSE = 0

HOST = "0.0.0.0"
PORT = 8080
DISCOVERY_PORT = 18080
DISCOVERY_MAGIC = "REMOTETV_DISCOVER"
DISCOVERY_REPLY_TYPE = "REMOTETV_SERVER"

# Multimedia volume keys (not in pydirectinput mapping).
VK_VOLUME_MUTE = 0xAD
VK_VOLUME_DOWN = 0xAE
VK_VOLUME_UP = 0xAF
KEYEVENTF_EXTENDEDKEY = 0x0001
KEYEVENTF_KEYUP = 0x0002

PROCESS_QUERY_LIMITED_INFORMATION = 0x1000
PROCESS_TERMINATE = 0x0001

# Never quit these foreground apps (Playnite launcher / shell).
PROTECTED_PROCESS_NAMES = {
    "playnite",
    "playnite.desktopapp",
    "playnite.fullscreenapp",
    "playniteui",
}

# Apps that often ignore WM_CLOSE / Alt+F4 and stay in tray — force-kill.
FORCE_KILL_PREFIXES = (
    "stremio",
    "kodi",
)

KEY_MAP: dict[str, str] = {
    "UP": "up",
    "DOWN": "down",
    "LEFT": "left",
    "RIGHT": "right",
    "OK": "enter",
    "BACK": "backspace",
    "EXIT": "esc",
    # Digits for future Kodi channel entry
    "0": "0",
    "1": "1",
    "2": "2",
    "3": "3",
    "4": "4",
    "5": "5",
    "6": "6",
    "7": "7",
    "8": "8",
    "9": "9",
}


def _press_vk(vk: int) -> None:
    """Send a virtual-key press/release (volume / media keys)."""
    # keybd_event is simpler and reliable for VK_VOLUME_* on Windows.
    user32 = windll.user32
    user32.keybd_event(vk, 0, KEYEVENTF_EXTENDEDKEY, 0)
    user32.keybd_event(vk, 0, KEYEVENTF_EXTENDEDKEY | KEYEVENTF_KEYUP, 0)


def handle_volume(command: str) -> bool:
    upper = command.upper()
    if upper in ("VOL_UP", "VOLUME_UP"):
        _press_vk(VK_VOLUME_UP)
        return True
    if upper in ("VOL_DOWN", "VOLUME_DOWN"):
        _press_vk(VK_VOLUME_DOWN)
        return True
    if upper in ("VOL_MUTE", "VOLUME_MUTE", "MUTE"):
        _press_vk(VK_VOLUME_MUTE)
        return True
    return False


def get_foreground_info() -> tuple[str | None, int, int]:
    """Return (process_stem, hwnd, pid) for the focused window."""
    user32 = windll.user32
    kernel32 = windll.kernel32
    hwnd = int(user32.GetForegroundWindow() or 0)
    if not hwnd:
        return None, 0, 0

    pid = DWORD(0)
    user32.GetWindowThreadProcessId(hwnd, byref(pid))
    if pid.value == 0:
        return None, hwnd, 0

    handle: HANDLE = kernel32.OpenProcess(
        PROCESS_QUERY_LIMITED_INFORMATION, False, pid.value
    )
    if not handle:
        return None, hwnd, int(pid.value)
    try:
        buf = create_unicode_buffer(MAX_PATH)
        size = DWORD(MAX_PATH)
        ok = kernel32.QueryFullProcessImageNameW(handle, 0, buf, byref(size))
        if not ok:
            return None, hwnd, int(pid.value)
        name = os.path.splitext(os.path.basename(buf.value))[0].lower()
        return name, hwnd, int(pid.value)
    finally:
        kernel32.CloseHandle(handle)


def get_foreground_process_name() -> str | None:
    name, _, _ = get_foreground_info()
    return name


def is_protected_app(process_name: str | None) -> bool:
    if not process_name:
        return False
    if process_name in PROTECTED_PROCESS_NAMES:
        return True
    # Catch variants like Playnite.Something
    return process_name.startswith("playnite")


def _send_alt_f4() -> None:
    """Alt+F4 via keybd_event (pydirectinput has no hotkey)."""
    user32 = windll.user32
    vk_alt, vk_f4 = 0x12, 0x73
    user32.keybd_event(vk_alt, 0, 0, 0)
    user32.keybd_event(vk_f4, 0, 0, 0)
    user32.keybd_event(vk_f4, 0, KEYEVENTF_KEYUP, 0)
    user32.keybd_event(vk_alt, 0, KEYEVENTF_KEYUP, 0)


def _process_still_running(pid: int) -> bool:
    if pid <= 0:
        return False
    handle = windll.kernel32.OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, False, pid)
    if not handle:
        return False
    windll.kernel32.CloseHandle(handle)
    return True


def _terminate_pid(pid: int) -> bool:
    if pid <= 0:
        return False
    handle = windll.kernel32.OpenProcess(PROCESS_TERMINATE, False, pid)
    if not handle:
        return False
    try:
        return bool(windll.kernel32.TerminateProcess(handle, 1))
    finally:
        windll.kernel32.CloseHandle(handle)


def _taskkill_by_name(process_name: str) -> None:
    """Kill all processes whose image name matches stem* (e.g. stremio*)."""
    stem = process_name.strip().lower()
    if not stem or is_protected_app(stem):
        return
    # Kill exact + common child variants (stremio-shell-ng, stremio.exe, …)
    patterns = {f"{stem}.exe", f"{stem}*"}
    if "-" in stem:
        patterns.add(f"{stem.split('-')[0]}*.exe")
    for pattern in patterns:
        try:
            subprocess.run(
                ["taskkill", "/F", "/IM", pattern, "/T"],
                capture_output=True,
                text=True,
                check=False,
                creationflags=subprocess.CREATE_NO_WINDOW,
            )
        except OSError:
            log.exception("taskkill failed for %s", pattern)


def _should_force_kill(process_name: str | None) -> bool:
    if not process_name:
        return True
    lower = process_name.lower()
    return any(lower.startswith(prefix) for prefix in FORCE_KILL_PREFIXES)


def handle_quit_app() -> None:
    """Close foreground app; force-kill tray apps like Stremio. Never quit Playnite."""
    name, hwnd, pid = get_foreground_info()
    if is_protected_app(name):
        log.info("QUIT skipped — foreground is Playnite (%s)", name)
        return

    if hwnd:
        WM_CLOSE = 0x0010
        if windll.user32.PostMessageW(hwnd, WM_CLOSE, 0, 0):
            log.info("QUIT WM_CLOSE -> %s (hwnd=%s pid=%s)", name, hwnd, pid)

    _send_alt_f4()
    log.info("QUIT Alt+F4 -> %s (hwnd=%s pid=%s)", name or "unknown", hwnd, pid)

    # Stremio / similar apps often just hide to tray on close — force kill.
    if _should_force_kill(name):
        time.sleep(0.35)
        killed = False
        if pid and _process_still_running(pid):
            killed = _terminate_pid(pid)
            log.info("QUIT TerminateProcess pid=%s ok=%s (%s)", pid, killed, name)
        if name:
            _taskkill_by_name(name)
            log.info("QUIT taskkill by name -> %s", name)


def _set_monitors_power(power_off: bool) -> None:
    """Power monitors on/off only — no lock, no sleep, no sign-out.

    Must NOT use HWND_BROADCAST: that can lock the workstation / force
    re-auth and interrupt fullscreen games. Create a temporary owned
    window and run SC_MONITORPOWER through DefWindowProc.
    """
    user32 = windll.user32
    WM_SYSCOMMAND = 0x0112
    SC_MONITORPOWER = 0xF170
    lparam = 2 if power_off else -1

    hwnd = user32.CreateWindowExW(
        0,
        "Static",
        "RemoteTVMonitorHelper",
        0,
        0,
        0,
        0,
        0,
        0,
        0,
        0,
        0,
    )
    if not hwnd:
        raise OSError("CreateWindowExW failed for monitor power helper")
    try:
        # DefWindowProc is what actually powers the displays.
        result = user32.DefWindowProcW(hwnd, WM_SYSCOMMAND, SC_MONITORPOWER, lparam)
        log.info(
            "monitor power %s via DefWindowProc -> %s",
            "OFF" if power_off else "ON",
            result,
        )
    finally:
        user32.DestroyWindow(hwnd)


def handle_screen_off() -> None:
    """Turn off all monitors. PC + games keep running; no lock / sign-out."""
    _set_monitors_power(True)
    log.info("SCREEN_OFF — monitors off (session + apps kept running)")


def handle_screen_on() -> None:
    """Wake monitors with a tiny mouse nudge (no lock / sign-out)."""
    # SC_MONITORPOWER -1 is unreliable; input activity wakes displays.
    try:
        pydirectinput.moveRel(1, 0, relative=True)
        pydirectinput.moveRel(-1, 0, relative=True)
    except Exception:
        log.exception("SCREEN_ON mouse nudge failed")
        _set_monitors_power(False)
    log.info("SCREEN_ON — monitors woken (session kept)")


def handle_force_shutdown() -> None:
    """Force shutdown immediately, no confirmation dialog."""
    log.warning("FORCE_SHUTDOWN — shutting down Windows now")
    subprocess.run(
        ["shutdown", "/s", "/f", "/t", "0"],
        capture_output=True,
        text=True,
        check=False,
        creationflags=subprocess.CREATE_NO_WINDOW,
    )


logging.basicConfig(
    level=logging.INFO,
    format="%(asctime)s [%(levelname)s] %(message)s",
    datefmt="%H:%M:%S",
    stream=sys.stdout,
)
log = logging.getLogger("remotetv")

app = FastAPI(title="RemoteTV Server", version="1.0.0")


def get_lan_ip() -> str:
    """Best-effort LAN IPv4 (not 127.0.0.1)."""
    try:
        with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as s:
            s.connect(("8.8.8.8", 80))
            return s.getsockname()[0]
    except OSError:
        pass
    try:
        return socket.gethostbyname(socket.gethostname())
    except OSError:
        return "127.0.0.1"


def handle_key(command: str) -> None:
    cmd = command.strip()
    upper = cmd.upper()
    if upper in ("CLICK", "LCLICK", "LEFT_CLICK"):
        pydirectinput.click()
        log.debug("Mouse: left click")
        return
    if upper in ("RCLICK", "RIGHT_CLICK"):
        pydirectinput.rightClick()
        log.debug("Mouse: right click")
        return
    if handle_volume(cmd):
        log.debug("Volume: %s", upper)
        return
    if upper in ("QUIT", "QUIT_APP", "CLOSE_APP"):
        handle_quit_app()
        return
    if upper in ("SCREEN_OFF", "MONITOR_OFF", "DISPLAY_OFF"):
        handle_screen_off()
        return
    if upper in ("SCREEN_ON", "MONITOR_ON", "DISPLAY_ON"):
        handle_screen_on()
        return
    if upper in ("FORCE_SHUTDOWN", "SHUTDOWN", "POWER_OFF"):
        handle_force_shutdown()
        return

    # Digits keep original char; other commands use uppercase map keys.
    key = KEY_MAP.get(cmd) or KEY_MAP.get(upper)
    if not key:
        log.warning("Unknown key command: %s", command)
        return
    pydirectinput.press(key)
    log.debug("Key: %s -> %s", command, key)


def handle_mouse(dx: float, dy: float) -> None:
    # pydirectinput.moveRel expects ints; round for sub-pixel gyro noise.
    ix, iy = int(round(dx)), int(round(dy))
    if ix == 0 and iy == 0:
        return
    pydirectinput.moveRel(ix, iy, relative=True)


def dispatch(payload: Any) -> None:
    """Accept plain string keys or JSON mouse / key messages."""
    if isinstance(payload, str):
        text = payload.strip()
        if not text:
            return
        # Try JSON first (air mouse / structured messages).
        if text.startswith("{"):
            try:
                data = json.loads(text)
            except json.JSONDecodeError:
                handle_key(text)
                return
            dispatch(data)
            return
        handle_key(text)
        return

    if not isinstance(payload, dict):
        return

    msg_type = str(payload.get("type", "")).lower()
    if msg_type in ("key", "command", ""):
        cmd = payload.get("command") or payload.get("key") or payload.get("cmd")
        if isinstance(cmd, str) and cmd.strip():
            handle_key(cmd.strip())
            return

    if msg_type in ("mouse", "move", "airmouse", "air_mouse"):
        dx = float(payload.get("dx", 0))
        dy = float(payload.get("dy", 0))
        handle_mouse(dx, dy)
        return

    # Bare {dx, dy} without type
    if "dx" in payload or "dy" in payload:
        handle_mouse(float(payload.get("dx", 0)), float(payload.get("dy", 0)))


@app.get("/", response_class=PlainTextResponse)
async def root() -> str:
    ip = get_lan_ip()
    return (
        f"RemoteTV Server OK\n"
        f"WebSocket: ws://{ip}:{PORT}/ws\n"
        f"Enter that host:port in the phone app.\n"
    )


@app.get("/health", response_class=PlainTextResponse)
async def health() -> str:
    return "ok"


@app.get("/discover")
async def discover_http() -> dict[str, Any]:
    """HTTP fallback for clients that already know the IP."""
    ip = get_lan_ip()
    return {
        "type": DISCOVERY_REPLY_TYPE,
        "name": "RemoteTV",
        "host": ip,
        "port": PORT,
        "ws": f"ws://{ip}:{PORT}/ws",
    }


def _discovery_payload(ip: str) -> bytes:
    return json.dumps(
        {
            "type": DISCOVERY_REPLY_TYPE,
            "name": "RemoteTV",
            "host": ip,
            "port": PORT,
            "ws": f"ws://{ip}:{PORT}/ws",
        }
    ).encode("utf-8")


def discovery_loop(stop_event: threading.Event) -> None:
    """UDP beacon: answer phone broadcasts on the LAN (same Wi-Fi)."""
    sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
    sock.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
    sock.setsockopt(socket.SOL_SOCKET, socket.SO_BROADCAST, 1)
    sock.bind((HOST, DISCOVERY_PORT))
    sock.settimeout(1.0)
    log.info("UDP discovery listening on 0.0.0.0:%s", DISCOVERY_PORT)

    while not stop_event.is_set():
        try:
            data, addr = sock.recvfrom(2048)
        except socket.timeout:
            continue
        except OSError:
            if stop_event.is_set():
                break
            continue

        text = data.decode("utf-8", errors="ignore").strip()
        if DISCOVERY_MAGIC not in text:
            continue

        ip = get_lan_ip()
        reply = _discovery_payload(ip)
        try:
            sock.sendto(reply, addr)
            log.info("Discovery reply -> %s (%s:%s)", addr, ip, PORT)
        except OSError:
            log.exception("Failed to send discovery reply to %s", addr)

    sock.close()
    log.info("UDP discovery stopped")


@app.websocket("/ws")
async def websocket_endpoint(websocket: WebSocket) -> None:
    await websocket.accept()
    peer = websocket.client
    log.info("Client connected: %s", peer)
    try:
        await websocket.send_text(json.dumps({"type": "hello", "ok": True}))
        while True:
            message = await websocket.receive()
            if message.get("type") == "websocket.disconnect":
                break
            text = message.get("text")
            raw = message.get("bytes")
            if text is not None:
                try:
                    dispatch(text)
                except Exception:
                    log.exception("Failed to handle message: %r", text)
            elif raw is not None:
                try:
                    dispatch(raw.decode("utf-8", errors="ignore"))
                except Exception:
                    log.exception("Failed to handle binary message")
    except WebSocketDisconnect:
        log.info("Client disconnected: %s", peer)
    except Exception:
        log.exception("WebSocket error from %s", peer)
    finally:
        log.info("Connection closed: %s", peer)


def main() -> None:
    ip = get_lan_ip()
    banner = f"""
================================================
  RemoteTV Server
  LAN IP      : {ip}
  WS Port     : {PORT}
  Discover    : UDP {DISCOVERY_PORT} (auto-detect)
  Phone       : {ip}:{PORT}
  WS URL      : ws://{ip}:{PORT}/ws
================================================
  Phone app can tap "Tìm PC" on the same Wi-Fi.
"""
    print(banner, flush=True)

    stop_event = threading.Event()
    discovery_thread = threading.Thread(
        target=discovery_loop,
        args=(stop_event,),
        name="remotetv-discovery",
        daemon=True,
    )
    discovery_thread.start()

    log.info("Listening on 0.0.0.0:%s (LAN %s)", PORT, ip)
    try:
        uvicorn.run(app, host=HOST, port=PORT, log_level="info", access_log=False)
    finally:
        stop_event.set()
        discovery_thread.join(timeout=2)


if __name__ == "__main__":
    main()

"""
RemoteTV system-tray host — no console window.

Double-click start-hidden.vbs / start-hidden.bat, or use Windows Startup.
Right-click the tray icon → Exit to stop the server.
"""

from __future__ import annotations

import asyncio
import ctypes
import logging
import os
import sys
import threading
from pathlib import Path

ROOT = Path(__file__).resolve().parent
os.chdir(ROOT)
if str(ROOT) not in sys.path:
    sys.path.insert(0, str(ROOT))

LOG_FILE = ROOT / "server.log"

# pythonw.exe has no console — stdout/stderr are None; uvicorn logging needs them.
if sys.stdout is None or sys.stderr is None:
    _log_fp = open(LOG_FILE, "a", encoding="utf-8", buffering=1)
    if sys.stdout is None:
        sys.stdout = _log_fp
    if sys.stderr is None:
        sys.stderr = _log_fp

logging.basicConfig(
    level=logging.INFO,
    format="%(asctime)s %(levelname)s %(name)s: %(message)s",
    handlers=[logging.FileHandler(LOG_FILE, encoding="utf-8")],
    force=True,
)
log = logging.getLogger("remotetv.tray")

ERROR_ALREADY_EXISTS = 183
_MUTEX_NAME = "Local\\RemoteTVServerSingleInstance"
_uvicorn_server = None
_mutex_handle = None


def _acquire_single_instance() -> bool:
    """Return False if another RemoteTV tray/server is already running."""
    global _mutex_handle
    kernel32 = ctypes.windll.kernel32
    handle = kernel32.CreateMutexW(None, True, _MUTEX_NAME)
    if not handle:
        return False
    if kernel32.GetLastError() == ERROR_ALREADY_EXISTS:
        kernel32.CloseHandle(handle)
        return False
    _mutex_handle = handle
    return True


def _make_icon():
    from PIL import Image, ImageDraw

    size = 64
    img = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    draw = ImageDraw.Draw(img)
    draw.rounded_rectangle([6, 10, 58, 42], radius=5, fill=(37, 99, 235, 255))
    draw.rectangle([18, 16, 46, 34], fill=(15, 23, 42, 255))
    draw.rectangle([28, 42, 36, 50], fill=(148, 163, 184, 255))
    draw.rectangle([18, 50, 46, 54], fill=(100, 116, 139, 255))
    return img


def _run_server(stop_event: threading.Event, ready: threading.Event) -> None:
    """Run uvicorn in this thread with its own asyncio loop (required on Windows)."""
    global _uvicorn_server
    try:
        import uvicorn

        from main import HOST, PORT, app, discovery_loop, get_lan_ip

        loop = asyncio.new_event_loop()
        asyncio.set_event_loop(loop)

        discovery = threading.Thread(
            target=discovery_loop,
            args=(stop_event,),
            name="remotetv-discovery",
            daemon=True,
        )
        discovery.start()

        ip = get_lan_ip()
        config = uvicorn.Config(
            app,
            host=HOST,
            port=PORT,
            log_level="info",
            access_log=False,
            loop="asyncio",
            log_config=None,
            use_colors=False,
        )
        server = uvicorn.Server(config)
        server.install_signal_handlers = False
        _uvicorn_server = server

        async def _serve() -> None:
            await server.serve()

        log.info("WebSocket listening on 0.0.0.0:%s (LAN %s)", PORT, ip)
        ready.set()
        loop.run_until_complete(_serve())
    except Exception:
        log.exception("Server thread crashed")
        ready.set()
    finally:
        stop_event.set()
        _uvicorn_server = None
        log.info("Server stopped")


def _request_shutdown() -> None:
    global _uvicorn_server
    if _uvicorn_server is not None:
        _uvicorn_server.should_exit = True


def main() -> None:
    if not _acquire_single_instance():
        log.warning("RemoteTV already running — exiting duplicate")
        return

    import pystray
    from pystray import MenuItem as Item

    stop_event = threading.Event()
    ready = threading.Event()
    server_thread = threading.Thread(
        target=_run_server,
        args=(stop_event, ready),
        name="remotetv-uvicorn",
        daemon=True,
    )
    server_thread.start()
    if not ready.wait(timeout=8):
        log.error("Server failed to become ready in time")

    def on_exit(icon: pystray.Icon, _item: object) -> None:
        log.info("Exit from tray menu")
        _request_shutdown()
        icon.stop()

    icon = pystray.Icon(
        "RemoteTV",
        _make_icon(),
        "RemoteTV Server",
        menu=pystray.Menu(
            Item("RemoteTV dang chay", None, enabled=False),
            Item("Exit", on_exit),
        ),
    )
    log.info("Tray icon started — Exit from system tray to stop")
    icon.run()

    _request_shutdown()
    stop_event.set()
    server_thread.join(timeout=5)
    log.info("Tray exited")


if __name__ == "__main__":
    main()

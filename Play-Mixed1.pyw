"""Launch Civ VI with the verified test mod, or attach at the main menu."""
import ctypes
import os
import subprocess
import sys
import traceback
from pathlib import Path
from contextlib import redirect_stdout, redirect_stderr

def running():
    command = "if (Get-Process -Name CivilizationVI,CivilizationVI_DX12 -ErrorAction SilentlyContinue) { 'running' } else { 'idle' }"
    shell = Path(os.environ["SystemRoot"]) / "System32/WindowsPowerShell/v1.0/powershell.exe"
    state = subprocess.check_output([str(shell), "-NoProfile", "-NonInteractive", "-Command", command],
                                   creationflags=subprocess.CREATE_NO_WINDOW).strip()
    if state not in (b"running", b"idle"):
        raise RuntimeError("Cannot detect Civ VI")
    return state == b"running"
def play():
    from deploy_mixed1 import deploy, target, logs, watch, root
    log = logs / "Lua.log"
    baseline = log.read_bytes() if log.exists() else b""
    deploy(target)
    print("Mixed1 文件已校验。请进入第一回合测试地图。", flush=True)
    if not running():
        os.startfile("steam://rungameid/289070")
    watch(logs, root / "snapshot", baseline)

if __name__ == "__main__":
    kernel = ctypes.WinDLL("kernel32", use_last_error=True)
    kernel.CreateMutexW.restype = ctypes.c_void_p
    mutex = kernel.CreateMutexW(None, False, "Local\\VillageLabMixed1")
    if ctypes.get_last_error() == 183:
        sys.exit(0)
    status = Path(__file__).with_name("Mixed1-status.log")
    with status.open("w", encoding="utf-8-sig", buffering=1) as stream:
        with redirect_stdout(stream), redirect_stderr(stream):
            try:
                play()
            except Exception as exc:
                traceback.print_exc()
                ctypes.windll.user32.MessageBoxW(None, str(exc)+"\n"+str(status), "Mixed1", 0x40)


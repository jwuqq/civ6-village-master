"""Install Mixed1 over the known Auto2 build and capture one new test run."""
from pathlib import Path
from contextlib import contextmanager
from uuid import uuid4
from shutil import rmtree
from datetime import datetime
import subprocess
import sys
import time
from mixed_report import parse
from lab import logs, root

source = root / "Mod/VillageLens"
target = Path.home() / "Documents/My Games/Sid Meier's Civilization VI/Mods/VillageLens"


@contextmanager
def staging(dest):
    folder = dest / ("VL-" + uuid4().hex)
    folder.mkdir()
    try:
        yield folder
    finally:
        rmtree(folder)


def deploy(dest):
    changes = {}
    for file in source.iterdir():
        if not file.is_file():
            continue
        path = dest / file.name
        old, new = path.read_bytes(), file.read_bytes()
        if old == new:
            continue
        backup = root / ("auto2-" + file.name + ".bak")
        if not backup.exists() or backup.read_bytes() != old:
            raise RuntimeError(f"Unknown version: {path}")
        changes[path] = old, new
    if not changes:
        return
    with staging(dest) as folder:
        tmp = Path(folder)
        for path, (old, new) in changes.items():
            (tmp / path.name).write_bytes(new)
            (tmp / (path.name + ".old")).write_bytes(old)
        done = []
        try:
            for path, (old, new) in changes.items():
                if path.read_bytes() != old:
                    raise RuntimeError(f"Concurrent edit: {path}")
                (tmp / path.name).replace(path)
                done.append(path)
                if path.read_bytes() != new:
                    raise RuntimeError(f"Verification failed: {path}")
        except BaseException:
            for path in reversed(done):
                (tmp / (path.name + ".old")).replace(path)
            raise


def summarize(run):
    rows = run["rows"]
    scored = [r for r in rows if r["result"] in ("hit", "miss")]
    conditions = ["no_city"]*2 + ["city"]*2 + ["after_warrior"]*2
    changes = [e[0] for e in run["changes"]]
    valid = (run["status"] == "complete" and len(scored) == 6
             and [r["condition"] for r in rows] == conditions
             and [r["step"] for r in rows] == list("123456")
             and len({(r["x"], r["y"]) for r in rows}) == 6
             and [c for c in changes if c in ("CITY", "DETOUR")] == ["CITY", "DETOUR"])
    hits = sum(r["result"] == "hit" for r in scored)
    return f"Mixed1 {'完整' if valid else '条件不完整'}  {run['status']}  命中 {hits}/{len(scored)}"


def watch(folder, output, baseline):
    log = folder / "Lua.log"
    print("Mixed1 verified. Load the turn 1 Village Range save. Waiting up to 30 minutes.", flush=True)
    last = None
    for _ in range(1800):
        time.sleep(1)
        try:
            data = log.read_bytes()
        except (FileNotFoundError, PermissionError):
            continue
        fresh = data.removeprefix(baseline).decode("utf-8", "replace")
        if "VL|UI ready|mixed1" not in fresh:
            if "VL|UI ready" in fresh and last is None:
                print("Old UI detected. Reload the test save from the main menu.", flush=True)
                last = "old"
            continue
        lines = fresh[:fresh.rfind("\n")+1].splitlines()
        events = [s for s in lines if "VL|" in s]
        if events and events[-1] != last:
            last = events[-1]
            print(last, flush=True)
        runs = parse(lines)
        if not runs or runs[-1]["status"] == "interrupted":
            continue
        out = output / datetime.now().strftime("Mixed1-%Y%m%d-%H%M%S-%f")
        out.mkdir(parents=True)
        (out / "Lua.log").write_text(fresh, encoding="utf-8")
        (out / "Lua-full.log").write_bytes(data)
        try:
            (out / "RandCalls.csv").write_bytes((folder / "RandCalls.csv").read_bytes())
        except OSError as error:
            print(error)
        print(out, flush=True)
        subprocess.run([sys.executable, root / "mixed_report.py", out / "Lua.log",
                        "--csv", out / "results.csv"], check=True, stdout=sys.stdout,
                       stderr=sys.stderr)
        result = summarize(runs[-1])
        (out / "summary.txt").write_text(result, encoding="utf-8-sig")
        print(result, flush=True)
        return result
    raise TimeoutError("No finished Mixed1 run. Check Lua.log for VL|WAIT.")


if __name__ == "__main__":
    deploy(target)
    log = logs / "Lua.log"
    watch(logs, root / "snapshot", log.read_bytes() if log.exists() else b"")

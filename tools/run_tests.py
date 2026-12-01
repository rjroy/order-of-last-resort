#!/usr/bin/env python3
"""Run the checkout's automated regressions, keeping a log for every entry."""

import argparse
from collections import Counter
import importlib.util
from dataclasses import dataclass
from functools import lru_cache
import json
import os
from pathlib import Path
import re
import shlex
import shutil
import signal
import subprocess
import sys
import tempfile


ROOT = Path(__file__).resolve().parent.parent
GAME = ROOT / "games/company-of-unlikely-heroes"
LOCAL = ROOT / ".lore/local"
SERIOUS_GODOT_ERROR = re.compile(
    r"(?im)^\s*(?:SCRIPT ERROR:|Parse Error:|Assertion failed:|FAIL:|ERROR: FAIL:|"
    r"ERROR: Failed to load script)"
)
GODOT_SKIP = re.compile(r"(?m)^\s*SKIP:\s")
UNITTEST_SKIP = re.compile(r"(?m)^OK\s*\([^)]*\bskipped=[1-9]\d*\b")
STOCK_ERROR = re.compile(r"(?m)^(?:ERROR:|SCRIPT ERROR:|FAIL:|.*Parse Error:)")
DISPLAY_ERROR = re.compile(
    r"(?i)(cannot open (?:x11 )?display|unable to open (?:x11 )?display|"
    r"failed to open (?:x11 )?display|unable to create display server|"
    r"can't open display|xvfb-run: error|no display server|"
    r"cannot connect to (?:the )?x server)"
)
OUTPUT_TESTS = {
    "archer_release_scene_test.gd", "archer_projectile_scene_test.gd",
    "ferryman_adventure_scene_test.gd", "ferryman_impact_geometry_scene_test.gd",
    "ferryman_rescue_scene_test.gd", "harpooner_rescue_scene_test.gd",
    "stock_cast_mission_test.gd",
}
SELF_TESTS = (
    GAME / "tools/review_guild_book.py",
    GAME / "assets-source/stock-mission-props/build_art.py",
    GAME / "assets-source/stock-mission-props/build_pen_fence.py",
)


@dataclass(frozen=True)
class Entry:
    path: Path
    kind: str
    args: tuple = ()
    problem: str = ""

    @property
    def name(self):
        suffix = " " + " ".join(self.args) if self.args else ""
        return self.path.relative_to(ROOT).as_posix() + suffix


def files():
    for directory, names, filenames in os.walk(ROOT):
        names[:] = sorted(n for n in names if not n.startswith(".") and n not in {
            "__pycache__", "node_modules", "venv", "build", "dist",
        })
        for name in sorted(filenames):
            yield Path(directory) / name


def mission_ids():
    content = GAME / "content"
    catalog = json.loads((content / "catalog.json").read_text(encoding="utf-8"))
    missions = {}
    for part in catalog["parts"]:
        data = json.loads((content / part).read_text(encoding="utf-8"))
        missions.update(data.get("missions", {}))
    return sorted(name for name, data in missions.items() if data.get("default_party"))


@lru_cache(maxsize=1)
def stock_planner():
    path = GAME / "tools/cast/verify_stock_scenes.py"
    spec = importlib.util.spec_from_file_location("stock_scene_planner", path)
    planner = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(planner)
    return planner


def discover():
    entries = []
    road = GAME / "tests/presentation/road_standalone_launch_test.gd"
    for path in files():
        name = path.name
        if name.endswith("_test.gd") or path == GAME / "tests/journeys/scene_smoke.gd":
            if path == road:
                try:
                    missions = mission_ids()
                    if not missions:
                        raise ValueError("no catalog missions with a default party")
                    entries.extend(Entry(path, "godot", (f"--mission={m}",)) for m in missions)
                except (OSError, ValueError, KeyError, TypeError) as error:
                    entries.append(Entry(path, "godot", problem=f"Cannot inventory missions: {error}"))
            elif path.name == "stock_cast_mission_test.gd":
                try:
                    planner = stock_planner()
                    missions, cases = planner.discover(GAME)
                    jobs = planner.plan(GAME, LOCAL / "planned-stock", missions, cases)
                    entries.extend(Entry(path, "godot", tuple(job["args"])) for job in jobs)
                except (OSError, ValueError, KeyError, TypeError, ImportError, AttributeError) as error:
                    entries.append(Entry(path, "godot", problem=f"Cannot inventory stock cast cases: {error}"))
            elif path.name == "combat_grid_scene_test.gd":
                entries.extend((Entry(path, "godot"), Entry(path, "godot", ("--verify-reload",))))
            elif path.name == "archer_projectile_scene_test.gd":
                entries.append(Entry(path, "godot", ("--mission=hold_the_line", "--actor=archer")))
            else:
                entries.append(Entry(path, "godot"))
        elif name.endswith(".py") and (name.startswith("test_") or name.endswith("_test.py")):
            entries.append(Entry(path, "blender" if name.endswith("_blender.py") else "python"))
    entries.extend(Entry(path, "self-test", ("--self-test",)) for path in SELF_TESTS if path.is_file())
    verify_cast = GAME / "tools/cast/verify_cast.py"
    if verify_cast.is_file():
        entries.append(Entry(verify_cast, "asset-check"))
    return sorted(entries, key=lambda entry: entry.name)


def sandbox_environment(base, godot):
    base.mkdir(parents=True, exist_ok=True)
    directories = {name: base / name for name in ("data", "config", "cache", "state", "tmp", "captures")}
    for directory in directories.values():
        directory.mkdir(exist_ok=True)
    env = os.environ.copy()
    for key in ("SMITH_CHOREOGRAPHY_OUTPUT", "SMITH_STOCK_CAPTURE",
                "SMITH_SOUND_RENDER_DIR", "OLR_FITTED_AUDIO_RENDER_DIR",
                "SMITH_CAPTURE_ROOT", "SMITH_NATIVE_CAPTURE_DIR",
                "SMITH_MIX_DIR", "SMITH_SUPPLEMENTARY_DIR"):
        env.pop(key, None)
    bindir = base / "bin"
    bindir.mkdir(exist_ok=True)
    if not (bindir / "python3").exists():
        (bindir / "python3").symlink_to(Path(sys.executable).resolve())
    if godot and Path(godot).is_file():
        if not (bindir / "godot").exists():
            (bindir / "godot").symlink_to(Path(godot).resolve())
    env["PATH"] = str(bindir) + os.pathsep + env.get("PATH", os.defpath)
    env.update(
        HOME=str(base),
        XDG_DATA_HOME=str(directories["data"]),
        OLR_TEST_SANDBOX=str(directories["data"]),
        XDG_CONFIG_HOME=str(directories["config"]),
        XDG_CACHE_HOME=str(directories["cache"]),
        XDG_STATE_HOME=str(directories["state"]),
        TMPDIR=str(directories["tmp"]),
        SMITH_CAPTURE_SANDBOX=str(base),
        TEST_EXPECTED_USER_DIR=str(directories["data"] / "godot/app_userdata/Barnaby's Order of Last Resort"),
        OLR_PARTY_INTEGRATION="1",
        GODOT=godot,
    )
    return env


def run_process(command, env, timeout):
    try:
        process = subprocess.Popen(
            command, cwd=ROOT, env=env, stdout=subprocess.PIPE,
            stderr=subprocess.STDOUT, text=True, errors="replace", start_new_session=True,
        )
    except OSError as error:
        return None, f"Could not start {command[0]}: {error}\n"
    try:
        output, _ = process.communicate(timeout=timeout)
    except subprocess.TimeoutExpired:
        try:
            os.killpg(process.pid, signal.SIGKILL)
        except ProcessLookupError:
            pass
        output, _ = process.communicate()
        return "TIMEOUT", output + f"\nTimed out after {timeout} seconds\n"
    except BaseException:
        try:
            os.killpg(process.pid, signal.SIGKILL)
        except ProcessLookupError:
            pass
        process.communicate()
        raise
    return process.returncode, output


def graphical(entry):
    if entry.path.name in {"help_book_scene_test.gd", "smith_choreography_scene_test.gd",
                           "archer_projectile_scene_test.gd"}:
        return True
    source = entry.path.read_text(encoding="utf-8")
    return bool(re.search(r'(?m)^\s*if DisplayServer\.get_name\(\) == "headless"', source))


def xtest_available(prefix, env):
    probe = (
        "import ctypes,sys\n"
        "try:\n"
        " x=ctypes.CDLL('libX11.so.6'); t=ctypes.CDLL('libXtst.so.6')\n"
        " x.XOpenDisplay.argtypes=[ctypes.c_char_p]; x.XOpenDisplay.restype=ctypes.c_void_p\n"
        " d=x.XOpenDisplay(None)\n"
        " if not d: sys.exit(1)\n"
        " t.XTestQueryExtension.argtypes=[ctypes.c_void_p]+[ctypes.POINTER(ctypes.c_int)]*4\n"
        " a,b,c,e=(ctypes.c_int() for _ in range(4))\n"
        " sys.exit(0 if t.XTestQueryExtension(d,ctypes.byref(a),ctypes.byref(b),ctypes.byref(c),ctypes.byref(e)) else 1)\n"
        "except OSError: sys.exit(1)\n"
    )
    code, output = run_process(prefix + [sys.executable, "-c", probe], env, 20)
    return code, output


def run_entry(entry, index, scratch, godot, godot_ready, display_prefix, grid_status):
    if entry.problem:
        return "BLOCKED", entry.problem
    is_grid = entry.path.name == "combat_grid_scene_test.gd"
    if is_grid and entry.args and grid_status.get("initial") != "PASS":
        return "BLOCKED", "Initial grid check did not pass; reload needs its saved profile"
    base = scratch / ("combat-grid" if is_grid else f"case-{index:04d}")
    env = sandbox_environment(base, godot)
    if entry.kind == "python":
        if entry.path.name in {"test_guild_location.py", "guild_fixture_cleanup_test.py",
                               "test_baseline.py"} and not godot_ready:
            return "BLOCKED", "Godot import or executable unavailable"
        if entry.path.name == "test_packing.py" and not shutil.which("magick"):
            return "BLOCKED", "ImageMagick magick executable unavailable"
        command = [sys.executable, "-m", "unittest", "discover", "-v",
                   "-s", str(entry.path.parent), "-p", entry.path.name]
        timeout = 1800 if entry.path.name == "test_baseline.py" else 600
    elif entry.kind == "self-test":
        if entry.path.name in {"build_art.py", "build_pen_fence.py"} and importlib.util.find_spec("numpy") is None:
            return "BLOCKED", "Python numpy unavailable"
        if entry.path.name == "build_art.py" and not shutil.which("magick"):
            return "BLOCKED", "ImageMagick magick executable unavailable"
        command = [sys.executable, str(entry.path), "--self-test"]
        timeout = 600
    elif entry.kind == "asset-check":
        if not shutil.which("magick"):
            return "BLOCKED", "ImageMagick magick executable unavailable"
        command = [sys.executable, str(entry.path)]
        timeout = 600
    elif entry.kind == "blender":
        blender = shutil.which("blender")
        if not blender:
            return "BLOCKED", "Blender executable unavailable"
        command = [blender, "-b", "--python-exit-code", "1", "-P", str(entry.path)]
        timeout = 600
    else:
        if not godot_ready:
            return "BLOCKED", "Godot import or executable unavailable"
        graphic = graphical(entry)
        if graphic and display_prefix is None:
            return "BLOCKED", "Graphical X11 display and xvfb-run unavailable"
        if entry.path.name == "help_book_scene_test.gd":
            probe, detail = xtest_available(display_prefix, env)
            if probe == "TIMEOUT":
                return "FAIL", "X11 XTEST probe timed out: " + detail
            if probe != 0 and not display_prefix and shutil.which("xvfb-run"):
                display_prefix = [shutil.which("xvfb-run"), "-a"]
                probe, detail = xtest_available(display_prefix, env)
            if probe == "TIMEOUT":
                return "FAIL", "X11 XTEST probe timed out: " + detail
            if probe != 0:
                return "BLOCKED", "X11 XTEST unavailable: " + detail
        command = (display_prefix + [godot, "--display-driver", "x11"] if graphic
                   else [godot, "--headless"])
        if entry.path.name == "stock_cast_mission_test.gd":
            command += ["--audio-driver", "Dummy"]
        command += ["--path", str(GAME), "--script", "res://" + entry.path.relative_to(GAME).as_posix()]
        args = list(entry.args)
        if entry.path.name in OUTPUT_TESTS:
            args.append("--output=" + str(base / "output"))
        if entry.path.name == "smith_stock_atlas_scene_test.gd":
            env["SMITH_STOCK_CAPTURE"] = str(base / "captures/stock.png")
        if entry.path.name == "smith_choreography_scene_test.gd":
            env["SMITH_CHOREOGRAPHY_OUTPUT"] = str(base / "captures")
        if args:
            command += ["--", *args]
        timeout = 600

    code, output = run_process(command, env, timeout)
    log = "$ " + shlex.join(command) + "\n\n" + output
    if code == "TIMEOUT":
        return "FAIL", log
    if entry.kind == "godot" and graphic and not display_prefix and DISPLAY_ERROR.search(output):
        xvfb = shutil.which("xvfb-run")
        if xvfb:
            command = [xvfb, "-a", *command]
            code, output = run_process(command, env, timeout)
            log += "\nRetry with Xvfb:\n$ " + shlex.join(command) + "\n\n" + output
            if code == "TIMEOUT":
                return "FAIL", log
    if code is None:
        return "BLOCKED", log
    if code != 0:
        if entry.kind == "godot" and graphic and DISPLAY_ERROR.search(output):
            return "BLOCKED", log + "\nGraphical display unavailable.\n"
        return "FAIL", log + f"\nExit code: {code}\n"
    if entry.kind == "godot" and SERIOUS_GODOT_ERROR.search(output):
        return "FAIL", log + "\nGodot reported a script, parse or assertion error.\n"
    if (entry.kind == "godot" and GODOT_SKIP.search(output)) or (
        entry.kind in {"python", "self-test"} and UNITTEST_SKIP.search(output)
    ):
        return "BLOCKED", log + "\nAn assertion was skipped.\n"
    if entry.kind == "python" and re.search(r"Ran 0 tests\b", output):
        return "BLOCKED", log + "\nNo unittest cases ran.\n"
    if entry.path.name == "stock_cast_mission_test.gd":
        error_line = getattr(stock_planner(), "ERROR_LINE", STOCK_ERROR)
        errors = [line for line in output.splitlines() if error_line.match(line)]
        for user_log in (base / "data").rglob("*.log"):
            try:
                errors.extend(
                    f"{user_log.relative_to(base)}: {line}"
                    for line in user_log.read_text(encoding="utf-8", errors="replace").splitlines()
                    if error_line.match(line)
                )
            except OSError as error:
                return "FAIL", log + f"\nCannot inspect Godot log {user_log}: {error}\n"
        if errors:
            return "FAIL", log + "\nStock Godot errors:\n" + "\n".join(errors) + "\n"
        destination = base / "output"
        images = list(destination.glob("*.png"))
        expected = (["inventory-opening.png"] if "--inventory" in entry.args
                    else ["*ready.png", "*committed-event.png"])
        if not images or any(not image.stat().st_size for image in images) or any(
            not list(destination.glob(pattern)) for pattern in expected
        ):
            return "FAIL", log + "\nStock cast capture evidence is missing or empty.\n"
    return "PASS", log


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--list", action="store_true", help="list test entries without running them")
    parser.add_argument("--godot", default="godot", help="Godot executable")
    parser.add_argument("--output-dir", type=Path, help="directory for persistent per-entry logs")
    args = parser.parse_args()
    entries = discover()
    if args.list:
        for entry in entries:
            print(entry.name + (f" [BLOCKED: {entry.problem}]" if entry.problem else ""))
        return int(any(entry.problem for entry in entries))
    if not entries:
        print("BLOCKED: no tests discovered", file=sys.stderr)
        return 1
    if not sys.platform.startswith("linux"):
        print("BLOCKED: native regression isolation requires Linux XDG user paths", file=sys.stderr)
        return 1
    LOCAL.mkdir(parents=True, exist_ok=True)
    log_parent = args.output_dir.resolve() if args.output_dir else LOCAL
    log_parent.mkdir(parents=True, exist_ok=True)
    output = Path(tempfile.mkdtemp(prefix="regression-logs-", dir=log_parent))
    godot = shutil.which(args.godot)
    if godot:
        executable_dir = Path(godot).resolve().parent
        if any((executable_dir / marker).exists() for marker in ("_sc_", "._sc_")):
            print("BLOCKED: portable Godot may bypass sandbox isolation", flush=True)
            godot = None
    display_prefix = [] if os.environ.get("DISPLAY") else (
        [shutil.which("xvfb-run"), "-a"] if shutil.which("xvfb-run") else None
    )
    counts = Counter()
    grid_status = {}
    signal.signal(signal.SIGTERM, lambda signum, frame: sys.exit(128 + signum))
    print(f"Logs: {output}", flush=True)
    with tempfile.TemporaryDirectory(prefix="regression-scratch-", dir=LOCAL) as temp:
        scratch = Path(temp)
        ready = False
        if godot and any(entry.kind == "godot" for entry in entries):
            env = sandbox_environment(scratch / "import", godot)
            command = [godot, "--headless", "--editor", "--path", str(GAME), "--import"]
            code, text = run_process(command, env, 1200)
            (output / "godot-import.log").write_text("$ " + shlex.join(command) + "\n\n" + text, encoding="utf-8")
            ready = code == 0 and not SERIOUS_GODOT_ERROR.search(text)
            import_status = "PASS" if ready else ("FAIL" if code == "TIMEOUT" else "BLOCKED")
            if import_status == "FAIL":
                counts["FAIL"] += 1
            print(f"{import_status} Godot editor import (godot-import.log)", flush=True)
        elif not godot:
            print(f"BLOCKED Godot executable unavailable: {args.godot}", flush=True)
        for index, entry in enumerate(entries, 1):
            status, text = run_entry(entry, index, scratch, godot or args.godot, ready, display_prefix, grid_status)
            if entry.path.name == "combat_grid_scene_test.gd" and not entry.args:
                grid_status["initial"] = status
            log = output / f"{index:04d}-{entry.path.stem}.log"
            log.write_text(text, encoding="utf-8")
            counts[status] += 1
            print(f"{status} {entry.name} ({log.name})", flush=True)
    print(f"Summary: {counts['PASS']} passed, {counts['FAIL']} failed, {counts['BLOCKED']} blocked")
    return int(bool(counts["FAIL"] or counts["BLOCKED"]))


if __name__ == "__main__":
    sys.exit(main())

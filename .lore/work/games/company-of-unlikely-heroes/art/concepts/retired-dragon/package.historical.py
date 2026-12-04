"""Stage exact native concept outputs and assemble a non-cropping contact sheet."""
import argparse
from datetime import datetime, timezone
from hashlib import sha256
import json
from pathlib import Path
import re
from shutil import copyfileobj
from subprocess import check_output, run


parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("--jobs", type=Path, help="completed native job directory; omit for proof-only rebuild")
parser.add_argument("--sheet", required=True, type=Path, help="new contact sheet path")
args = parser.parse_args()
root = Path.cwd()
package = Path(__file__).resolve().parents[1]
assert package.is_relative_to(root / ".lore/local/dragon-cast-concepts")
sheet = args.sheet.resolve()
assert sheet.is_relative_to(package / "proofs") or sheet.is_relative_to(Path("/tmp/opencode"))
assert not sheet.exists()
if args.jobs:
    assert "Logged in using ChatGPT" in (args.jobs / "login-status.txt").read_text()
    assert args.jobs.resolve().is_relative_to(Path("/tmp/opencode"))

roles = {"dragon_retiree": "Retired Dragon", "dragon_slayer": "Slayer", "dragon_valley_raider": "Valley Raider"}
paintings = root / ".lore/local/story-destination-art/native"
cast = root / "games/company-of-unlikely-heroes/assets/cast"
refs = package / "provenance/references"
crop_records = {
    refs / "rival-knight-first-frame.png": (cast / "rival_knight.png", "144x192+0+0"),
    refs / "wagon-raider-first-frame.png": (cast / "frontier_wagon_raider.png", "113x201+0+0"),
    refs / "goblin-first-frame.png": (cast / "goblin.png", "89x153+0+0"),
}
image_version = check_output(["magick", "-version"], text=True).splitlines()[0]
codex_version = check_output(["codex", "--version"], text=True).strip() if args.jobs else None


def digest(path):
    return sha256(path.read_bytes()).hexdigest()


def properties(path):
    fmt, w, h, opaque, color, depth = check_output(
        ["magick", "-regard-warnings", str(path), "-format",
         "%m,%w,%h,%[opaque],%[colorspace],%z", "info:"],
        text=True,
    ).strip().split(",")
    return {
        "format": fmt, "width": int(w), "height": int(h), "opaque": opaque.lower() == "true",
        "color_space": color, "bit_depth": int(depth), "bytes": path.stat().st_size, "sha256": digest(path),
    }


def reference_record(path):
    record = {"path": str(path.relative_to(root)), "sha256": digest(path)}
    if path in crop_records:
        source, crop = crop_records[path]
        record.update({
            "role": "Existing cast style or contrast; not an output design",
            "original_runtime_sheet": str(source.relative_to(root)),
            "original_runtime_sheet_sha256": digest(source),
            "crop": crop,
            "recipe": "magick <source> -crop <crop> +repage -background '#dfd7c8' -alpha remove -alpha off -bordercolor '#dfd7c8' -border 10 -strip PNG24:<dest>",
        })
    else:
        assert path.is_relative_to(paintings)
        record["role"] = "Approved Commission painting for authored appearance continuity"
    return record


def stage(role, title, destination):
    jobs = args.jobs
    final_file = jobs / f"{role}.final.txt"
    event_file = jobs / f"{role}.jsonl"
    stderr_file = jobs / f"{role}.stderr"
    final = final_file.read_text().strip() if final_file.is_file() else ""
    stderr = stderr_file.read_text().splitlines()[-10:] if stderr_file.is_file() else []
    exit_file = jobs / f"{role}.status"
    status = int(exit_file.read_text()) if exit_file.is_file() else None
    reported = set(re.findall(r"/home/rjroy/\.codex/generated_images/[0-9a-f-]+/[a-z0-9-]+\.png", final))
    prompt = package / "provenance" / f"{role}.prompt.txt"
    record = {
        "role": role, "title": title, "authorization": "One concept generation attempt, no modeling or integration",
        "review_status": "Candidate, not accepted",
        "staged_utc": datetime.now(timezone.utc).isoformat(),
        "route": "Codex native OpenAI image_gen via same-project ChatGPT subscription",
        "codex_version": codex_version, "image_model": None, "attempts_requested": 1, "exit_status": status,
        "final_report": final, "event_log": str(event_file), "stderr_log": str(stderr_file),
        "prompt": {"path": str(prompt.relative_to(package)), "sha256": digest(prompt)},
        "image_verification": image_version,
    }
    try:
        refs_file = jobs / f"{role}.reference.txt"
        record["references"] = [reference_record(Path(line)) for line in refs_file.read_text().splitlines()]
        assert status == 0 and len(reported) == 1, {"status": status, "reported": sorted(reported), "stderr": stderr}
        events = [json.loads(line) for line in event_file.read_text().splitlines() if line.strip()]
        threads = {e["thread_id"] for e in events if e.get("type") == "thread.started"}
        src = Path(reported.pop())
        assert src.is_file() and src.stat().st_size and threads == {src.parent.name}, (src, threads)
        record["codex_thread"] = src.parent.name
        record["reported_native_path"] = str(src)
        info = properties(src)
        assert info["format"] == "PNG" and min(info["width"], info["height"]) > 0, info
        with src.open("rb") as a, destination.open("xb") as b:
            copyfileobj(a, b)
        assert properties(destination) == info
        record["candidate"] = {"path_in_package": str(destination.relative_to(package)), **info}
        print(f"PASS {role}: {info['width']}×{info['height']}, {info['bytes']:,} bytes, {info['sha256']}")
    except Exception as e:
        record["review_status"] = "Failed or unverified, no retry"
        record["failure"] = str(e)
        print(f"FAIL {role}: {e}")
    with (package / "provenance" / f"{role}.json").open("x") as out:
        json.dump(record, out, indent=2)
        out.write("\n")
    return "candidate" in record


font = check_output(["fc-match", "-f", "%{file}", "sans-serif"], text=True).strip()
assert Path(font).is_file()
ordered = []
for role, title in roles.items():
    target = package / "native" / f"{role}.png"
    if args.jobs:
        accepted = stage(role, title, target)
    else:
        accepted = properties(target)["format"] == "PNG"
    if accepted:
        ordered.append((role, title, target))
if not ordered:
    raise SystemExit("No verified image to include in the contact sheet")

command = ["magick"]
for role, title, target in ordered:
    width = 720 if role == "dragon_retiree" else 390
    command += [
        "(", "(", str(target), "-thumbnail", f"{width}x505>", "-background", "#ebe3d5",
        "-gravity", "center", "-extent", f"{width}x505", ")",
        "(", "-size", f"{width}x46", "xc:#312a25", "-font", font,
        "-pointsize", "20", "-fill", "#f7e9d0", "-gravity", "center", "-annotate", "+0+0", title, ")",
        "-append", ")",
    ]
run(command + ["+append", "-strip", "-define", "png:exclude-chunks=date,time", str(sheet)], check=True)
print(f"PASS sheet: {properties(sheet)}")
if len(ordered) != len(roles):
    raise SystemExit("Some native concepts failed or remain unverified; see individual records")

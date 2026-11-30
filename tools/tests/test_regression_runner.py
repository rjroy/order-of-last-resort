"""Black-box contract tests for the repository-wide regression runner."""

import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile
import unittest


RUNNER = Path(__file__).resolve().parents[1] / "run_tests.py"
GAME = Path("games/company-of-unlikely-heroes")
GODOT_TESTS = (
    GAME / "tests/battle/alpha_failure_test.gd",
    GAME / "tests/presentation/zeta_success_test.gd",
)


class RegressionRunnerTest(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        self.assertTrue(RUNNER.is_file(), f"Missing regression runner: {RUNNER}")
        (self.root / "tools").mkdir()
        shutil.copy2(RUNNER, self.root / "tools/run_tests.py")
        project = self.root / GAME
        project.mkdir(parents=True)
        (project / "project.godot").write_text("[application]\nconfig/name=\"Fixture\"\n")
        for path in GODOT_TESTS:
            target = self.root / path
            target.parent.mkdir(parents=True, exist_ok=True)
            target.write_text("extends SceneTree\n")
        support = project / "tests/support/helper.gd"
        support.parent.mkdir(parents=True)
        support.write_text("extends RefCounted\n")
        python_test = project / "tools/road_balance/test_fixture.py"
        python_test.parent.mkdir(parents=True)
        python_test.write_text(
            "import os\nfrom pathlib import Path\nimport unittest\n"
            "class FixtureTest(unittest.TestCase):\n"
            "    def test_run(self):\n"
            "        Path(os.environ['PYTHON_TEST_MARKER']).write_text('ran')\n"
        )
        self.records = self.root / "godot-invocations.jsonl"
        self.marker = self.root / "python-test-ran"
        self.godot = self.root / "fake-godot"
        self.godot.write_text(
            "#!/usr/bin/env python3\n"
            "import json, os, sys\n"
            "from pathlib import Path\n"
            "args = sys.argv[1:]\n"
            "script = next((a for a in args if a.endswith('_test.gd')), '')\n"
            "if not script:\n"
            "    sys.exit(0)\n"
            "data = os.environ.get('XDG_DATA_HOME') or "
            "str(Path.home() / '.local/share')\n"
            "with open(os.environ['GODOT_RECORDS'], 'a') as f:\n"
            "    f.write(json.dumps({'script': script, 'data': data, 'args': args, 'python': os.path.realpath(sys.executable),\n"
            "        'optional_output': os.environ.get('SMITH_CHOREOGRAPHY_OUTPUT')}) + '\\n')\n"
            "print('fixture stdout ' + script)\n"
            "print('fixture stderr ' + script, file=sys.stderr)\n"
            "print(os.environ.get('STUB_MESSAGE', ''))\n"
            "sys.exit(7 if 'alpha_failure_test.gd' in script else 0)\n"
        )
        self.godot.chmod(0o755)

    def run_runner(self, *args, extra_env=None):
        env = os.environ.copy()
        env.update(GODOT_RECORDS=str(self.records), PYTHON_TEST_MARKER=str(self.marker))
        if extra_env:
            env.update(extra_env)
        return subprocess.run(
            [sys.executable, "tools/run_tests.py", *map(str, args)],
            cwd=self.root,
            env=env,
            text=True,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            timeout=30,
            check=False,
        )

    def test_list_discovers_tests_without_launching_godot_or_python(self):
        result = self.run_runner("--list", "--godot", self.root / "missing-godot")
        output = result.stdout + result.stderr
        self.assertEqual(result.returncode, 0, output)
        for name in ("alpha_failure_test.gd", "zeta_success_test.gd", "test_fixture.py"):
            self.assertIn(name, output)
        self.assertNotIn("helper.gd", output)
        self.assertFalse(self.records.exists())
        self.assertFalse(self.marker.exists())

    def test_run_continues_after_failure_reports_counts_and_keeps_logs(self):
        logs = self.root / "persistent logs"
        result = self.run_runner("--godot", self.godot, "--output-dir", logs)
        output = result.stdout + result.stderr
        self.assertNotEqual(result.returncode, 0, output)
        records = [json.loads(line) for line in self.records.read_text().splitlines()]
        scripts = [record["script"] for record in records]
        for test in GODOT_TESTS:
            self.assertEqual(sum(test.name in script for script in scripts), 1, scripts)
        self.assertTrue(self.marker.is_file(), "Python regression was not executed")
        self.assertIn("alpha_failure_test.gd", output)
        self.assertRegex(output.lower(), r"\b1\b[^\n]*(fail|failed)|(fail|failed)[^\n]*\b1\b")
        self.assertRegex(output.lower(), r"\b2\b[^\n]*(pass|passed)|(pass|passed)[^\n]*\b2\b")

        data_dirs = [Path(record["data"]).resolve() for record in records]
        self.assertEqual(len(set(data_dirs)), 2, data_dirs)
        self.assertNotIn(Path.home().resolve() / ".local/share", data_dirs)
        self.assertTrue(logs.is_dir())
        log_text = "\n".join(
            path.read_text(errors="replace") for path in logs.rglob("*") if path.is_file()
        )
        for name in ("alpha_failure_test.gd", "zeta_success_test.gd"):
            self.assertRegex(log_text, re.escape("fixture stdout ") + r"[^\n]*" + re.escape(name))
            self.assertRegex(log_text, re.escape("fixture stderr ") + r"[^\n]*" + re.escape(name))

    def test_missing_godot_fails_but_still_runs_python_tests(self):
        result = self.run_runner("--godot", self.root / "missing-godot")
        output = result.stdout + result.stderr
        self.assertNotEqual(result.returncode, 0, output)
        self.assertIn("godot", output.lower())
        self.assertTrue(self.marker.is_file(), "Missing Godot prevented independent Python tests")

    def add_godot_test(self, relative, source):
        target = self.root / GAME / "tests" / relative
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_text(source)
        return target

    def invocations(self, name):
        records = [json.loads(line) for line in self.records.read_text().splitlines()]
        return [record for record in records if name in record["script"]]

    def test_graphical_commands_supply_required_outputs_and_inherited_arguments(self):
        self.add_godot_test(
            "expedition/ferryman_adventure_scene_test.gd",
            'extends SceneTree\nfunc _run():\n'
            '    if DisplayServer.get_name() == "headless":\n        return\n',
        )
        self.add_godot_test(
            "presentation/archer_projectile_scene_test.gd",
            'extends "res://tests/journeys/stock_cast_mission_test.gd"\n',
        )
        self.add_godot_test(
            "journeys/stock_cast_mission_test.gd",
            'extends SceneTree\nfunc _run():\n'
            '    if DisplayServer.get_name() == "headless":\n        return\n',
        )
        self.run_runner("--godot", self.godot, extra_env={"DISPLAY": ":fixture"})
        for name in ("ferryman_adventure_scene_test.gd", "archer_projectile_scene_test.gd"):
            calls = self.invocations(name)
            self.assertEqual(len(calls), 1, calls)
            args = calls[0]["args"]
            self.assertIn("--display-driver", args)
            self.assertIn("x11", args)
            self.assertNotIn("--headless", args)
            outputs = [arg.partition("=")[2] for arg in args if arg.startswith("--output=")]
            self.assertEqual(len(outputs), 1, args)
            self.assertTrue(Path(outputs[0]).is_absolute(), outputs)
            self.assertTrue(Path(outputs[0]).is_relative_to(self.root / ".lore/local"), outputs)
        args = self.invocations("archer_projectile_scene_test.gd")[0]["args"]
        self.assertIn("--mission=hold_the_line", args)
        self.assertIn("--actor=archer", args)

    def test_optional_interactive_display_does_not_block_default_headless(self):
        self.add_godot_test(
            "presentation/smith_playback_scene_test.gd",
            'extends SceneTree\nfunc _run():\n'
            '    if interactive and DisplayServer.get_name() == "headless":\n        return\n',
        )
        self.run_runner("--godot", self.godot, extra_env={"DISPLAY": ":fixture"})
        calls = self.invocations("smith_playback_scene_test.gd")
        self.assertEqual(len(calls), 1, calls)
        self.assertIn("--headless", calls[0]["args"])
        self.assertNotIn("--interactive", calls[0]["args"])

    def test_grid_reload_is_listed_and_reuses_the_initial_profile(self):
        self.add_godot_test(
            "presentation/combat_grid_scene_test.gd",
            'extends SceneTree\nfunc _run():\n'
            '    if DisplayServer.get_name() == "headless":\n        return\n',
        )
        listing = self.run_runner("--list")
        self.assertEqual(listing.returncode, 0, listing.stdout + listing.stderr)
        grid_lines = [line for line in listing.stdout.splitlines() if "combat_grid_scene_test.gd" in line]
        self.assertEqual(len(grid_lines), 2, grid_lines)
        self.assertTrue(any("--verify-reload" in line for line in grid_lines), grid_lines)
        self.run_runner("--godot", self.godot, extra_env={"DISPLAY": ":fixture"})
        calls = self.invocations("combat_grid_scene_test.gd")
        self.assertEqual(len(calls), 2, calls)
        self.assertNotIn("--verify-reload", calls[0]["args"])
        self.assertIn("--verify-reload", calls[1]["args"])
        self.assertEqual(calls[0]["data"], calls[1]["data"])

    def test_skipped_zero_is_not_a_skip_but_real_skip_is_blocked(self):
        (self.root / GODOT_TESTS[0]).unlink()
        clean = self.run_runner("--godot", self.godot, extra_env={"STUB_MESSAGE": "diagnostic skipped=0"})
        self.assertEqual(clean.returncode, 0, clean.stdout + clean.stderr)
        skipped = self.run_runner("--godot", self.godot, extra_env={"STUB_MESSAGE": "SKIP: missing fixture prerequisite"})
        self.assertNotEqual(skipped.returncode, 0, skipped.stdout + skipped.stderr)
        self.assertRegex(skipped.stdout, r"(?m)^BLOCKED .*zeta_success_test\.gd")

    def test_unrelated_inherited_capture_override_is_removed(self):
        self.run_runner(
            "--godot", self.godot,
            extra_env={"SMITH_CHOREOGRAPHY_OUTPUT": str(self.root / "outside-sandbox")},
        )
        calls = self.invocations("zeta_success_test.gd")
        self.assertEqual(len(calls), 1, calls)
        self.assertFalse(calls[0]["optional_output"], calls)

    def test_nested_python_uses_running_interpreter_before_inherited_path(self):
        (self.root / GODOT_TESTS[0]).unlink()
        bindir = self.root / "inherited-bin"
        bindir.mkdir()
        hostile = bindir / "python3"
        hostile.write_text('#!/bin/sh\nprintf used > "$HOSTILE_MARKER"\nexit 42\n')
        hostile.chmod(0o755)
        helper = bindir / "fixture-helper"
        helper.write_text('#!/bin/sh\nprintf used > "$HELPER_MARKER"\n')
        helper.chmod(0o755)
        python_test = self.root / GAME / "tools/road_balance/test_fixture.py"
        python_test.write_text(
            "import subprocess\nimport unittest\n"
            "class FixtureTest(unittest.TestCase):\n"
            "    def test_helper_is_on_path(self):\n"
            "        subprocess.run(['fixture-helper'], check=True)\n"
        )
        hostile_marker = self.root / "hostile-python-ran"
        helper_marker = self.root / "helper-ran"
        result = self.run_runner(
            "--godot", self.godot,
            extra_env={
                "PATH": str(bindir) + os.pathsep + os.environ.get("PATH", os.defpath),
                "HOSTILE_MARKER": str(hostile_marker),
                "HELPER_MARKER": str(helper_marker),
            },
        )
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        calls = self.invocations("zeta_success_test.gd")
        self.assertEqual(len(calls), 1, calls)
        self.assertEqual(Path(calls[0]["python"]).resolve(), Path(sys.executable).resolve())
        self.assertTrue(helper_marker.is_file(), "Inherited non-Python PATH was lost")
        self.assertFalse(hostile_marker.exists(), "A nested process used the hostile python3")


if __name__ == "__main__":
    unittest.main()

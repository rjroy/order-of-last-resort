"""Run from the repository root: python3 games/company-of-unlikely-heroes/tests/guild/test_guild_location.py

Requires Godot 4 on PATH as `godot` (or set GODOT to its executable).
Every Godot process uses disposable HOME and XDG directories, never player saves.
"""

import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import unittest


PROJECT = Path(__file__).resolve().parents[2]
GODOT = os.environ.get("GODOT", "godot")
OLD = "The Company of Unlikely Heroes"
TITLE = "Barnaby's Order of Last Resort"
NESTED = "company_of_unlikely_heroes"
STANDARD = "guild_profile_v1.json"
CUSTOM = "custom_guild_profile_v1.json"


def sandbox_env(base):
    # Do not inherit Godot or XDG overrides that might redirect saves outside
    # the test-owned tree. PATH is needed to find Godot and its helpers.
    env = {"PATH": os.environ.get("PATH", os.defpath)}
    for key, directory in {
        "HOME": base / "home",
        "XDG_DATA_HOME": base / "data",
        "XDG_CONFIG_HOME": base / "config",
        "XDG_CACHE_HOME": base / "cache",
    }.items():
        directory.mkdir()
        env[key] = str(directory)
    env["TEST_EXPECTED_USER_DIR"] = str(base / "data" / "godot" / "app_userdata" / TITLE)
    return env


def run_godot(env, *args):
    try:
        return subprocess.run(
            [GODOT, "--headless", "--path", str(PROJECT), *args],
            env=env, text=True, stdout=subprocess.PIPE,
            stderr=subprocess.STDOUT, check=True, timeout=180,
        ).stdout
    except subprocess.CalledProcessError as error:
        raise AssertionError(f"Godot exited with {error.returncode}:\n{error.stdout}") from error
    except subprocess.TimeoutExpired as error:
        raise AssertionError(f"Godot timed out:\n{error.stdout}") from error


@unittest.skipUnless(sys.platform.startswith("linux"), "Linux XDG save paths required")
class GuildLocationTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        executable = shutil.which(GODOT)
        if executable:
            executable_dir = Path(executable).resolve().parent
            if any((executable_dir / marker).exists() for marker in ("_sc_", "._sc_")):
                raise unittest.SkipTest("Portable Godot can bypass XDG isolation")
        shared = tempfile.TemporaryDirectory(prefix="guild-location-setup-")
        cls.addClassCleanup(shared.cleanup)
        base = Path(shared.name)
        env = sandbox_env(base)
        # Import once for a fresh checkout; each test still has its own user data.
        run_godot(env, "--editor", "--import")
        catalog = base / "catalog.json"
        run_godot(env, "--script", "res://tests/fixtures/guild_location_catalog.gd", "--", str(catalog))
        cls.custom_content = f"--content={catalog}"

    def setUp(self):
        temp = tempfile.TemporaryDirectory(prefix="guild-location-")
        self.addCleanup(temp.cleanup)
        self.base = Path(temp.name)
        self.env = sandbox_env(self.base)
        self.new_root = Path(self.env["TEST_EXPECTED_USER_DIR"])
        self.old = self.new_root.with_name(OLD) / NESTED
        self.old.mkdir(parents=True)

    def legacy_fixture(self, path, name, seed):
        path.parent.mkdir(parents=True, exist_ok=True)
        contents = json.dumps({"version": 1, "name": name, "board_seed": str(seed)}).encode()
        path.write_bytes(contents)
        return contents

    def launch(self, *args):
        output = run_godot(
            self.env, "--script", "res://tests/support/guild_location_probe.gd", "--", *args
        )
        for line in output.splitlines():
            if line.startswith("GUILD_LOCATION_PROBE="):
                return json.loads(line.partition("=")[2])
        self.fail("Game probe did not report its result:\n" + output)

    def assert_profile(self, result, name, seed):
        self.assertEqual(Path(result["user_dir"]), self.new_root)
        self.assertEqual(result["screen"], "commissions", result)
        self.assertEqual(result["profile"].get("name"), name, result)
        self.assertEqual(result["profile"].get("board_seed"), seed, result)

    def create_stock_profile(self, path, name):
        # Let the built-in campaign save its current board and fingerprint.
        result = self.launch(f"--probe-profile={path}", f"--probe-create={name}")
        self.assertEqual(Path(result["path"]), path)
        self.assertEqual(result["initial_screen"], "guild_creation", result)
        self.assertEqual(result["profile"].get("name"), name, result)
        self.assertIn("story_board", result["profile"], result)
        self.assertTrue(path.is_file(), path)
        return result["profile"]

    def assert_lock_error(self, message, kind, lock):
        self.assertIn(f"Could not acquire {kind} lock {lock}:", message)

    def test_fresh_guilds_use_title_root(self):
        for args, filename, name in [
            ((), STANDARD, "Fresh standard"),
            ((self.custom_content,), CUSTOM, "Fresh custom"),
        ]:
            with self.subTest(filename=filename):
                result = self.launch(*args, "--probe-create=" + name)
                self.assertEqual(result["initial_screen"], "guild_creation", result)
                self.assertEqual(Path(result["user_dir"]), self.new_root)
                self.assertEqual(Path(result["path"]), self.new_root / filename)
                self.assertEqual(result["screen"], "battle" if filename == STANDARD else "commissions", result)
                self.assertEqual(result["profile"].get("name"), name, result)
                self.assertTrue((self.new_root / filename).is_file())
                saved = json.loads((self.new_root / filename).read_text())
                self.assertEqual(saved.get("name"), name)
                reloaded = self.launch(*args)
                self.assertEqual(reloaded["profile"], result["profile"])

    def test_old_profiles_and_explicit_override(self):
        standard_legacy = self.legacy_fixture(self.old / STANDARD, "Standard legacy", 101)
        custom_legacy = self.legacy_fixture(self.old / CUSTOM, "Custom legacy", 202)
        custom = self.custom_content

        standard = self.launch()
        self.assert_profile(standard, "Standard legacy", 101)
        custom_result = self.launch(custom)
        self.assert_profile(custom_result, "Custom legacy", 202)
        self.assertNotEqual(standard["path"], custom_result["path"])

        # The original legacy files remain but cannot replace newer progress.
        self.assert_profile(self.launch("--probe-renew"), "Standard legacy", 987654)
        self.assert_profile(self.launch(custom, "--probe-renew"), "Custom legacy", 987654)
        self.assert_profile(self.launch(), "Standard legacy", 987654)
        self.assert_profile(self.launch(custom), "Custom legacy", 987654)
        self.assertEqual((self.old / STANDARD).read_bytes(), standard_legacy)
        self.assertEqual((self.old / CUSTOM).read_bytes(), custom_legacy)

        override = self.base / "override" / "guild.json"
        self.legacy_fixture(override, "Override guild", 303)
        overridden = self.launch("--probe-profile=" + str(override))
        self.assert_profile(overridden, "Override guild", 303)
        self.assertEqual(Path(overridden["path"]), override)
        self.assert_profile(self.launch("--probe-profile=" + str(override), "--probe-renew"),
                            "Override guild", 987654)
        self.assert_profile(self.launch(), "Standard legacy", 987654)
        self.assert_profile(self.launch(custom), "Custom legacy", 987654)
        self.assert_profile(self.launch(custom, "--probe-profile=" + str(override)),
                            "Override guild", 987654)

    def test_configured_profile_does_not_import_legacy(self):
        before = {
            self.old / STANDARD: self.legacy_fixture(self.old / STANDARD, "Standard legacy", 101),
            self.old / CUSTOM: self.legacy_fixture(self.old / CUSTOM, "Custom legacy", 202),
        }
        override = self.base / "override" / "guild.json"
        for args in [(), (self.custom_content,)]:
            missing = self.launch(*args, "--probe-profile=" + str(override))
            self.assertEqual(missing["screen"], "guild_creation", missing)
            self.assertEqual(Path(missing["path"]), override)
            self.assertFalse(override.exists())
        self.legacy_fixture(override, "Override guild", 303)
        for args in [(), (self.custom_content,)]:
            result = self.launch(*args, "--probe-profile=" + str(override))
            self.assert_profile(result, "Override guild", 303)
            self.assertEqual(Path(result["path"]), override)
        for path, contents in before.items():
            self.assertEqual(path.read_bytes(), contents)
        self.assertFalse((self.new_root / STANDARD).exists())
        self.assertFalse((self.new_root / CUSTOM).exists())

    def test_held_migration_lock_and_published_winner(self):
        for args, filename in [
            ((), STANDARD),
            ((self.custom_content,), CUSTOM),
        ]:
            with self.subTest(filename=filename):
                legacy = self.old / filename
                destination = self.new_root / filename
                lock = Path(str(destination) + ".migration-lock")
                old_contents = self.legacy_fixture(legacy, "Legacy guild", 101)
                lock.parent.mkdir(parents=True, exist_ok=True)
                lock.mkdir()

                blocked = self.launch(*args)
                self.assertEqual(Path(blocked["user_dir"]), self.new_root)
                self.assertEqual(blocked["screen"], "profile_error", blocked)
                self.assert_lock_error(blocked["profile_error"], "migration", lock)
                self.assertFalse(destination.exists())
                self.assertTrue(lock.is_dir())
                self.assertEqual(legacy.read_bytes(), old_contents)

                # Simulate a peer publishing canonical data before releasing the lock.
                if filename == STANDARD:
                    staged = self.base / "publisher" / filename
                    prepared = self.create_stock_profile(staged, "Winning guild")
                    winner_bytes = staged.read_bytes()
                    staged.replace(destination)
                    winner_seed = prepared["board_seed"]
                else:
                    winner_seed = 202
                    winner_bytes = self.legacy_fixture(destination, "Winning guild", winner_seed)
                winner = self.launch(*args)
                self.assert_profile(winner, "Winning guild", winner_seed)
                self.assertEqual(Path(winner["path"]), destination)
                if filename == STANDARD:
                    self.assertEqual(winner["profile"], prepared)
                self.assertEqual(destination.read_bytes(), winner_bytes)
                self.assertTrue(lock.is_dir())
                self.assertEqual(legacy.read_bytes(), old_contents)

                # Without a winner, a later launch can retry after release.
                destination.unlink()
                lock.rmdir()
                retried = self.launch(*args)
                self.assert_profile(retried, "Legacy guild", 101)
                self.assertTrue(destination.is_file())
                self.assertEqual(legacy.read_bytes(), old_contents)

    def test_inaccessible_legacy_parent_is_not_missing(self):
        legacy = self.old / STANDARD
        destination = self.new_root / STANDARD
        original = self.legacy_fixture(legacy, "Inaccessible guild", 101)
        permissions = self.old.stat().st_mode & 0o7777
        try:
            self.old.chmod(0)
            if os.access(self.old, os.X_OK):
                self.skipTest("Current privileges bypass directory permissions")
            result = self.launch()
            self.assertEqual(Path(result["user_dir"]), self.new_root)
            self.assertEqual(result["screen"], "profile_error", result)
            self.assertFalse(destination.exists())
        finally:
            self.old.chmod(permissions)
        self.assertEqual(legacy.read_bytes(), original)

        # An actually absent profile must still open normal guild creation.
        legacy.unlink()
        missing = self.launch()
        self.assertEqual(Path(missing["user_dir"]), self.new_root)
        self.assertEqual(missing["screen"], "guild_creation", missing)
        self.assertFalse(destination.exists())

    def test_renew_requires_publication_lock(self):
        for args, filename in [
            ((), STANDARD),
            ((self.custom_content,), CUSTOM),
        ]:
            with self.subTest(filename=filename):
                destination = self.new_root / filename
                lock = Path(str(destination) + ".migration-lock")
                backup = Path(str(destination) + ".backup")
                if filename == STANDARD:
                    prepared = self.create_stock_profile(destination, "Existing guild")
                    seed = prepared["board_seed"]
                else:
                    seed = 101
                    self.legacy_fixture(destination, "Existing guild", seed)
                original = destination.read_bytes()
                lock.mkdir()
                blocked = self.launch(*args, "--probe-renew")
                self.assertEqual(Path(blocked["path"]), destination)
                self.assertEqual(blocked["initial_screen"], "commissions", blocked)
                self.assertEqual(blocked["screen"], "commissions", blocked)
                self.assert_lock_error(blocked["profile"].get("error", ""), "profile", lock)
                self.assertEqual(destination.read_bytes(), original)
                self.assertFalse(backup.exists())
                self.assertTrue(lock.is_dir())
                lock.rmdir()
                self.assert_profile(self.launch(*args), "Existing guild", seed)
                self.assert_profile(self.launch(*args, "--probe-renew"),
                                    "Existing guild", 987654)
                reloaded = self.launch(*args)
                self.assert_profile(reloaded, "Existing guild", 987654)
                self.assertEqual(reloaded["profile"]["board_generation"], 1)
                self.assertEqual(backup.read_bytes(), original)

    def test_stock_legacy_story_initialization_requires_publication_lock(self):
        destination = self.new_root / STANDARD
        lock = Path(str(destination) + ".migration-lock")
        backup = Path(str(destination) + ".backup")
        original = self.legacy_fixture(destination, "Existing legacy guild", 101)
        lock.mkdir()

        blocked = self.launch()
        self.assertEqual(Path(blocked["path"]), destination)
        self.assertEqual(blocked["screen"], "profile_error", blocked)
        self.assert_lock_error(blocked["profile_error"], "profile", lock)
        legacy = blocked["profile"]
        self.assertEqual(legacy.get("name"), "Existing legacy guild", blocked)
        self.assertEqual(legacy.get("board_seed"), 101, blocked)
        self.assertEqual(legacy.get("board_generation"), 0, blocked)
        self.assertTrue(legacy.get("guild_id"), blocked)
        self.assertNotIn("story_board", legacy)
        self.assertEqual(destination.read_bytes(), original)
        self.assertFalse(backup.exists())
        self.assertTrue(lock.is_dir())

        lock.rmdir()
        opened = self.launch()
        self.assert_profile(opened, "Existing legacy guild", 101)
        self.assertEqual(Path(opened["path"]), destination)
        prepared = opened["profile"]
        self.assertIn("story_board", prepared, opened)
        self.assertEqual({key: prepared.get(key) for key in legacy}, legacy)
        self.assertEqual(json.loads(destination.read_bytes())["story_board"], prepared["story_board"])
        self.assertEqual(backup.read_bytes(), original)
        self.assertFalse(lock.exists())

    def test_migration_finds_hidden_legacy_entry(self):
        # Linux marks dot-prefixed entries hidden. Exercise the migration
        # discovery routine directly because the game defaults are not hidden.
        filename = ".hidden-guild.json"
        legacy = self.old / filename
        destination = self.new_root / filename
        original = self.legacy_fixture(legacy, "Hidden guild", 101)
        result = self.launch("--probe-migrate=user://" + filename)
        self.assertEqual(result["migration"], {})
        self.assertTrue(destination.is_file())
        self.assertEqual(destination.read_bytes(), original)
        self.assertEqual(legacy.read_bytes(), original)

    def test_interrupted_replacement_does_not_restore_older_legacy(self):
        for args, filename in [
            ((), STANDARD),
            ((self.custom_content,), CUSTOM),
        ]:
            with self.subTest(filename=filename):
                legacy = self.old / filename
                destination = self.new_root / filename
                backup = Path(str(destination) + ".backup")
                old_contents = self.legacy_fixture(legacy, "Legacy guild", 101)
                self.assert_profile(self.launch(*args), "Legacy guild", 101)
                self.assert_profile(self.launch(*args, "--probe-renew"),
                                    "Legacy guild", 987654)
                self.assert_profile(self.launch(*args), "Legacy guild", 987654)

                # Another successful update must preserve the previous
                # committed bytes in the real backup before replacement.
                committed = destination.read_bytes()
                self.assert_profile(self.launch(*args, "--probe-renew"),
                                    "Legacy guild", 987654)
                self.assertTrue(backup.is_file())
                self.assertEqual(backup.read_bytes(), committed)

                # Model interruption after canonical deletion on platforms
                # without atomic replacement, retaining that real backup.
                destination.unlink()

                result = self.launch(*args)
                self.assertEqual(Path(result["user_dir"]), self.new_root)
                self.assertEqual(result["screen"], "profile_error", result)
                self.assertIn(f"The profile is missing but a backup exists at {backup}.",
                              result["profile_error"])
                self.assertFalse(destination.exists())
                self.assertEqual(backup.read_bytes(), committed)
                self.assertEqual(legacy.read_bytes(), old_contents)


if __name__ == "__main__":
    unittest.main()

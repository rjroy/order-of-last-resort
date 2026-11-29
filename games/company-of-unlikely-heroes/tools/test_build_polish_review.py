import hashlib
import importlib.util
from pathlib import Path
import struct
import subprocess
import sys
import tempfile
import unittest
import zlib


SCRIPT = Path(__file__).with_name("build_polish_review.py")
spec = importlib.util.spec_from_file_location("build_polish_review", SCRIPT)
review = importlib.util.module_from_spec(spec)
spec.loader.exec_module(review)


def png_chunk(kind, data):
    return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))


PNG = (
    b"\x89PNG\r\n\x1a\n"
    + png_chunk(b"IHDR", struct.pack(">IIBBBBB", 1, 1, 8, 2, 0, 0, 0))
    + png_chunk(b"IDAT", zlib.compress(b"\x00\x00\x00\x00"))
    + png_chunk(b"IEND", b"")
)

# Run the actual CLI with a test-owned local root and test-owned concept hashes.
RUNNER = """
import hashlib
import importlib.util
from pathlib import Path
import sys
spec = importlib.util.spec_from_file_location("review", sys.argv[1])
review = importlib.util.module_from_spec(spec)
spec.loader.exec_module(review)
review.LOCAL = Path(sys.argv[2])
review.CONCEPTS = Path(sys.argv[3])
digest = sys.argv[4]
review.PAGES = tuple((n, title, filename, digest, states)
                     for n, title, filename, _, states in review.PAGES)
sys.argv = [sys.argv[1], *sys.argv[5:]]
sys.exit(review.main())
"""


class BuildPolishReviewCliTest(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory(prefix="olr-polish-test-")
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        self.local = self.root / "local"
        self.before = self.root / "explicit-before"
        self.after = self.root / "explicit-after"
        self.concepts = self.root / "concepts"
        self.output = self.local / "review.html"
        for root in (self.before, self.after):
            for relative in {state[1] for page in review.PAGES for state in page[4]}:
                path = root / relative
                path.parent.mkdir(parents=True, exist_ok=True)
                path.write_bytes(PNG)
        self.concepts.mkdir()
        for _, _, filename, _, _ in review.PAGES:
            (self.concepts / filename).write_bytes(PNG)

    def cli(self, *args):
        return subprocess.run(
            [sys.executable, "-c", RUNNER, str(SCRIPT), str(self.local),
             str(self.concepts), hashlib.sha256(PNG).hexdigest(), *map(str, args)],
            capture_output=True, text=True,
        )

    def test_both_capture_roots_are_required(self):
        for args, missing in (
            ((), ("--before", "--after")),
            (("--before", self.before), ("--after",)),
            (("--after", self.after), ("--before",)),
        ):
            with self.subTest(args=args):
                result = self.cli("--output", self.output, *args)
                self.assertEqual(result.returncode, 2, result.stderr)
                self.assertIn("required", result.stderr)
                for option in missing:
                    self.assertIn(option, result.stderr)
                self.assertFalse(self.output.exists())

    def test_explicit_roots_are_validated_and_used(self):
        args = ("--before", self.before, "--after", self.after, "--output", self.output)
        relative = review.PAGES[0][4][0][1]
        missing = self.after / relative
        missing.unlink()
        result = self.cli(*args)
        self.assertEqual(result.returncode, 1, result.stderr)
        self.assertIn(str(missing), result.stderr)
        self.assertFalse(self.output.exists())

        missing.write_bytes(PNG)
        result = self.cli(*args)
        self.assertEqual(result.returncode, 0, result.stderr)
        page = self.output.read_text(encoding="utf-8")
        self.assertIn("../explicit-before/" + relative, page)
        self.assertIn("../explicit-after/" + relative, page)
        self.assertNotIn("start/", page)

    def test_output_guard_rejects_outside_local(self):
        output = self.root / "outside.html"
        result = self.cli("--before", self.before, "--after", self.after, "--output", output)
        self.assertEqual(result.returncode, 2, result.stderr)
        self.assertIn("output must be an HTML file under .lore/local", result.stderr)
        self.assertFalse(output.exists())


if __name__ == "__main__":
    unittest.main()

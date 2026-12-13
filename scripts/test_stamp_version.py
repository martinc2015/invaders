import unittest
from datetime import datetime, timezone
from pathlib import Path
from tempfile import TemporaryDirectory

from stamp_version import EDITOR_END, EDITOR_START, MARKER, fingerprint_loader, fingerprint_pack, stamp, version_for


class VersionTest(unittest.TestCase):
    def setUp(self):
        self.now = datetime(2026, 12, 12, 1, 3, tzinfo=timezone.utc)

    def test_counts(self):
        self.assertEqual([version_for(n) for n in (0, 1, 999, 1000)], ["1.000", "1.001", "1.999", "2.000"])

    def test_metadata(self):
        output = stamp(f"<html>{MARKER}</html>", "1.001", self.now, "martinc2015")
        self.assertIn('window.invadersBuildVersion = "1.001"', output)
        self.assertIn('window.invadersCommitLogin = "martinc2015"', output)
        self.assertIn("11/12/2026 - 22:03 hs", output)
        self.assertNotIn(MARKER, output)

    def test_invalid_author_never_enters_script(self):
        output = stamp(MARKER, "1.000", self.now, "</script>")
        self.assertIn('window.invadersCommitLogin = ""', output)

    def test_marker_required_once(self):
        for html in ("", MARKER * 2):
            with self.assertRaises(ValueError):
                stamp(html, "1.000", self.now)

    def test_pack_url_changes_with_pack_content_and_is_stamped(self):
        with TemporaryDirectory() as folder:
            output = Path(folder)
            pack = output / "index.pck"
            pack.write_bytes(b"old HUD")
            old = fingerprint_pack(output, output)
            pack.write_bytes(b"new HUD")
            new = fingerprint_pack(output, output)
            self.assertNotEqual(old, new)
            self.assertEqual((output / old).read_bytes(), b"old HUD")
            self.assertEqual((output / new).read_bytes(), b"new HUD")
            self.assertIn(f'window.invadersMainPack = "{new}"', stamp(MARKER, "1.006", self.now, pack=new))

    def test_invalid_pack_path_is_not_used(self):
        self.assertIn('window.invadersMainPack = ""', stamp(MARKER, "1.006", self.now, pack="../old.pck"))


    def test_loader_name_is_fingerprinted_and_stamped(self):
        with TemporaryDirectory() as folder:
            output = Path(folder)
            source = output / "index.js"
            source.write_bytes(b"engine A")
            old = fingerprint_loader(output, output)
            source.write_bytes(b"engine B")
            new = fingerprint_loader(output, output)
            self.assertNotEqual(old, new)
            self.assertEqual((output / old).read_bytes(), b"engine A")
            self.assertEqual((output / new).read_bytes(), b"engine B")
            self.assertIn(f'window.invadersLoader = "{new}"', stamp(MARKER, "1.047", self.now, loader=new))

    def test_loader_must_be_a_local_fingerprinted_filename(self):
        self.assertIn('window.invadersLoader = ""', stamp(MARKER, "1.047", self.now, loader="https://elsewhere.invalid/file.js"))


    def test_campaign_and_author_outputs_are_distinct(self):
        controls = '<button id="map-import">Importar JSON</button>'
        template = f'{MARKER}{EDITOR_START}{controls}{EDITOR_END}'
        campaign = stamp(template, "1.048", self.now)
        editor = stamp(template, "1.048", self.now, author_page=True)
        self.assertNotIn(controls, campaign)
        self.assertIn(controls, editor)
        self.assertIn('window.invadersAuthorPage = false', campaign)
        self.assertIn('window.invadersAuthorPage = true', editor)

    def test_unpaired_author_marker_cannot_ship(self):
        for template in (MARKER + EDITOR_START, MARKER + EDITOR_END, MARKER + EDITOR_END + EDITOR_START):
            with self.assertRaises(ValueError):
                stamp(template, "1.048", self.now)

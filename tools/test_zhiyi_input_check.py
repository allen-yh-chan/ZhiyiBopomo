"""Exercise the read-only macOS keyboard check without touching an installed IME."""
import os
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

from tools import zhiyi_input_check as check


@unittest.skipUnless(os.name == "posix", "macOS file ownership and symlink semantics")
class InputCheckTests(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name).resolve()
        self.shared = self.root / check.LEAF
        self.app = self.root / "com.example.editor" / check.LEAF
        self.app.parent.mkdir()
        self.shared.write_bytes(b"dcac" + "org.zhiyibopomo.inputmethod.zhiyi.zhuyin".encode("utf-16-le"))
        self.app.write_bytes(b"dcac McBopomofo.app")

    def test_actual_mapping_takes_precedence_over_shared_catalog(self):
        info = self.app.stat()
        records = f"p50\nftxt\nD{info.st_dev:#x}\ni{info.st_ino}\nn{self.app}\n"
        with patch.object(check, "output", side_effect=["50\n", records]):
            self.assertEqual(list(check.inspect_app(self.root, "Editor")),
                             [("com.example.editor", "LEGACY_ONLY")])
        self.assertEqual(check.catalog(self.root, self.shared), "CURRENT")
        self.assertEqual(self.app.read_bytes(), b"dcac McBopomofo.app")

    def test_current_id_can_point_at_the_previous_app_path(self):
        base = self.root / "Library" / "Input Methods"
        old = base / "知意注音.app"
        new = base / "Zhiyi Bopomo.app"
        raw = self.shared.read_bytes()
        old_path = (str(old) + "\0").encode()
        new_path = (str(new) + "\0").encode("utf-16-le")
        with patch.object(Path, "home", return_value=self.root):
            self.app.write_bytes(raw + old_path)
            self.assertEqual(check.catalog(self.root, self.app), "UNKNOWN")  # neither installed
            new.mkdir(parents=True)
            self.assertEqual(check.catalog(self.root, self.app), "STALE_PATH")
            self.app.write_bytes(raw + new_path)
            self.assertEqual(check.catalog(self.root, self.app), "CURRENT")
            self.app.write_bytes(raw + old_path + new_path)
            self.assertEqual(check.catalog(self.root, self.app), "UNKNOWN")
            self.app.write_bytes(raw + new_path)
            old.mkdir()
            self.assertEqual(check.catalog(self.root, self.app), "UNKNOWN")
            new.rmdir()
            self.assertEqual(check.catalog(self.root, self.app), "STALE_PATH")
            new.symlink_to(self.root / "missing")
            self.assertEqual(check.catalog(self.root, self.app), "UNKNOWN")
        self.assertEqual(self.app.read_bytes(), raw + new_path)

    def test_stale_shared_path_has_its_own_recovery_step(self):
        base = self.root / "Library" / "Input Methods"
        (base / "Zhiyi Bopomo.app").mkdir(parents=True)
        stale = str(base / "知意注音.app").encode() + b"\0"
        self.shared.write_bytes(self.shared.read_bytes() + stale)
        with patch.object(Path, "home", return_value=self.root):
            status = check.catalog(self.root, self.shared)
        self.assertEqual(status, "STALE_PATH")
        # A healthy client must not override a failure in the shared catalog.
        with patch.object(check.sys, "platform", "darwin"), patch.object(check.sys, "argv", ["check", "Editor"]), \
                patch.object(check.os, "getuid", return_value=501), \
                patch.object(check, "output", return_value=str(self.root)), \
                patch.object(check, "catalog", return_value=status), \
                patch.object(check, "inspect_app", return_value=[("Editor", "CURRENT")]), \
                patch("builtins.print") as output:
            self.assertEqual(check.main(), 1)
        self.assertIn("勿移動共用清單", str(output.call_args_list))

    def test_old_file_handle_does_not_prove_new_copy_is_loaded(self):
        self.assertEqual(check.catalog(self.root, self.app, (self.app.stat().st_dev, 0)), "UNKNOWN")
        self.assertEqual(list(check.mappings(f"ftxt\nD0x1\ni7\nn/other\nftxt\nn{self.app}\n")), [])

    def test_missing_or_unknown_data_is_not_evidence_of_a_stale_cache(self):
        self.app.unlink()
        self.assertEqual(check.catalog(self.root, self.app), "UNKNOWN")
        self.app.symlink_to(self.shared)
        self.assertEqual(check.catalog(self.root, self.app), "UNKNOWN")
        self.app.unlink()
        for raw in (b"dcac other", b"future McBopomofo.app", b"dcac org.zhiyibopomo.inputmethod.zhiyi"):
            self.app.write_bytes(raw)
            self.assertEqual(check.catalog(self.root, self.app), "UNKNOWN")

    def test_coexistence_does_not_justify_removing_anything(self):
        self.app.write_bytes(self.shared.read_bytes() + b" McBopomofo.app")
        self.assertEqual(check.catalog(self.root, self.app), "CURRENT")
        self.app.write_bytes(self.shared.read_bytes() + b" org.contextzhuyin.inputmethod.zhiyi")
        self.assertEqual(check.catalog(self.root, self.app), "MIXED")

    def test_excludes_backup_and_symlinked_directories(self):
        backup = self.root / "archive" / "com.example.editor" / check.LEAF
        backup.parent.mkdir(parents=True)
        backup.write_bytes(self.app.read_bytes())
        alias = self.root / "alias"
        os.symlink(self.app.parent, alias)
        for path in (backup, alias / check.LEAF):
            self.assertEqual(check.catalog(self.root, path), "UNKNOWN")

    def test_no_process_or_no_visible_mapping_stays_unknown(self):
        for answers in ([""], ["50\n", "p50\n"]):
            with patch.object(check, "output", side_effect=answers):
                self.assertEqual(list(check.inspect_app(self.root, "Editor")), [("-", "UNKNOWN")])

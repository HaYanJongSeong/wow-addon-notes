import os
from pathlib import Path
import shutil
import tempfile
import unittest
from unittest.mock import patch

import guard


class Restore(unittest.TestCase):
    def setUp(self):
        parent = Path(__file__).absolute().parent
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name) / "AddOns"
        self.backup = Path(tmp.name) / "backup"
        shutil.copytree(parent / "baseline", self.root)
        self.original = guard.snapshot(self.root)
        self.target = guard.snapshot(parent / "candidate")
        for name, value in (("HERE", parent), ("idle", lambda: None)):
            mock = patch.object(guard, name, value)
            mock.start()
            self.addCleanup(mock.stop)

    def apply(self):
        return guard.run(self.root, self.backup)

    def test_restore(self):
        self.assertEqual(guard.run(self.root), 1)
        self.assertEqual(guard.snapshot(self.root), self.original)
        self.assertEqual(self.apply(), 0)
        self.assertEqual(guard.snapshot(self.root), self.target)
        self.assertEqual(self.apply(), 0)
        saved, = self.backup.iterdir()
        self.assertEqual(guard.snapshot(saved), self.original)

    def test_partial(self):
        for rel in guard.FILES[::2]:
            (self.root / rel).write_bytes(self.target[rel])
        self.assertEqual(self.apply(), 0)
        self.assertEqual(guard.snapshot(self.root), self.target)
        self.assertEqual(len(list(self.backup.rglob("*.lua"))), len(guard.FILES) // 2)

    def test_conflict_missing(self):
        last = self.root / guard.FILES[-1]
        last.write_bytes(b"unknown")
        before = guard.snapshot(self.root)
        with self.assertRaises(guard.Unsupported):
            self.apply()
        self.assertEqual(guard.snapshot(self.root), before)
        last.unlink()
        with self.assertRaises(guard.Unsupported):
            self.apply()
        self.assertFalse(self.backup.exists())

    def test_paths(self):
        with self.assertRaises(guard.Unsupported):
            guard.run(self.root, self.root / "backups")
        link = self.root.parent / "alias"
        link.symlink_to(self.root, target_is_directory=True)
        with self.assertRaises(guard.Unsupported):
            guard.run(link, self.backup)
        self.assertFalse(self.backup.exists())

    def test_busy(self):
        with patch.object(guard, "idle", side_effect=guard.Busy):
            with self.assertRaises(guard.Busy):
                self.apply()
        self.assertFalse(self.backup.exists())
        self.assertEqual(guard.snapshot(self.root), self.original)

    def test_rollback(self):
        real = os.replace

        def fail(src, dst):
            if dst == self.root / guard.FILES[2]:
                raise OSError("injected failure")
            real(src, dst)

        with patch.object(os, "replace", fail):
            with self.assertRaisesRegex(OSError, "injected"):
                self.apply()
        self.assertEqual(guard.snapshot(self.root), self.original)


if __name__ == "__main__":
    unittest.main()

"""Restore only known ConsolePort bytes. Keep manifests and cp.patch beside this file."""
import argparse
import csv
import hashlib
import os
from pathlib import Path
import re
import stat
import subprocess
import sys
import tempfile

HERE = Path(__file__).resolve().parent
FILES = (
    "ConsolePort/Libs/External/LibActionButton-1.0/LibActionButton-1.0.lua",
    "ConsolePort/Libs/External/LibButtonGlow-1.0/LibButtonGlow-1.0.lua",
    "ConsolePort/Libs/Local/ActionButton.lua",
    "ConsolePort_Bar/Controller/Manager/Manager.lua",
    "ConsolePort_Bar/Widget/Cluster/Buttons.lua",
    "ConsolePort/Controller/Targeting.lua",
    "ConsolePort_Cursor/Controller/Scripts.lua",
    "ConsolePort_Bar/Controller/Blizzard/Mainline.lua",
)


class Unsupported(Exception):
    pass


class Busy(Exception):
    pass


def safe(path, missing=False):
    if not path.is_absolute() or ".." in path.parts:
        raise Unsupported(f"absolute path without '..' required: {path}")
    for part in (*reversed(path.parents), path):
        try:
            st = part.lstat()
        except FileNotFoundError:
            if missing:
                return path
            raise Unsupported(f"missing {part}") from None
        if stat.S_ISLNK(st.st_mode) or getattr(st, "st_file_attributes", 0) & 1024:
            raise Unsupported(f"link/reparse point: {part}")
        if part != path and not stat.S_ISDIR(st.st_mode):
            raise Unsupported(f"not a directory: {part}")
    return path


def read(path):
    if not safe(path).is_file():
        raise Unsupported(f"not a file: {path}")
    return path.read_bytes()


def manifest(name):
    result = {}
    for line in read(HERE / (name + ".sha256")).decode("ascii").splitlines():
        digest, _, rel = line.partition("  ")
        if rel not in FILES or rel in result or not re.fullmatch("[0-9a-f]{64}", digest):
            raise Unsupported(f"invalid {name} manifest")
        result[rel] = digest
    if set(result) != set(FILES):
        raise Unsupported(f"incomplete {name} manifest")
    return result


def lines(data):
    # Split on LF only; CR is part of the source and must survive unchanged.
    parts = data.split(b"\n")
    return [x + b"\n" for x in parts[:-1]] + ([parts[-1]] if parts[-1] else [])


def patched(original, needed):
    patch = lines(read(HERE / "cp.patch"))
    result = {}
    i = 0
    for rel in FILES:
        headers = [f"--- a/{rel}\n".encode(), f"+++ b/{rel}\n".encode()]
        if patch[i:i+2] != headers:
            raise Unsupported(f"patch header: {rel}")
        i += 2
        src = lines(original[rel])
        out = []
        cursor = 0
        while i < len(patch) and patch[i].startswith(b"@@"):
            m = re.fullmatch(rb"@@ -(\d+)(?:,(\d+))? \+(\d+)(?:,(\d+))? @@.*\n", patch[i])
            if not m:
                raise Unsupported("invalid hunk")
            start, old, new_start, new = map(int, m.groups(b"1"))
            i += 1
            before, after = [], []
            while len(before) < old or len(after) < new:
                if i >= len(patch) or patch[i][:1] not in (b" ", b"+", b"-"):
                    raise Unsupported("short hunk")
                row = patch[i]
                i += 1
                if row[0:1] != b"+":
                    before.append(row[1:])
                if row[0:1] != b"-":
                    after.append(row[1:])
            if (len(before), len(after)) != (old, new):
                raise Unsupported("invalid hunk sizes")
            if rel in needed:
                pos = start - bool(old)
                if pos < cursor or src[pos:pos+old] != before:
                    raise Unsupported(f"context mismatch: {rel}")
                out.extend(src[cursor:pos])
                if len(out) != new_start - bool(new):
                    raise Unsupported(f"offset mismatch: {rel}")
                out.extend(after)
                cursor = pos + old
        if rel in needed:
            result[rel] = b"".join(out + src[cursor:])
    if i != len(patch):
        raise Unsupported("unexpected patch tail")
    return result


def idle():
    if os.name == "nt":
        exe = Path(os.environ["SystemRoot"]) / "System32/tasklist.exe"
        data = subprocess.check_output([str(exe), "/FO", "CSV", "/NH"], timeout=15)
        names = [row[0] for row in csv.reader(data.decode("latin1").splitlines())
                 if len(row) >= 2 and row[1].isdigit()]
        if not names:
            raise OSError("process list unavailable")
    elif sys.platform.startswith("linux"):
        names = []
        for p in Path("/proc").iterdir():
            if p.name.isdigit():
                try:
                    names.append((p / "comm").read_bytes().decode("latin1").strip())
                except (FileNotFoundError, ProcessLookupError):
                    continue
        if not names:
            raise OSError("process list unavailable")
    else:
        raise OSError("unsupported process monitor")
    if any(name.casefold() == "wow.exe" for name in names):
        raise Busy("Wow.exe running")


def snapshot(root):
    return {rel: read(root / rel) for rel in FILES}


def replace(path, data, check):
    safe(path)
    mode = stat.S_IMODE(path.stat().st_mode)
    with tempfile.NamedTemporaryFile(dir=path.parent, delete=False) as f:
        tmp = Path(f.name)
        try:
            f.write(data)
            f.flush()
            os.fsync(f.fileno())
            f.close()
            tmp.chmod(mode)
            check()
            safe(tmp)
            os.replace(tmp, path)
        except BaseException:
            f.close()
            if safe(tmp, missing=True).exists():
                tmp.unlink()
            raise


def run(root, backup=None):
    safe(root)
    if backup is not None:
        safe(backup, missing=True)
        resolved = backup.resolve()
        if root.resolve() in (resolved, *resolved.parents):
            raise Unsupported("backup must be outside AddOns")
    base, target = manifest("baseline"), manifest("candidate")
    original = snapshot(root)
    needed = []
    for rel, data in original.items():
        digest = hashlib.sha256(data).hexdigest()
        if digest == target[rel]:
            continue
        if digest != base[rel]:
            raise Unsupported(f"unknown hash: {rel}")
        needed.append(rel)
    if not needed:
        print("already")
        return 0
    if backup is None:
        print("needs", len(needed))
        return 1
    updates = patched(original, needed)
    for rel, data in updates.items():
        if hashlib.sha256(data).hexdigest() != target[rel]:
            raise Unsupported(f"candidate mismatch: {rel}")
    expected = original.copy()

    def check():
        idle()
        if snapshot(root) != expected:
            raise Unsupported("files changed during restore")

    check()
    safe(backup, missing=True).mkdir(parents=True, exist_ok=True)
    saved = Path(tempfile.mkdtemp(prefix="cp-", dir=safe(backup)))
    for rel in needed:
        path = saved / rel
        safe(path.parent, missing=True).mkdir(parents=True, exist_ok=True)
        with safe(path, missing=True).open("xb") as f:
            f.write(original[rel])
            f.flush()
            os.fsync(f.fileno())
        if read(path) != original[rel]:
            raise OSError(f"backup verification failed: {path}")
    changed = []
    try:
        for rel in needed:
            check()
            replace(root / rel, updates[rel], check)
            changed.append(rel)
            expected[rel] = updates[rel]
        if snapshot(root) != expected:
            raise Unsupported("final verification failed")
    except BaseException:
        for rel in reversed(changed):
            path = root / rel

            def rollback_check():
                idle()
                if read(path) != updates[rel]:
                    raise Unsupported("rollback conflict")

            try:
                rollback_check()
                replace(path, original[rel], rollback_check)
            except Exception as exc:
                print(f"rollback blocked: {rel}: {exc}; backup={saved}", file=sys.stderr)
        raise
    print(f"applied {len(needed)} backup={saved}")
    return 0


def main():
    parser = argparse.ArgumentParser(allow_abbrev=False)
    parser.add_argument("--addons", type=Path, required=True)
    parser.add_argument("--apply", action="store_true")
    parser.add_argument("--backup", type=Path)
    args = parser.parse_args()
    if args.apply and args.backup is None:
        parser.error("--apply requires --backup ABS")
    try:
        return run(args.addons, args.backup if args.apply else None)
    except Busy as exc:
        print("blocked:", exc, file=sys.stderr)
        return 3
    except (Unsupported, OSError, ValueError, subprocess.SubprocessError) as exc:
        print("unsupported:", exc, file=sys.stderr)
        return 2


if __name__ == "__main__":
    sys.exit(main())

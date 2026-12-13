"""Read-only diagnostic for app-specific macOS keyboard catalogs. See ZhiyiBopomo.md."""
import argparse
import os
from pathlib import Path
import re
import stat
import subprocess
import sys

LEAF = "com.apple.IntlDataCache.le.kbdx"
BUNDLE = "org.zhiyibopomo.inputmethod.zhiyi"


def path_status(contains):
    """Compare only exact catalog paths for this account. Do not infer from the display name."""
    directory = Path.home() / "Library" / "Input Methods"
    paths = [directory / name for name in ("知意注音.app", "Zhiyi Bopomo.app")]
    recorded = [path for path in paths if contains(str(path) + "\0")]
    if not recorded:
        return "CURRENT"  # ID check only, as for catalogs without recognizable paths.
    if len(recorded) != 1:
        return "UNKNOWN"
    try:
        if not stat.S_ISDIR(directory.lstat().st_mode):
            return "UNKNOWN"
        installed = []
        for path in paths:
            try:
                info = path.lstat()
            except FileNotFoundError:
                continue
            if not stat.S_ISDIR(info.st_mode):
                return "UNKNOWN"
            installed.append(path)
    except OSError:
        return "UNKNOWN"
    if len(installed) != 1:
        return "UNKNOWN"
    return "CURRENT" if installed == recorded else "STALE_PATH"


def catalog(root, path, identity=None):
    """Check only the shared catalog or its immediate per-app equivalent."""
    folder = path.parent
    if path.name != LEAF or (folder != root and folder.parent != root):
        return "UNKNOWN"
    try:
        parent = folder.lstat()
        if not stat.S_ISDIR(parent.st_mode) or parent.st_uid != os.getuid():
            return "UNKNOWN"
        flags = os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK
        with os.fdopen(os.open(path, flags), "rb") as stream:
            info = os.fstat(stream.fileno())
            if not stat.S_ISREG(info.st_mode) or info.st_uid != os.getuid():
                return "UNKNOWN"
            if identity is not None and identity != (info.st_dev, info.st_ino):
                return "UNKNOWN"
            # Treat new formats and unexpected sizes as inconclusive.
            if info.st_size > 2_000_000:
                return "UNKNOWN"
            raw = stream.read(info.st_size)
    except OSError:
        return "UNKNOWN"
    if not raw.startswith(b"dcac") or len(raw) != info.st_size:
        return "UNKNOWN"

    def contains(word):
        return any(word.encode(codec) in raw for codec in ("utf-8", "utf-16-le", "utf-16-be"))

    previous = contains("org.contextzhuyin.inputmethod.zhiyi")
    if contains(BUNDLE + ".zhuyin"):
        return "MIXED" if previous else path_status(contains)
    if not contains(BUNDLE) and (previous or contains("McBopomofo.app")):
        return "LEGACY_ONLY"
    return "UNKNOWN"


def mappings(records):
    """lsof fields belong to one file between successive f records."""
    fields = {}
    for line in records.splitlines():
        if line.startswith("f"):
            fields = {}
        elif line.startswith(("D", "i")):
            fields[line[0]] = line[1:]
        elif line.startswith("n/") and line.endswith("/" + LEAF):
            try:
                yield Path(line[1:]), (int(fields["D"], 0), int(fields["i"]))
            except (KeyError, ValueError):
                continue


def output(*command):
    result = subprocess.run(command, capture_output=True, text=True, errors="replace", timeout=10)
    return result.stdout if result.returncode == 0 else ""


def inspect_app(root, name):
    pids = output("/usr/bin/pgrep", "-x", "-U", str(os.getuid()), "--", re.escape(name))
    if not pids.strip():
        yield "-", "UNKNOWN"
    for pid in pids.split():
        records = output("/usr/sbin/lsof", "-nP", "-a", "-p", pid, "-d", "txt", "-FfDin")
        files = list(mappings(records))
        if not files:
            yield "-", "UNKNOWN"
        for path, identity in files:
            label = "shared" if path == root / LEAF else path.parent.name
            yield label, catalog(root, path, identity)


def main():
    parser = argparse.ArgumentParser(description="唯讀比對系統與指定 App 載入的鍵盤清單。")
    parser.add_argument("apps", nargs="+", help="執行中的程序名稱，例如 LINE 或 'Microsoft Outlook'")
    args = parser.parse_args()
    if sys.platform != "darwin" or os.getuid() == 0:
        parser.error("請在目前登入的 macOS 帳號執行，不要使用 sudo。")
    try:
        directory = output("/usr/bin/getconf", "DARWIN_USER_CACHE_DIR").strip()
        if not directory.startswith("/"):
            parser.error("無法定位使用者快取目錄。")
        root = Path(directory).resolve(strict=True)
        system = catalog(root, root / LEAF)
        print(f"系統共用清單  {system}")
        ok = system == "CURRENT"
        for app in args.apps:
            for label, state in inspect_app(root, app):
                print(f"{app}  {label}  {state}")
                ok &= state == "CURRENT"
    except (OSError, subprocess.TimeoutExpired):
        parser.error("無法完成清單檢查，請確認系統工具及讀取權限。")
    if system == "STALE_PATH":
        print("勿移動共用清單。先核對知意的安裝位置與輸入來源，儲存工作並登出再登入後重查。")
    else:
        print("清單只供診斷。請在前景 App 關閉大寫鎖定，切到知意，按 2 確認組出「ㄉ」。")
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main())

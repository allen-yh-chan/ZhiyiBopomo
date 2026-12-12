#!/bin/bash
# Modified by the Zhiyi Bopomo project from BopoMola v1.1.0 (Apache-2.0).
# Install 善解輸入法.app as the current user's input method (docs/spec/install-and-update.md).
# Run by the user. Agents and CI only run it through scripts/test-install-ime.sh, with HOME
# on a temporary directory, a stub app and SHANJIE_INSTALL_FILES_ONLY=1. No sudo: it writes only to
# the user's ~/Library/Input Methods. Do not run two installs at the same time.
#
#   scripts/install-ime.sh <path to 善解輸入法.app or 善解（開發版）.app>
#
# The argument is usually the unzipped release asset; a local build works too. The destination
# follows the bundle's CFBundleIdentifier (docs/spec/install-and-update.md §2.1, §2.6, §6.1):
#   com.nyanako.inputmethod.shanjie      善解輸入法.app, previous kept as .shanjie-previous; versions
#                                        from before the single input mode were installed as shanjie.app, and that
#                                        copy is upgraded too
#   com.nyanako.inputmethod.shanjie.dev  善解（開發版）.app (the default local build), previous kept as
#                                        .shanjie-dev-previous; never touches the shipping copy
#   org.zhiyibopomo.inputmethod.zhiyi   知意注音.app on a fresh install. Keep the existing 知意注音.app
#                                        or Zhiyi Bopomo.app on update, isolated from BopoMola.
#   anything else                        refused
#
# Going back to a version without the App Sandbox (0.4.x or earlier; docs/spec/install-and-update.md §9.2): the sandboxed version moved
# the learning data and preferences into ~/Library/Containers/com.nyanako.inputmethod.shanjie on its first run, so the older
# version starts empty. What it learns stays in the old place and is not moved again on the next upgrade (the container
# already exists). Sparkle never downgrades, and neither does the installer (InstallerPlan.decide): going back takes this
# script, or removing the installed copy first. To move the data back: docs/sandbox-restore.md.
#
# docs/spec/install-and-update.md: the installer can also put the shipping ID into /Library/Input Methods ("This Mac").
# This script never installs there. It refuses to put the shipping ID into ~/Library while /Library holds a copy (one copy
# of the shipping ID per Mac), printing the removal command. With SHANJIE_INSTALL_NO_COPY=1 and the argument
# "/Library/Input Methods/善解輸入法.app" it copies nothing: the installer's user stage after its root stage (docs/spec/install-and-update.md §5.7)
# moves this account's copy (and shanjie.app) to .shanjie-previous, runs lsregister -f on the /Library copy and stops this
# account's old processes in both locations; registration is the installer's.
#
# The shipping ID is installed only from a Developer ID build of this project's team (docs/spec/install-and-update.md §2.1, §2.6, §6.1): an
# ad-hoc local build with that ID would create the shipping container and move the user's data into it. Local builds use
# the development ID (`make bundle`).
set -euo pipefail

fail() { echo "error: $*" >&2; exit 1; }
LSREGISTER=/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister

[ -n "${HOME:-}" ] || fail "HOME is empty"
[ "$(id -u)" -ne 0 ] || fail "do not run this with sudo or as root"
if [ "$(basename "$0")" = "安裝知意注音.command" ]; then
  [ "$#" -eq 0 ] || fail "This installer only accepts the adjacent 知意注音.app"
  set -- "$(cd "$(dirname "$0")" && pwd -P)/知意注音.app"
  [ "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$1/Contents/Info.plist")" = org.zhiyibopomo.inputmethod.zhiyi ] \
    || fail "找不到相符的知意注音.app，請重新建置。"
  codesign --verify --deep --strict "$1" || fail "知意注音簽章驗證失敗，請重新建置。"
fi
[ "$#" -eq 1 ] || fail "usage: $0 <path to 知意注音.app, 善解輸入法.app or 善解（開發版）.app>"
SRC="$1"
EXECUTABLE=shanjie
SHIPPING_ID=com.nyanako.inputmethod.shanjie
ID="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$SRC/Contents/Info.plist" 2>/dev/null || true)"
IM="$HOME/Library/Input Methods"
case "$ID" in
  "$SHIPPING_ID")     NAME=善解輸入法 LEGACY="$IM/shanjie.app" PREV="$IM/.shanjie-previous" ;;
  "$SHIPPING_ID.dev") NAME=善解（開發版） LEGACY='' PREV="$IM/.shanjie-dev-previous" ;;
  org.zhiyibopomo.inputmethod.zhiyi) NAME=知意注音 LEGACY='' PREV="$IM/.zhiyibopomo-previous" EXECUTABLE=ZhiyiBopomo ;;
  *) fail "$SRC has bundle ID '$ID'; unrecognized input method bundle ID" ;;
esac
[ -x "$SRC/Contents/MacOS/$EXECUTABLE" ] && [ "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleExecutable' "$SRC/Contents/Info.plist")" = "$EXECUTABLE" ] \
  || fail "$SRC is not an input method bundle (expected Contents/MacOS/$EXECUTABLE)"
# Use the installed name on updates. Reusing an old path for a different
# bundle ID can leave macOS clients with conflicting input source records.
check_zhiyi_bundle() {
  local existing_id
  [ -d "$1" ] || fail "$1 不是 App 目錄。請先備份並確認檔案用途，保留原檔，勿直接覆寫。"
  existing_id="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$1/Contents/Info.plist" 2>/dev/null || true)"
  case "$existing_id" in
    "$ID"|org.contextzhuyin.inputmethod.zhiyi) return 0 ;;
    *) fail "$1 的識別碼不符或無法讀取。請先備份再核對來源，勿直接覆寫。若為隱藏的上一版備份，請參閱 ZhiyiBopomo.md「更新與輸入來源」。" ;;
  esac
}
DISPLAY_NAME="$NAME"
if [ "$EXECUTABLE" = ZhiyiBopomo ]; then
  [ ! -L "$IM" ] && [ ! -L "$PREV" ] || fail "知意安裝目錄或備份是連結，已停止。"
  installed=''
  for candidate in "知意注音" "Zhiyi Bopomo"; do
    path="$IM/$candidate.app"
    [ ! -L "$path" ] || fail "$path 是連結，已停止。"
    [ -e "$path" ] || continue
    [ -z "$installed" ] || fail "找到兩份知意。請先在「活動監視器」核對執行中的 ZhiyiBopomo 路徑，依 ZhiyiBopomo.md「更新與輸入來源」處理。"
    check_zhiyi_bundle "$path"
    installed="$candidate"
  done
  # A previous version is rotated only when replacing an installed copy.
  if [ -n "$installed" ] && [ -e "$PREV" ]; then check_zhiyi_bundle "$PREV"; fi
  NAME="${installed:-$NAME}"
fi
DEST="$IM/$NAME.app"
SYSTEM_IM="/Library/Input Methods"
NO_COPY="${SHANJIE_INSTALL_NO_COPY:-}"
# Before anything else touches the system. Files-only mode (the tests) installs stubs that are not signed.
if [ "$ID" = "$SHIPPING_ID" ] && [ "${SHANJIE_INSTALL_FILES_ONLY:-}" != 1 ]; then
  SIG="$(codesign -dv --verbose=2 "$SRC" 2>&1)" \
    || fail "$SRC has the shipping bundle ID but codesign cannot read its signature; refusing. For a local build use the development ID: make bundle"
  grep -q '^Authority=Developer ID Application: ' <<<"$SIG" && grep -qx 'TeamIdentifier=2LJ882GPY8' <<<"$SIG" \
    || fail "$SRC has the shipping bundle ID but is not signed with this project's Developer ID (team 2LJ882GPY8); refusing. For a local build use the development ID: make bundle"
fi

# Only a real install may touch the system (LaunchServices, running processes, the input source
# registry). With HOME pointed anywhere other than this account's home directory, as the tests do,
# the script refuses unless SHANJIE_INSTALL_FILES_ONLY=1, which stops before any of that. A stray
# registration of an unsigned bundle makes macOS show "shanjie.app is damaged" dialogs on the
# user's screen (seen when a review agent ran a copied binary inside such a bundle).
FILES_ONLY="${SHANJIE_INSTALL_FILES_ONLY:-}"
ACCOUNT_HOME="$(dscl . -read "/Users/$(id -un)" NFSHomeDirectory 2>/dev/null | awk '{print $2}')"
if [ "$FILES_ONLY" != 1 ]; then
  [ -n "$ACCOUNT_HOME" ] && [ "$(cd "$HOME" && pwd -P)" = "$(cd "$ACCOUNT_HOME" && pwd -P)" ] \
    || fail "HOME is not this account's home directory; refusing to install (tests set SHANJIE_INSTALL_FILES_ONLY=1)"
else
  # Tests point this at a stand-in that only records calls, as a tripwire: files-only mode must
  # never call lsregister. Ignored outside files-only mode.
  LSREGISTER="${SHANJIE_TEST_LSREGISTER:-$LSREGISTER}"
  # A stand-in for /Library/Input Methods (tests only; ignored outside files-only mode).
  SYSTEM_IM="${SHANJIE_TEST_SYSTEM_IM:-$SYSTEM_IM}"
fi
unregister() { [ "$FILES_ONLY" = 1 ] || "$LSREGISTER" -u "$1" 2>/dev/null || true; }

if [ "$NO_COPY" = 1 ]; then
  [ "$ID" = "$SHIPPING_ID" ] && [ "$SRC" = "$SYSTEM_IM/善解輸入法.app" ] \
    || fail "SHANJIE_INSTALL_NO_COPY=1 takes only $SYSTEM_IM/善解輸入法.app (the installer's user stage)"
elif [ "$ID" = "$SHIPPING_ID" ] && { [ -e "$SYSTEM_IM/善解輸入法.app" ] || [ -L "$SYSTEM_IM/善解輸入法.app" ]; }; then
  # docs/spec/install-and-update.md §5.3: one copy of the shipping ID per Mac. Nothing is changed.
  echo "error: 善解輸入法 is already installed for this Mac in $SYSTEM_IM, so it is not installed into your account too." >&2
  echo "To install it for your account only, remove this Mac's copy first (an administrator password is needed), then run this again:" >&2
  echo "  sudo rm -rf \"$SYSTEM_IM/善解輸入法.app\" \"$SYSTEM_IM/.shanjie-previous\"" >&2
  exit 1
fi

# The only paths this script removes or moves, all inside ~/Library/Input Methods: the installed
# bundle (DEST), the bundle under its earlier name (LEGACY, shipping ID only; empty for
# the development ID, and `[ -e "" ]` is false), staging directories and the kept previous version
# (PREV). The helper directory names do not end in .app (the staging directory does contain a
# $NAME.app while the copy runs).
mkdir -p "$IM"
# A run killed outright (SIGKILL, power loss) can leave a .shanjie-staging-* behind; it is not
# removed automatically, because a concurrent run's live staging directory looks the same.

# 1. Copy the new bundle to a fresh staging directory next to the destination. A failed copy
#    leaves the installed bundle untouched.
STAGE=
[ "$NO_COPY" = 1 ] || STAGE="$(mktemp -d "$IM/.shanjie-staging-XXXXXX")"
MOVED=
KEPT=
cleanup() {
  # Only if the script stops after the old bundle was actually moved aside (MOVED, set once that
  # mv succeeded) but before the new one moved in: put the new one in place, so the user is not
  # left without an installed copy. Never on a failed copy, where the staged bundle may be
  # incomplete; and not keyed on "$DEST is missing", which is also true when only the legacy
  # shanjie.app was installed.
  if [ -n "$STAGE" ] && [ -n "$MOVED" ] && [ ! -e "$DEST" ] && [ -d "$STAGE/$NAME.app" ]; then
    mv "$STAGE/$NAME.app" "$DEST" || true
    # Not "rerun the script": that would keep this version as the previous one and drop the real one.
    echo "interrupted: the new version is in place but not registered. Run:" >&2
    echo "  $LSREGISTER -f ~/Library/Input\\ Methods/\"$NAME.app\"" >&2
    echo "  ~/Library/Input\\ Methods/\"$NAME.app\"/Contents/MacOS/$EXECUTABLE install" >&2
  fi
  [ -z "$STAGE" ] || rm -rf "$STAGE"
}
trap cleanup EXIT
[ "$NO_COPY" = 1 ] || ditto "$SRC" "$STAGE/$NAME.app"

# 2. Keep the previous version as PREV (replacing an older one kept there), then move the new
#    bundle into place. The previous version is the installed DEST, or, when only the legacy
#    shanjie.app is installed (shipping ID), that one. It is moved aside first and then unregistered
#    from LaunchServices, and the new one is registered in step 3, so the system resolves the
#    bundle ID to the installed copy. Not measured on a real system yet; the user's install test
#    checks which copy runs.
OLD=
if [ -e "$DEST" ]; then OLD="$DEST"; elif [ -e "$LEGACY" ]; then OLD="$LEGACY"; fi
if [ -n "$OLD" ]; then
  if [ -e "$PREV" ]; then
    chmod -R u+w "$PREV"   # a read-only directory must not block upgrades
    rm -rf "$PREV"
  fi
  if [ "$NO_COPY" = 1 ]; then
    # The user stage (docs/spec/install-and-update.md §5.7): unregistered where it is, then moved;
    # the /Library copy is already in place and is registered below.
    unregister "$OLD"
    mv "$OLD" "$PREV"
  else
    # Move first, unregister after: if the move fails, the old bundle stays registered where it is.
    mv "$OLD" "$PREV"
    MOVED=1
    unregister "$PREV"
  fi
  KEPT=1
fi
[ "$NO_COPY" = 1 ] || mv "$STAGE/$NAME.app" "$DEST"
MOVED=
[ "$KEPT" = 1 ] && echo "previous version kept at ~/Library/Input Methods/$(basename "$PREV")"
# Both names were installed: the new-name copy was kept above, so the legacy one is only removed.
# A failure here only warns: the new bundle is already in place and must still be registered.
if [ -e "$LEGACY" ]; then
  unregister "$LEGACY"
  if chmod -R u+w "$LEGACY" && rm -rf "$LEGACY"; then
    echo "removed the earlier shanjie.app"
  else
    echo "warning: could not delete ~/Library/Input Methods/shanjie.app; delete it by hand" >&2
  fi
fi

if [ "$EXECUTABLE" = ZhiyiBopomo ]; then
  echo "啟用知意注音後，在「文字編輯」的空白文件切到知意，關閉大寫鎖定，打 2u4u4wu6 應出現「第一題」。"
  echo "若只有某個 App 會跳回 ABC，請先儲存工作，用 ⌘Q 結束該 App 再重開。若仍無法切換，請儲存工作後登出 Mac 再登入，不必重裝。"
fi

# Test hook (scripts/test-install-ime.sh): stop after the file swap, before touching running
# processes or the input source registry.
if [ "$FILES_ONLY" = 1 ]; then
  if [ "$NO_COPY" = 1 ]; then echo "files only: moved this account's copy aside for $SRC"; else echo "files only: installed to $DEST"; fi
  exit 0
fi

# 3. Register the new bundle with LaunchServices (after the test hook: tests must not register
#    anything), then stop the running old copy, matched by its full path (regex characters in HOME
#    escaped): for the shipping ID under either name, for the development ID only its own folder,
#    so installing a development build never stops the shipping copy. None running is fine.
REGISTERED="$DEST"
[ "$NO_COPY" = 1 ] && REGISTERED="$SRC"
"$LSREGISTER" -f "$REGISTERED" 2>/dev/null \
  || echo "warning: lsregister -f failed; log out and back in if the old version keeps running" >&2
REAL_HOME="$(cd "$HOME" && pwd -P)"
NAMES='(善解輸入法|shanjie)'
[ "$ID" = "$SHIPPING_ID" ] || NAMES="$NAME"   # full-width parentheses are not regex characters
esc() { printf '%s' "$1" | sed 's/[][\.*^$+?(){}|]/\\&/g'; }
LOCATIONS="$(esc "$REAL_HOME/Library/Input Methods/")"
# The shipping ID may also run from /Library (docs/spec/install-and-update.md §5.7); -U keeps it to this account.
[ "$ID" = "$SHIPPING_ID" ] && LOCATIONS="($LOCATIONS|$(esc "$SYSTEM_IM/"))"
# The first 知意注音 builds used the upstream executable name in this same app folder.
PROCESS="$EXECUTABLE"
[ "$EXECUTABLE" != ZhiyiBopomo ] || PROCESS='(ZhiyiBopomo|shanjie)'
PATTERN="^$LOCATIONS$NAMES\\.app/Contents/MacOS/$PROCESS( |\$)"
ME="$(id -u)"
rc=0
pkill -U "$ME" -f "$PATTERN" || rc=$?
[ "$rc" -eq 0 ] || [ "$rc" -eq 1 ] || fail "pkill failed ($rc)"
# Wait for it to exit, so the new process can take over the input method's connection name.
for _ in 1 2 3 4 5 6 7 8 9 10; do pgrep -U "$ME" -f "$PATTERN" >/dev/null || break; sleep 0.5; done
pgrep -U "$ME" -f "$PATTERN" >/dev/null \
  && echo "warning: $EXECUTABLE is still running after 5 s; if the old version keeps serving input, log out and back in" >&2

# The installer app (docs/spec/install-and-update.md §6.1) registers and enables in its own
# process, so it stops here, after the file swap, lsregister -f and stopping the old process.
# Files-only mode exits earlier, before step 3, so it takes precedence.
if [ "${SHANJIE_INSTALL_SKIP_REGISTER:-}" = 1 ] || [ "$NO_COPY" = 1 ]; then
  echo "files and processes done; registration skipped"
  exit 0
fi

# 4. Register, enable the input mode and disable the old two modes, from the installed copy. The
#    exit code is kept, not swallowed: 3 means the system has not accepted the input method yet
#    (add it in System Settings > Keyboard > Input Sources) or has not loaded the new input mode
#    list. docs/spec/install-and-update.md §5.8: `install` registers only when the system does not know the
#    mode yet, so an update of an enabled copy changes nothing and prints "registration skipped".
rc=0
"$DEST/Contents/MacOS/$EXECUTABLE" install || rc=$?
if [ "$rc" -eq 3 ]; then
  # Not accepted yet is fixed in System Settings, not by running anything again; rerunning the
  # whole script would keep the version just installed as the previous one and delete the real
  # previous version.
  echo "系統尚未啟用輸入法。請到「系統設定 → 鍵盤 → 文字輸入 → 編輯」按「＋」，選「繁體中文」裡的「${DISPLAY_NAME}」，按「加入」。" >&2
  echo "若清單中仍找不到，請儲存工作，登出再登入後重試。無須重新安裝。" >&2
  exit 3
fi
if [ "$rc" -ne 0 ]; then
  echo "error: registering the input method failed." >&2
  # Checked on disk, not by KEPT: an earlier run killed between the two renames also leaves one.
  if [ -d "$PREV" ] && grep -q '\.standard<' "$PREV/Contents/Info.plist" 2>/dev/null; then
    # The kept version is a two-mode build from before the single input mode; its own install skips
    # registration when the bundle ID is known, so TIS must reload the bundle after a log out.
    echo "The previous version is the earlier two-mode build. To go back to it:" >&2
    echo "  rm -rf ~/Library/Input\\ Methods/善解輸入法.app" >&2
    echo "  mv ~/Library/Input\\ Methods/.shanjie-previous ~/Library/Input\\ Methods/shanjie.app" >&2
    echo "  $LSREGISTER -f ~/Library/Input\\ Methods/shanjie.app" >&2
    echo "  then log out and back in, and add 善解（標準） or 善解（倚天） in System Settings > Keyboard > Input Sources" >&2
  elif [ -d "$PREV" ]; then
    PREV_EXECUTABLE="$EXECUTABLE"
    [ ! -x "$PREV/Contents/MacOS/shanjie" ] || PREV_EXECUTABLE=shanjie
    echo "To go back to the previous version:" >&2
    echo "  rm -rf ~/Library/Input\\ Methods/\"$NAME.app\"" >&2
    echo "  mv ~/Library/Input\\ Methods/$(basename "$PREV") ~/Library/Input\\ Methods/\"$NAME.app\"" >&2
    echo "  $LSREGISTER -f ~/Library/Input\\ Methods/\"$NAME.app\"" >&2
    echo "  pkill -f '$PATTERN'" >&2
    echo "  ~/Library/Input\\ Methods/\"$NAME.app\"/Contents/MacOS/$PREV_EXECUTABLE install" >&2
  fi
  # docs/spec/install-and-update.md §9.2: the first sandboxed run moved the data, so an older version without
  # the sandbox starts empty.
  if [ -d "$PREV" ] && [ "$ID" = "$SHIPPING_ID" ]; then
    echo "If the previous version is one without the App Sandbox (0.4.x or earlier), it starts with no" >&2
    echo "learned words and default settings: the sandboxed version moved them into" >&2
    echo "~/Library/Containers/$SHIPPING_ID on its first run. What the older version learns stays in the" >&2
    echo "old place and is not moved again on the next upgrade. To move the data back:" >&2
    echo "https://github.com/Nanako0129/BopoMola/blob/main/docs/sandbox-restore.md" >&2
  fi
  exit 1
fi

if [ "$EXECUTABLE" = ZhiyiBopomo ]; then
  echo "知意注音已啟用。可用 Control＋空白鍵切換知意與 ABC。"
  exit 0
fi

echo
echo "Next: if $NAME is not in System Settings > Keyboard > Input Sources yet, open it, press +,"
echo "choose $NAME under 繁體中文 and press 加入. Nothing to do if it is already there."

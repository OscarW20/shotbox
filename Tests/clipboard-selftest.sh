#!/bin/zsh
# Checks that Tests/clipboard.js and Tests/e2e.sh never lose your clipboard, including when things fail.
# Your own clipboard is backed up first and put back at the end (backup kept if that fails).
# Usage: Tests/clipboard-selftest.sh   (from anywhere; run scripts/build-app.sh first for case 5)
set -u
cd "${0:A:h}/.."
JS=Tests/clipboard.js
T=$(mktemp -d /tmp/shotbox-clip-selftest.XXXX)
pass=0; fail=0
ok()  { echo "PASS  $1"; pass=$((pass+1)); }
bad() { echo "FAIL  $1"; fail=$((fail+1)); }
cb()  { osascript -l JavaScript $JS "$@" >/dev/null 2>&1; }
info() { osascript -e 'clipboard info' 2>/dev/null; }

cb save $T/user || { echo "Couldn't back up your clipboard; stopping before touching anything."; rm -rf $T; exit 1; }
finish() {
  if cb restore $T/user; then rm -rf $T; else echo "ERROR your clipboard backup is kept in $T/user"; exit 3; fi
}
trap finish EXIT
trap 'exit 130' INT TERM

# A multi-format image + text clipboard to work with.
sips -s format png -z 64 64 /System/Library/CoreServices/CoreTypes.bundle/Contents/Resources/GenericDocumentIcon.icns --out $T/i.png >/dev/null 2>&1
osascript -e "set the clipboard to (read (POSIX file \"$T/i.png\") as «class PNGf»)"
before=$(info)

# 1. round trip keeps images
cb save $T/a && osascript -e 'set the clipboard to "x"' && cb restore $T/a && [[ "$(info)" == "$before" ]] \
  && ok "round trip keeps image clipboard" || bad "round trip changed clipboard: $(info)"

# 2. save to an unwritable place fails and writes no manifest
mkdir -p $T/ro; chmod 500 $T/ro
cb save $T/ro/b; st=$?
[[ $st -ne 0 && ! -e $T/ro/b/manifest.json ]] && ok "failed backup write is reported (exit $st), no manifest" || bad "failed backup write not reported"
chmod 700 $T/ro

# 3. damaged backup: restore fails, clipboard untouched, backup files kept
cb save $T/c; rm -f $T/c/0-0.bin; osascript -e 'set the clipboard to "sentinel"'
cb restore $T/c; st=$?
[[ $st -ne 0 && "$(pbpaste)" == sentinel && -e $T/c/manifest.json ]] \
  && ok "damaged backup: restore fails (exit $st), clipboard and backup untouched" || bad "damaged backup not handled"

# 4. missing backup: restore fails
cb restore $T/nope; [[ $? -ne 0 ]] && ok "missing backup: restore fails" || bad "missing backup restored 'successfully'"

# 5. e2e.sh with a broken restore: non-zero exit, backup kept and named
if [[ -x dist/Shotbox.app/Contents/MacOS/Shotbox ]]; then
  osascript -e "set the clipboard to (read (POSIX file \"$T/i.png\") as «class PNGf»)"
  out=$(SHOTBOX_E2E_BREAK_RESTORE=1 Tests/e2e.sh 2>&1); st=$?
  kept=$(print -r -- "$out" | sed -n 's/.*backup is kept in //p' | head -1)
  [[ $st -eq 3 && -n $kept && -e $kept/manifest.json ]] \
    && ok "e2e.sh: failed restore exits 3 and keeps the backup" || bad "e2e.sh failed restore: exit $st, kept='$kept'"
  [[ -n $kept ]] && rm -rf ${kept:h}
  # 6. e2e.sh normal run restores the image clipboard
  osascript -e "set the clipboard to (read (POSIX file \"$T/i.png\") as «class PNGf»)"
  Tests/e2e.sh >/dev/null 2>&1; st=$?
  [[ $st -eq 0 && "$(info)" == "$before" ]] && ok "e2e.sh: passes and restores image clipboard" || bad "e2e.sh normal run: exit $st, clipboard $(info)"
else
  echo "SKIP  e2e.sh cases (build the app first)"
fi

echo "---- $pass passed, $fail failed"
[[ $fail -eq 0 ]]

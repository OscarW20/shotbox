#!/bin/zsh
# Shotbox end-to-end smoke test against a scratch folder.
# Safe to run on your own Mac:
#  - settings are passed as launch arguments (argument domain), so nothing is written to or
#    deleted from your saved Shotbox preferences;
#  - the whole clipboard (text, images, files) is saved first and restored at the end;
#  - cleanup runs on any exit, including failures and Ctrl-C.
# It quits a running Shotbox and relaunches yours afterwards if one was running.
# Usage (from the workspace root, after scripts/build-app.sh): Tests/e2e.sh
set -u
cd "${0:A:h}/.."
APP=dist/Shotbox.app/Contents/MacOS/Shotbox
[[ -x $APP ]] || { echo "Build first: scripts/build-app.sh"; exit 1; }
WORK=$(mktemp -d /tmp/shotbox-e2e.XXXX)
SCRATCH=$WORK/shots; CLIP=$WORK/clipboard; mkdir -p $SCRATCH
pass=0; fail=0
ok()  { echo "PASS  $1"; pass=$((pass+1)); }
bad() { echo "FAIL  $1"; fail=$((fail+1)); }

was_running=$(pgrep -x Shotbox | head -1); was_path=""
[[ -n $was_running ]] && was_path=$(ps -o comm= -p $was_running)
osascript -l JavaScript Tests/clipboard.js save $CLIP >/dev/null || { echo "Couldn't back up the clipboard; stopping before touching anything."; rm -rf $WORK; exit 1; }

cleanup() {
  local st=0
  pkill -x Shotbox 2>/dev/null
  # Test hook for Tests/clipboard-selftest.sh: simulate a damaged backup.
  [[ -n ${SHOTBOX_E2E_BREAK_RESTORE:-} ]] && rm -f $CLIP/0-0.bin
  if osascript -l JavaScript Tests/clipboard.js restore $CLIP >/dev/null; then
    rm -rf $CLIP
  else
    echo "ERROR clipboard NOT restored. Your backup is kept in $CLIP"
    echo "      restore it with: osascript -l JavaScript Tests/clipboard.js restore $CLIP"
    st=3
  fi
  [[ -n $was_path ]] && { "$was_path" >/dev/null 2>&1 &! }
  rm -rf $SCRATCH $WORK/base.png; rmdir $WORK 2>/dev/null
  return $st
}
trap 'cleanup || exit 3' EXIT
trap 'exit 130' INT TERM

BASE=$WORK/base.png
# A real PNG made from a system icon (no screen capture, so no Screen Recording permission needed).
sips -s format png -z 300 400 /System/Library/CoreServices/CoreTypes.bundle/Contents/Resources/GenericDocumentIcon.icns --out $BASE >/dev/null 2>&1
[[ -s $BASE ]] || { echo "Couldn't make a test image"; exit 1; }
img() { cp $BASE "$1"; }
launch() {   # launch with test settings in the argument domain only
  pkill -x Shotbox; sleep 0.5
  "$APP" -customFolderPath "$SCRATCH" -onboardingDone YES -showToast YES "$@" >/dev/null 2>&1 &!
  sleep 2; PID=$(pgrep -x Shotbox | head -1)
}
clipkind() { osascript -e 'clipboard info' 2>/dev/null; }

for i in 1 2 3; do img "$SCRATCH/Screenshot 2026-12-07 at 10.0$i.00.png"; done

# auto-copy OFF: clipboard untouched
launch -autoCopy NO
[[ -n ${PID:-} ]] && ok "app launches (pid $PID)" || { bad "app launches"; exit 1; }
echo -n "shotbox-sentinel" | pbcopy
img "$SCRATCH/Screenshot 2026-12-07 at 11.00.00.png"; sleep 1.5
[[ "$(pbpaste)" == "shotbox-sentinel" ]] && ok "auto-copy off leaves clipboard alone" || bad "auto-copy off changed clipboard: $(clipkind)"

# no network
[[ -z "$(lsof -nP -i -a -p $PID 2>/dev/null)" ]] && ok "no network sockets" || bad "network sockets open"

# auto-copy ON: image on clipboard
launch -autoCopy YES
echo -n "shotbox-sentinel" | pbcopy
img "$SCRATCH/Screenshot 2026-12-07 at 11.01.00.png"; sleep 1.5
clipkind | grep -qiE 'PNGf|TIFF|furl' && ok "auto-copy on puts image on clipboard" || bad "auto-copy on: clipboard is $(clipkind)"

echo "---- $pass passed, $fail failed. Toast, panel, drag and hotkey are manual: see TEST_REPORT.md."
[[ $fail -eq 0 ]]

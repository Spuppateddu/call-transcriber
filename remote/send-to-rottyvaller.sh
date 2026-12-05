#!/usr/bin/env bash
#
# Copy a recorded session from this PC to rottyvaller, check the copy, and start
# the transcription + summary there. After "SAFE TO TURN OFF" this PC is no
# longer needed: rottyvaller finishes alone.
#
#   remote/send-to-rottyvaller.sh                      # latest local session
#   remote/send-to-rottyvaller.sh 2026-10-14_21-00-00  # a given one
#   LANG_CODE=en remote/send-to-rottyvaller.sh         # language (default: it)
#
set -euo pipefail

HOST="ale@192.168.8.90"
LOCAL_SESSIONS="$HOME/code/call-transcriber/sessions"
REMOTE_SESSIONS="code/call-transcriber/sessions"   # relative to ~ on rottyvaller
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LANG_CODE="${LANG_CODE:-it}"
MODEL="${MODEL:-medium}"

STAMP="${1:-}"
if [ -z "$STAMP" ]; then
    STAMP="$(ls -1 "$LOCAL_SESSIONS" 2>/dev/null | sort | tail -n 1)"
fi
STAMP="$(basename "$STAMP")"
SRC="$LOCAL_SESSIONS/$STAMP"
[ -n "$STAMP" ] && [ -d "$SRC" ] || { echo "ERROR: no session '$STAMP' in $LOCAL_SESSIONS" >&2; exit 1; }

# Refuse a session that is still recording, or whose .raw was never converted.
if ls "$SRC"/*.raw >/dev/null 2>&1; then
    echo "ERROR: $SRC still has .raw files." >&2
    echo "       Either it is still recording (stop it with Ctrl+C first)," >&2
    echo "       or the .wav conversion failed — see start.sh's message." >&2
    exit 1
fi
WAVS=()
for f in mic.wav pc.wav; do [ -f "$SRC/$f" ] && WAVS+=("$f"); done
[ "${#WAVS[@]}" -gt 0 ] || { echo "ERROR: no mic.wav / pc.wav in $SRC" >&2; exit 1; }

echo "==> Session:  $STAMP  ($(du -sh "$SRC" | cut -f1))"
echo "==> Copying to $HOST:~/$REMOTE_SESSIONS/$STAMP ..."
ssh "$HOST" "umask 077; mkdir -p ~/$REMOTE_SESSIONS/$STAMP"
rsync -a --partial --info=progress2 "$SRC/" "$HOST:$REMOTE_SESSIONS/$STAMP/"
rsync -a "$HERE/remote-job.sh" "$HOST:$REMOTE_SESSIONS/$STAMP/remote-job.sh"

echo "==> Checking the copy (sha256)..."
LOCAL_SUM="$(cd "$SRC" && sha256sum "${WAVS[@]}")"
REMOTE_SUM="$(ssh "$HOST" "cd ~/$REMOTE_SESSIONS/$STAMP && sha256sum ${WAVS[*]}")"
if [ "$LOCAL_SUM" != "$REMOTE_SUM" ]; then
    echo "ERROR: the copy on rottyvaller does not match. Do NOT turn off this PC." >&2
    echo "local:"  >&2; echo "$LOCAL_SUM"  >&2
    echo "remote:" >&2; echo "$REMOTE_SUM" >&2
    exit 1
fi
echo "    match."

echo "==> Starting transcription + summary on rottyvaller (language: $LANG_CODE, model: $MODEL)..."
ssh "$HOST" "cd ~/$REMOTE_SESSIONS/$STAMP && rm -f remote.status && \
    LANG_CODE='$LANG_CODE' MODEL='$MODEL' setsid nohup bash remote-job.sh </dev/null >/dev/null 2>&1 &"
sleep 3
STATE="$(ssh "$HOST" "cat ~/$REMOTE_SESSIONS/$STAMP/remote.status 2>/dev/null" || true)"
echo "    remote status: ${STATE:-<none yet>}"
case "$STATE" in
    transcribing|summarizing|done*) ;;
    *) echo "ERROR: the job did not start. Check remote.log on rottyvaller." >&2; exit 1 ;;
esac

echo
echo "==> SAFE TO TURN OFF THIS PC. rottyvaller finishes alone."
echo "    Check progress with:  remote/status.sh $STAMP"
echo "    Results on rottyvaller: ~/$REMOTE_SESSIONS/$STAMP/{transcript.txt,summary.txt}"

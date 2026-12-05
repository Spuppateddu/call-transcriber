#!/usr/bin/env bash
#
# Runs ON ROTTYVALLER, inside one session folder, detached from ssh.
# send-to-rottyvaller.sh copies it into the session and starts it.
#   1) transcribe mic.wav + pc.wav -> transcript.txt   (whisper, call-transcriber)
#   2) summarize transcript.txt    -> summary.txt      (claude -p)
# Progress: remote.log. State: remote.status
#   transcribing -> summarizing -> done   (or failed: <step>)
#
set -uo pipefail

DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO="$HOME/code/call-transcriber"
CLAUDE="$HOME/.local/bin/claude"
LANG_CODE="${LANG_CODE:-it}"
MODEL="${MODEL:-medium}"
LOG="$DIR/remote.log"
STATUS="$DIR/remote.status"

umask 077
exec >>"$LOG" 2>&1
status() { echo "$1" > "$STATUS"; }
fail()   { status "failed: $1"; echo "==> FAILED at: $1  ($(date '+%F %T'))"; exit 1; }

echo "==> Started $(date '+%F %T') on $(hostname)  (language: $LANG_CODE, model: $MODEL)"

status transcribing
LANG_CODE="$LANG_CODE" MODEL="$MODEL" nice -n 5 "$REPO/transcribe.sh" "$DIR" || fail transcribe
echo "==> Transcribed $(date '+%F %T')"

LINES="$(grep -c '^\[' "$DIR/transcript.txt" || true)"
if [ "$LINES" -eq 0 ]; then
    echo "==> Empty transcript: no summary to write."
    status "done (empty transcript, no summary)"
    exit 0
fi

status summarizing
PROMPT="On stdin is the transcript of a recorded conversation (a work call, a meeting, an interview or a tabletop RPG session), made automatically from audio, so it has transcription errors: fix them silently from context. [ME] is the person who recorded, [THEM] is everyone else.
Write a thorough summary as PLAIN TEXT (no markdown): start with a title line 'RIASSUNTO — <what it was> (registrazione $(basename "$DIR"))' translated into the transcript's language, then what the conversation was about, the main points and events in chronological order, decisions, questions and answers, names, numbers and dates, disagreements and anything left open. If there are tasks or next steps, list them at the end.
Write in the SAME LANGUAGE as the transcript. Output only the summary."
"$CLAUDE" -p "$PROMPT" < "$DIR/transcript.txt" > "$DIR/summary.txt.part" || fail summary
[ -s "$DIR/summary.txt.part" ] || fail "summary (empty output)"
mv "$DIR/summary.txt.part" "$DIR/summary.txt"

echo "==> Summary written $(date '+%F %T')"
echo "==> Finished $(date '+%F %T')"
status done

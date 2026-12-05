#!/usr/bin/env bash
# Show the state of the rottyvaller job for a session (default: latest there).
#   remote/status.sh [<session-stamp>]
set -euo pipefail
HOST="ale@192.168.8.90"
STAMP="${1:-}"
ssh "$HOST" "cd ~/code/call-transcriber/sessions && S='$STAMP' && \
    { [ -n \"\$S\" ] || S=\"\$(ls -1d */ | sort | tail -n 1)\"; } && S=\"\${S%/}\" && \
    echo \"session: \$S\" && echo \"status:  \$(cat \$S/remote.status 2>/dev/null || echo '<no job>')\" && \
    echo '--- remote.log (last 10 lines)' && tail -n 10 \$S/remote.log 2>/dev/null; \
    echo '--- whisper running:' && (pgrep -a whisper-cli || echo none)"

#!/bin/sh
# -------------------------------------------------------------
# ntfy 알림 전송
# 실행 서버: 15번 서버 (raspberrypi)
# /usr/local/bin/homeserver-notify.sh "<title(ASCII)>" "<message>"
#
# 설정 파일: ~/.config/homeserver-notify.env (git에 올리지 않음)
#   NTFY_URL=https://<ntfy-host>/<topic>
#   NTFY_TOKEN=<access token>   # ntfy 인증 사용 시
# -------------------------------------------------------------
CONF="$HOME/.config/homeserver-notify.env"
if [ ! -f "$CONF" ]; then
    echo "homeserver-notify: $CONF not found" >&2
    exit 1
fi
. "$CONF"

TITLE="$1"
MESSAGE="$2"
set -- -fsS -m 15 -H "Title: $TITLE" -H "Priority: high" -H "Tags: warning" -d "$MESSAGE"
if [ -n "$NTFY_TOKEN" ]; then
    set -- "$@" -H "Authorization: Bearer $NTFY_TOKEN"
fi
curl "$@" "$NTFY_URL" > /dev/null

#!/usr/bin/env bash
# ardot_bridge.sh — 云端沙箱直连 Ardot 授权闭环辅助脚本
# 用法:
#   ardot_bridge.sh status                    # 探测宿主端口 + 查 ardot-remote 授权状态
#   ardot_bridge.sh authorize [name]          # 拉官方 PKCE 授权链接（打印给用户点）
#   ardot_bridge.sh replay '<回调URL>' [name]  # 回放回调给宿主换 Token（不落盘、不回显参数）
#   ardot_bridge.sh wait [秒数] [name]         # 轮询等待 connected（默认 60s）
# 凭据边界: 本脚本不读取/不存储/不打印任何 Token; code/state 仅在内存中传递。

set -euo pipefail

NAME="${2:-ardot-remote}"
MCP_URL="https://ardot.tencent.com/mcp"

# 探测宿主内部端点所在端口: 遍历本机监听端口, 试 /internal/mcp/status
find_host_port() {
  local ports
  if command -v ss >/dev/null 2>&1; then
    ports=$(ss -ltn 2>/dev/null | awk 'NR>1{split($4,a,":"); print a[length(a)]}' | sort -u)
  else
    ports=$(netstat -ltn 2>/dev/null | awk 'NR>2{split($4,a,":"); print a[length(a)]}' | sort -u)
  fi
  local p
  while IFS= read -r p; do
    [ -z "$p" ] && continue
    if resp=$(curl -sS -m 3 -X POST "http://127.0.0.1:$p/internal/mcp/status" \
        -H 'Content-Type: application/json' -H 'x-codebuddy-request: 1' \
        --data "{\"name\":\"$NAME\"}" 2>/dev/null) && \
       echo "$resp" | grep -qE '"(status|needsAuth|name)"'; then
      echo "$p"
      return 0
    fi
  done <<< "$ports"
  return 1
}

host_status() {
  local port="$1"
  curl -sS -m 8 -X POST "http://127.0.0.1:$port/internal/mcp/status" \
    -H 'Content-Type: application/json' -H 'x-codebuddy-request: 1' \
    --data "{\"name\":\"$NAME\"}" 2>/dev/null
}

cmd_status() {
  local port
  if ! port=$(find_host_port); then
    echo "ERROR: 未找到宿主内部端点(宿主可能刚重启, 稍候重试或查日志 endpoint ready)" >&2
    exit 2
  fi
  local st
  st=$(host_status "$port")
  local state="unknown"
  if echo "$st" | grep -qi '"status"[[:space:]]*:[[:space:]]*"connected"'; then
    state="connected"
  elif echo "$st" | grep -qiE 'unauthorized|needsAuth|Needs authentication'; then
    state="needsAuth"
  fi
  echo "port=$port"
  echo "state=$state"
  echo "raw=$st"
  [ "$state" = "connected" ]
}

cmd_authorize() {
  local port
  if ! port=$(find_host_port); then
    echo "ERROR: 未找到宿主内部端点" >&2
    exit 2
  fi
  # 只输出授权链接本身(公开一次性 PKCE 参数, 可安全交给用户点击)
  curl -sS -m 10 -X POST "http://127.0.0.1:$port/internal/mcp/oauth/authorize" \
    -H 'Content-Type: application/json' -H 'x-codebuddy-request: 1' \
    --data "{\"name\":\"$NAME\"}" 2>/dev/null | grep -oE 'https://ardot\.tencent\.com/oauth/authorize\?[^"]+'
}

cmd_replay() {
  local url="${1:-}"
  if [ -z "$url" ]; then
    echo "用法: ardot_bridge.sh replay '<http://127.0.0.1:端口/mcp/oauth/callback?code=…&state=…>'" >&2
    exit 1
  fi
  # 校验是本机回环回调, 防止误回放外部地址
  case "$url" in
    http://127.0.0.1:*/mcp/oauth/callback*) : ;;
    *) echo "ERROR: 回调串必须是 127.0.0.1 的 /mcp/oauth/callback 地址" >&2; exit 1 ;;
  esac
  # 原样回放, 输出只保留页面成功/失败标志, 不回显 code/state
  curl -sS -m 20 -o /tmp/.ardot_cb_result.html -w "http=%{http_code}\n" "$url" 2>/dev/null || true
  if grep -qiE 'success|authenticated|connected' /tmp/.ardot_cb_result.html 2>/dev/null; then
    echo "replay=ok"
  else
    echo "replay=check (回放已发出, 用 status 确认连接状态)"
  fi
  rm -f /tmp/.ardot_cb_result.html
  # 回放后立刻回读状态
  sleep 2
  cmd_status || true
}

cmd_wait() {
  local secs="${1:-60}"
  local deadline=$((SECONDS + secs))
  while [ $SECONDS -lt $deadline ]; do
    if cmd_status >/dev/null 2>&1; then
      cmd_status
      return 0
    fi
    sleep 3
  done
  echo "wait=timeout (仍未 connected)" >&2
  return 1
}

case "${1:-}" in
  status)   cmd_status ;;
  authorize) cmd_authorize ;;
  replay)   cmd_replay "${2:-}" ;;
  wait)     cmd_wait "${2:-60}" ;;
  *)
    grep '^#   ardot_bridge.sh' "$0" | sed 's/^# *//'
    exit 1
    ;;
esac

#!/bin/sh
# smoke.sh — end-to-end check of bweb against a live blood-browser page API.
#   BWEB_SERVER=http://127.0.0.1:9223 BIN=./target/bweb scripts/smoke.sh
set -eu

BIN="${BIN:-./target/bweb}"
SRV="${BWEB_SERVER:-http://127.0.0.1:9223}"
URL="${SMOKE_URL:-https://example.com}"
TMP="${TMPDIR:-/tmp}/bweb-smoke.$$"
mkdir -p "$TMP"
trap 'rm -rf "$TMP"' EXIT

fail() { echo "SMOKE FAIL: $*" >&2; exit 1; }

[ -x "$BIN" ] || fail "no binary at $BIN (build: blood build bweb.main -o target/bweb)"

echo "[1] doctor"
"$BIN" --server "$SRV" doctor | grep -q '"ok":true' || fail "doctor: $("$BIN" --server "$SRV" doctor)"

echo "[2] md / text / html"
"$BIN" --server "$SRV" md "$URL" | grep -qi 'example' || fail "md returned no content"
"$BIN" --server "$SRV" text "$URL" | grep -qi 'example' || fail "text returned no content"
"$BIN" --server "$SRV" html "$URL" | grep -q '<html' || fail "html is not HTML"

echo "[3] links / meta / extract / eval"
"$BIN" --server "$SRV" links "$URL" | grep -q '"url"' || fail "links: no url field"
"$BIN" --server "$SRV" meta "$URL" | grep -q '"title"' || fail "meta: no title"
"$BIN" --server "$SRV" extract "$URL" --spec '{"about":"p"}' | grep -q '"about"' || fail "extract: no about"
"$BIN" --server "$SRV" eval "$URL" --script 'document.title' | grep -qi 'example' || fail "eval: wrong title"

echo "[4] screenshot"
"$BIN" --server "$SRV" shot "$URL" -o "$TMP/page.png" --width 320 --height 200 | grep -q '^wrote ' || fail "shot: no write message"
head -c 4 "$TMP/page.png" | od -An -tx1 | grep -q '89 50 4e 47' || fail "shot: not a PNG"
"$BIN" --server "$SRV" shot "$URL" -o "$TMP/full.png" --full-page >/dev/null || fail "shot --full-page"

echo "[5] --json envelope"
"$BIN" --server "$SRV" md "$URL" --json | grep -q '"content_type"' || fail "json envelope missing"

echo "[6] error path exits 1 with a message"
if "$BIN" --server "$SRV" md "not-a-url" 2>"$TMP/err"; then fail "bad url should fail"; fi
grep -q 'bweb:' "$TMP/err" || fail "bad url: no bweb: message"

echo "[7] MCP handshake + tools/list + web_markdown"
printf '%s\n' \
  '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-11-25","capabilities":{},"clientInfo":{"name":"smoke","version":"1"}}}' \
  '{"jsonrpc":"2.0","method":"notifications/initialized"}' \
  '{"jsonrpc":"2.0","id":2,"method":"tools/list"}' \
  "{\"jsonrpc\":\"2.0\",\"id\":3,\"method\":\"tools/call\",\"params\":{\"name\":\"web_markdown\",\"arguments\":{\"url\":\"$URL\"}}}" \
  '{"jsonrpc":"2.0","id":4,"method":"tools/call","params":{"name":"web_markdown","arguments":{"bad":1}}}' \
  | "$BIN" --server "$SRV" mcp > "$TMP/mcp.out" 2>"$TMP/mcp.err" || fail "mcp exited non-zero: $(cat "$TMP/mcp.err")"
grep -q '"web_markdown"' "$TMP/mcp.out" || fail "mcp: tool list missing web_markdown"
grep -q '"web_extract"' "$TMP/mcp.out" || fail "mcp: tool list missing web_extract"
grep -q 'documentation examples' "$TMP/mcp.out" || fail "mcp: web_markdown returned no content"
grep -q 'url (string) is required' "$TMP/mcp.out" || fail "mcp: bad arguments were not reported"
[ -s "$TMP/mcp.err" ] && fail "mcp wrote to stderr: $(cat "$TMP/mcp.err")"

echo "SMOKE OK (bweb against $SRV)"

<p align="center"><img src="docs/icon.svg" width="88" height="88" alt="bweb icon"></p>

<p align="center"><img src="docs/banner.svg" alt="bweb" width="100%"></p>

<p align="center"><img src="docs/badge-blood.svg" alt="Blood 0.0.28"> <img src="docs/badge-version.svg" alt="version 0.1.0"> <img src="docs/badge-license.svg" alt="MIT"> <img src="docs/badge-deps.svg" alt="std + pkg"> <img src="docs/badge-tests.svg" alt="tests green"></p>

# bweb

**Agent web access in [Blood](https://github.com/anomalyco/blood): a CLI and an MCP server over [blood-browser](https://github.com/context-dot-dev/blood-browser)'s HTTP page API. One native binary, zero Python, zero Chromium.**

`bweb` talks to a running `blood-browser serve` over plain loopback HTTP (`POST /v1/<endpoint>`) and gives agents and shell scripts the four things they actually need from a web page: Markdown, text, links, structured data — plus screenshots and JavaScript evaluation.

## Demo

<p align="center"><img src="docs/demo.svg" alt="bweb terminal demo" width="100%"></p>

<p align="center"><img src="docs/flow.svg" alt="bweb pipeline" width="100%"></p>

## Why

- **One binary, no runtime.** 2.3 MB native executable built from Blood 0.0.28; no Python, no Node, no browser download.
- **Two faces, same code.** `bweb md URL` for shell scripts, `bweb mcp` for MCP clients (Claude Code, Codex, Cursor, Hermes Agent) — both call the same `client.blood`.
- **Honest about failure.** Transport errors, HTTP errors and blood-browser's JSON `error` envelopes all become a single `bweb: <code>: <message>` line and exit code 1.
- **Tested without a browser.** 11 unit tests (`blood test`) cover argument parsing, request-body building and envelope decoding; the smoke script exercises the real service end to end.

## Requirements

- [blood-browser](https://github.com/context-dot-dev/blood-browser) serving its page API on loopback:

  ```sh
  blood-browser serve --port 9223        # page API (default for bweb)
  blood-browser serve --cdp --port 9222  # separate: DevTools/CDP for browser_exec
  ```

- To build: Blood 0.0.28+ (`blood --version`). `pkg/http`, `pkg/mcp`, `pkg/mcp.stdio`, `pkg/tls` are fetched by `blood pkg fetch`/`blood build` from the official packages.

## Build

```sh
blood check .
blood test
blood build bweb.main -o target/bweb
```

## CLI

```sh
bweb [--server URL] <command> [options]
```

| Command | What it returns |
| --- | --- |
| `bweb md URL [--wait-for SEL] [--selector SEL] [--timeout MS]` | page as clean Markdown |
| `bweb text URL ...` | page as plain text |
| `bweb html URL ...` | rendered HTML |
| `bweb links URL` | links as JSON (`url`, `text`, `rel`, `internal`) |
| `bweb meta URL` | document metadata as JSON |
| `bweb extract URL --spec '{"name":"css selector"}'` | structured extract as JSON |
| `bweb eval URL --script JS` | JavaScript result as JSON |
| `bweb shot URL -o FILE [--width W] [--height H] [--full-page]` | PNG screenshot written to FILE |
| `bweb doctor` | checks `GET /health` on the server |
| `bweb mcp` | MCP server on stdio (see below) |

Global flags: `--json` (print the raw blood-browser JSON envelope), `--server URL` (default `$BWEB_SERVER` or `http://127.0.0.1:9223`).

### Examples (real output)

```sh
$ bweb doctor
blood-browser at http://127.0.0.1:9223: {"ok":true}

$ bweb md example.com | head -1
This domain is for use in documentation examples without needing permission. ...

$ bweb links example.com
[{"url":"https://iana.org/help/example-domains","text":"Learn more","rel":"","internal":false}]

$ bweb extract example.com --spec '{"about":"p"}'
{"about":"This domain is for use in documentation examples without needing permission. ..."}

$ bweb eval example.com --script 'document.title'
"Example Domain"

$ bweb shot example.com -o page.png --width 320 --height 200
wrote page.png (14926 bytes)

$ bweb md not-a-url; echo "rc=$?"
bweb: dns_failed: no address found for not-a-url
rc=1
```

## MCP server

`bweb mcp` speaks newline-delimited JSON-RPC on stdin/stdout through `pkg/mcp` + `pkg/mcp/stdio` (protocol versions 2025-06-18, 2025-11-25 and 2026-07-28).

| Tool | Arguments | Returns |
| --- | --- | --- |
| `web_markdown` | `url`, optional `wait_for`, `selector`, `timeout_ms` | Markdown text |
| `web_text` | same | plain text |
| `web_links` | same | JSON array of links |
| `web_extract` | `url`, `spec` (object), optional `wait_for`, `selector` | JSON object |
| `web_eval` | `url`, `script`, optional `wait_for` | JSON value |

Register it with any MCP client:

```sh
claude mcp add bweb -- "$(command -v bweb)" mcp
# Hermes Agent:
hermes mcp add bweb --command "$(command -v bweb)" --args mcp
```

A raw stdio check (no client needed):

```sh
printf '%s\n' \
'{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-11-25","capabilities":{},"clientInfo":{"name":"probe","version":"1"}}}' \
'{"jsonrpc":"2.0","method":"notifications/initialized"}' \
'{"jsonrpc":"2.0","id":2,"method":"tools/list"}' \
'{"jsonrpc":"2.0","id":3,"method":"tools/call","params":{"name":"web_markdown","arguments":{"url":"https://example.com"}}}' \
| bweb mcp
```

## How it works

```
bweb CLI / bweb mcp
   │  POST http://127.0.0.1:9223/v1/<endpoint>   {"url":..., "json":true, ...}
   ▼
blood-browser serve --port 9223   (HTML, CSS, layout, paint, JavaScript — in Blood)
   │
   ▼
JSON envelope {"url","status","title","content_type","content"|"data"|"base64",...}
   or {"error":{"code","message"},"request_id"}
```

- `client.blood` — request body builder (only set fields are sent; `spec` is inserted raw), envelope decoder (`std.json.Cursor`), and `call()` (`pkg/http`, plain HTTP on loopback).
- `main.blood` — argument parser, command dispatch, binary screenshot path (no `json: true`, raw PNG bytes written with `std.sys.Fs.write`).
- `mcp_server.blood` — `mcp.Catalog` + `mcp.Session` loop; typed argument structs derived with `@derive(std.Json)`.

## Limits and boundaries

- Needs a running `blood-browser serve` (port 9223 by default). `bweb` never starts one and never opens a page itself.
- Plain `http://` to loopback only: `pkg/http`'s client is configured with `allow_http: true, allow_private_ips: true` for this loopback hop, and `pkg/tls` is linked only because `http.Client.Live` requires a `tls.Tls` layer — no TLS request is made.
- `--selector`, `--wait-for`, `--timeout`, `--full-page`, `--width`, `--height`, `--spec`, `--script` are passed straight to blood-browser; everything else (actions, cookies, proxies, PDF options) is not exposed yet — use blood-browser's own CLI or its HTTP API for that.
- Screenshots are PNG; PDF is not wrapped yet.
- Blood is pre-alpha: built and tested against Blood 0.0.28.

## Provenance

Grew out of the find [context-dot-dev/blood-browser](https://github.com/context-dot-dev/blood-browser) (a whole browser in one 26 MB Blood binary) after it was installed as the agent browser for profile `forgessa` on this machine; `bweb` is the Blood-native client that lets agents use it from the shell and over MCP without Python.

## License

MIT — see [LICENSE](LICENSE).

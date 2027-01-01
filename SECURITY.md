# Security policy — bweb

## Reporting a vulnerability

Please do not open a public issue for a security problem.

- Preferred: open a private report with GitHub **Security → Report a vulnerability** on
  `https://github.com/kostyk348/bweb/security/advisories/new` (visible only to the maintainer).
- Or e-mail the maintainer: **parachuk2001@gmail.com** (PGP not configured; keep the report
  minimal and ask for a secure channel if it contains secrets).

You can expect an acknowledgement within a few days. This is a small hobby project maintained
by one person, so there is no bounty programme and no formal SLA.

## Scope

In scope: the Blood sources in this repository (`*.blood`), the build manifest
(`package.blood`), and the helper scripts in `scripts/`.

Out of scope: vulnerabilities in the tools this program talks to (the browser, the terminal
daemon, Gmail/Google APIs, the Hermes runtime), and issues that require an attacker to already
control the machine or the user account.

## What this program does with your data

- It is a local command-line tool. It has no server component and no telemetry.
- Secrets (API keys, OAuth tokens, message bodies) are read from files or environment variables
  you point it at and are never sent anywhere except the service the command is addressing.
- Native code: the package declares `ffi` only to call Blood's own `std.os` layer (process
  arguments, `stdout` writes, and — where the tool talks to a local daemon — a Unix socket).
  This program ships no C sources of its own.

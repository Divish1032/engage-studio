# Security Policy

## Scope

Engage Studio embeds `WKWebView`, runs local content-blocking rules and page scripts, persists local JSON data under `~/Library/Application Support/EngageStudio/`, and invokes the local `agy` CLI process.

## Reporting a Vulnerability

If you discover a security or privacy issue (such as unsafe URL scheme handling, script injection escapes, data leakage, or command-injection bugs):

1. **Do not** open a public issue with exploit details.
2. Use GitHub's **Private Vulnerability Reporting** ("Security" tab → "Report a vulnerability") on this repository, or contact the maintainer privately.
3. Include a clear description, reproduction steps, affected macOS / Swift version, and suggested fix if you have one.

We aim to acknowledge reports within 72 hours and ship a fix as quickly as possible.

## Privacy Guarantees

- Engage Studio sends **zero telemetry** of its own.
- Browsing history, drafts, platforms, and settings stay strictly on your Mac in `~/Library/Application Support/EngageStudio/`.
- Page content is only sent to your configured local `agy` CLI when you explicitly click **Generate** or **Suggest Topics**.

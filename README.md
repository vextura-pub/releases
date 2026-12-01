# Vextura releases

Downloads for Vextura customers: the `vexctl` CLI and the Vextura plugin for Claude Code.

## vexctl

```sh
curl -fsSL https://raw.githubusercontent.com/vextura-pub/releases/main/install.sh | sh
```

The script picks your OS and architecture (macOS or Linux, arm64 or amd64), checks the SHA-256 checksum and
installs to `~/.local/bin` (set `VEXCTL_DIR` to change it). Or download a `vexctl_<os>_<arch>.tar.gz` from
[Releases](https://github.com/vextura-pub/releases/releases) and check it against `SHA256SUMS` yourself.

macOS: if you downloaded by hand and macOS blocks the binary, run `xattr -d com.apple.quarantine vexctl`.

Sign in with the tenant, username and gateway URL from your Vextura onboarding. The password is read from stdin,
never from a flag:

```sh
printf '%s\n' "$PASSWORD" | vexctl login --tenant <tenant> --username <user> --password-stdin --url <gateway-url>
vexctl auth status
```

## Claude Code plugin

```sh
claude plugin marketplace add vextura-pub/releases
claude plugin install vextura@vextura
```

Then tell Claude Code: "I want Claude to use my orders API". The plugin walks you through it:

| Skill | Does |
|---|---|
| `vextura-interview` | at most 5 questions, then `vextura/<svc>/story.md` with acceptance criteria |
| `vextura-contract` | writes `vextura/<svc>/smithy/<svc>.smithy` and checks it with `vexctl contract validate` |
| `vextura-connect` | `vexctl login`, `vexctl secret put` (stdin), `vexctl contract submit`, `vexctl mcp connect` |

You keep hosting your API. Vextura turns its contract into MCP tools on your own tenant and calls your API with
the credential you keep in your own Vextura vault. Passwords and API keys are typed by you in your own terminal
and reach `vexctl` on stdin only: no skill asks for them in the chat or puts them on a command line.

## Support

Contact your Vextura onboarding representative.

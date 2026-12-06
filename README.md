# Vextura releases

Downloads for Vextura customers: the `vexctl` CLI and the Vextura plugin for Claude Code.

- **New here?** The [quick start](demo/README.md): your own tenant, and Claude calling an API through it, in 10 minutes.
- **Onboarding your own API:** the [user guide](docs/onboarding.md).

## vexctl

```sh
curl -fsSL https://raw.githubusercontent.com/vextura-pub/releases/main/install.sh | sh
```

The script picks your OS and architecture (macOS or Linux, arm64 or amd64), checks the SHA-256 checksum and
installs to `~/.local/bin` (set `VEXCTL_DIR` to change it). Or download a `vexctl_<os>_<arch>.tar.gz` from
[Releases](https://github.com/vextura-pub/releases/releases) and check it against `SHA256SUMS` yourself.

macOS: if you downloaded by hand and macOS blocks the binary, run `xattr -d com.apple.quarantine vexctl`.

## Get started (self-service)

Create your tenant, set it up once, then sign in. Passwords are read from stdin, never from a flag. The gateway
URL for beta is `https://api-beta.vextura.ai`.

```sh
# 1. create your tenant and its root user (tenant: lowercase letters, digits and dashes, 3-32 characters)
read -rs PW; printf '%s\n' "$PW" | vexctl signup --tenant <tenant> --username <tenant>-root \
  --email <you@company.com> --company "<Company>" --password-stdin --url https://api-beta.vextura.ai

# 2. once: default roles and token settings for your tenant (safe to run again)
vexctl tenant init --region beta

# 3. sign in (also creates this machine's own account for Claude Code)
printf '%s\n' "$PW" | vexctl login --tenant <tenant> --username <tenant>-root --password-stdin \
  --url https://api-beta.vextura.ai; unset PW
vexctl auth status
```

## Generate a service from your contract

`vexctl generate` turns your Smithy contract and a story with acceptance criteria into a Go service: typed
types, one HTTP route per operation, typed errors mapped to their status, use-case stubs, an in-memory
adapter and tests. The install script also installs the generator channel (`~/.vex/v2/codegen`, checksums in
its `index.json`). You need Go 1.25+ and the [Smithy CLI](https://smithy.io/2.0/guides/smithy-cli/) (or pass
the contract's JSON AST as `--contract model.json`).

```sh
mkdir notes && cd notes && git init
# your contract in smithy/ and your story in story.md (an example is in each release archive: example/)
vexctl generate --contract smithy/ --story story.md
go test ./...
LISTEN_ADDR=:8080 go run ./cmd/notes
```

The generated service answers 401 until you wire your token verifier in place of `transport.DenyAll` in
`cmd/<service>/main.go`. Write your logic in `application/`; files headed `Code generated ... DO NOT EDIT` are
regenerated, the others are yours. `--dry-run` lists the files without writing.

## Claude Code plugin

```sh
claude plugin marketplace add vextura-pub/releases
claude plugin install vextura@vextura
```

Then tell Claude Code: "I want to start with Vextura" (no tenant yet) or "I want Claude to use my orders API".
The plugin walks you through it (requires vexctl v0.5.1 or later):

| Skill | Does |
|---|---|
| `vextura-onboard` | sign-up, `tenant init` and sign-in for a new tenant; your password stays in your own terminal |
| `vextura-interview` | at most 5 questions, then `vextura/<svc>/story.md` with acceptance criteria |
| `vextura-contract` | writes `vextura/<svc>/smithy/<svc>.smithy` and checks it with `vexctl contract validate` |
| `vextura-connect` | `vexctl login`, `vexctl secret put` (stdin), `vexctl contract submit`, `vexctl mcp connect` |

You keep hosting your API. Vextura turns its contract into MCP tools on your own tenant and calls your API.
If your API needs a key, it is kept in your tenant's vault ([user guide](docs/onboarding.md#api-keys)). Passwords and API keys are typed by you in your own terminal
and reach `vexctl` on stdin only: no skill asks for them in the chat or puts them on a command line.

## Support

Contact your Vextura onboarding representative.

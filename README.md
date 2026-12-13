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

`vexctl generate` turns your Smithy contract and a story with acceptance criteria into a Go service that runs on
Vextura as your tenant's function: typed types, one operation per contract operation, typed errors, use-case stubs
in `application/` for you or your LLM to implement, tests, a `Dockerfile` and `deploy/manifest.json`. The code is
yours: your repository, your CI. The install script also installs the generator (`~/.vex/v2/codegen`, checksums in
its `index.json`). You need Go 1.25+ and the [Smithy CLI](https://smithy.io/2.0/guides/smithy-cli/) (or pass the
contract's JSON AST as `--contract model.json`).

```sh
mkdir notes && cd notes && git init
# your contract in smithy/ and your story in story.md (an example is in each release archive: example/)
vexctl generate --contract smithy/ --story story.md
go test ./...
```

Deploy and call it with your own sign-in (`vexctl tenant init --region beta` once gives your root the fn-admin role).
Push the image to a registry you own (your own GHCR, or ECR, GCR, Docker Hub, Harbor, ...); Vextura does not host
images. Build for `linux/amd64` and pass the reference pinned by digest:

```sh
docker buildx build --platform linux/amd64 -t ghcr.io/<you>/notes:1 --push .
vexctl fn deploy --image ghcr.io/<you>/notes@sha256:<digest>   # or --image <function>=<ref> per function
vexctl fn invoke notes ListNotes --input '{}' --idempotency-key "$(uuidgen)"
```

The image must be **`linux/amd64`**: on an Apple-silicon Mac a plain `docker build` makes an arm64 image and the
function will not start. Deploy by digest: the `sha256:` from the push output (or `docker buildx imagetools
inspect <ref>`).

A GHCR package is **private by default**, even when its GitHub repository is public. Either make it public
(GitHub > Packages > your package > Package settings > Change visibility > Public), or keep it private and give
Vextura a pull credential: a GitHub token with the `read:packages` scope only, kept in your own vault (type it
hidden, press Enter), with `"image_pull_secret": "registry/ghcr"` in `deploy/manifest.json`:

```sh
read -rs TOKEN; printf '{"username":"<github-user>","password":"%s"}' "$TOKEN" | vexctl secret put --region beta registry/ghcr; unset TOKEN
```

Vextura pulls with it on every instance start and never stores it. Another private registry works the same way
with its own username and token.

Your code sees the caller's verified tenant (`domain.TenantFrom(ctx)`); scope your data by it. Files headed
`Code generated ... DO NOT EDIT` are regenerated; the others are yours.

Call the deployed function directly over HTTPS (curl, your own code or your own AI): exchange your session token
for a short-lived function token at `$GW/auth/auth/token` (audience `vex-fn`, scope `vex-fn:invoke`), then
`POST $GW/fn/tenants/<tenant>/functions/<function>/invocations` with an `Idempotency-Key` header and
`{"operation":"<Op>","input":{...}}`. The full commands, with secrets on stdin only, are in the
[user guide](docs/onboarding.md#call-your-function-directly-curl-or-from-your-own-code).

Your functions can also be Claude's MCP tools: grant `vex-mcp` (the tenant's choice; `vexctl tenant init` does it
by default), submit a contract whose operations carry `@vexFn`, then `vexctl mcp connect`. See the
[user guide](docs/onboarding.md#claude-tools-for-your-functions) (vexctl v0.12.1 or later).

## Claude Code plugin

```sh
claude plugin marketplace add vextura-pub/releases
claude plugin install vextura@vextura
```

Then tell Claude Code: "I want to start with Vextura" (no tenant yet), "I want Claude to use my orders API", or
"generate a service from my contract and deploy it". The plugin (0.6.0) walks you through it (requires vexctl v0.12.1 or
later: `generate`, `fn deploy --image` and `tool grant|list|revoke` need it; re-run the install script above to get it):

| Skill | Does |
|---|---|
| `vextura-onboard` | sign-up, `tenant init` and sign-in for a new tenant; your password stays in your own terminal |
| `vextura-interview` | at most 5 questions, then `vextura/<svc>/story.md` with acceptance criteria |
| `vextura-contract` | writes `vextura/<svc>/smithy/<svc>.smithy` and checks it with `vexctl contract validate` |
| `vextura-connect` | `vexctl login`, `vexctl secret put` (stdin), `vexctl contract submit`, `vexctl mcp connect` |
| `vextura-function` | `vexctl generate` from your contract and story, implement `application/`, `go test`, push the image to your registry (pinned by digest), `vexctl fn deploy --image`, `vexctl fn list`, `vexctl fn invoke`, or call it directly with curl; your tool grant; your function as Claude tools (`contract submit`, `mcp connect`) |

You keep hosting your API. Vextura turns its contract into MCP tools on your own tenant and calls your API.
If your API needs a key, it is kept in your tenant's vault ([user guide](docs/onboarding.md#api-keys)). Passwords and API keys are typed by you in your own terminal
and reach `vexctl` on stdin only: no skill asks for them in the chat or puts them on a command line.

Not available yet (the skills say so and never promise it): Claude tools that call your tenant's own functions; a
public REST endpoint on the Vextura gateway for your contract (so `vexctl contract submit` lists
`vextura.apigw#gwRoute` under `unclaimed_traits`: expected, your MCP tools work); upgrading vexctl in place
(re-run the install script).

## Support

Contact your Vextura onboarding representative.

# Vextura user guide: onboarding

This guide takes a new customer from nothing to Claude calling their own API (sections 1-7), or to Vextura
running their own code as a function and Claude calling it as MCP tools (section 8). For a 10-minute walkthrough
with a ready-made example, see the [quick start](../demo/README.md).

**How it works.** You keep hosting your API. You describe it in a contract (a short Smithy file). Vextura
turns each operation in the contract into an MCP tool on your own tenant, and calls your API when Claude
uses a tool. Your tenant owns its users, roles and data; passwords reach `vexctl` on stdin only, never as a
flag or in a chat.

| Region | Gateway URL |
|---|---|
| beta | `https://api-beta.vextura.ai` |

## 1. Install vexctl

```sh
curl -fsSL https://raw.githubusercontent.com/vextura-pub/releases/main/install.sh | sh
```

macOS or Linux, arm64 or amd64. The script checks the SHA-256 checksum and installs to `~/.local/bin`; set
`VEXCTL_DIR` to install elsewhere, and make sure that folder comes first on your `PATH`
(`export PATH=~/.local/bin:$PATH`). Check with `which vexctl`. Running `vexctl` alone prints every command.
This guide needs vexctl v0.13.0 or later. The script also installs
the service generator (`~/.vex/v2/codegen`). There is no upgrade command: to upgrade, run the script again.

## 2. Create your tenant

```sh
TENANT=<tenant>                 # 3-32 characters: lowercase letters, digits, dashes
read -rs PW                     # type the root password, press Enter
printf '%s\n' "$PW" | vexctl signup --tenant "$TENANT" --username "$TENANT-root" \
  --email <you@company.com> --company "<Company>" --password-stdin --url https://api-beta.vextura.ai
```

This creates the tenant and its root user, and signs you in.

## 3. Set up the tenant

```sh
vexctl tenant init --region beta
```

Run it once after signup. It creates the tenant's default roles (`mcp-admin` for the root, `mcp-user` for
people who only use the tools, `trait-service` which lets Vextura apply your contracts) and the token
settings. It is safe to run again, and you should after upgrading `vexctl`: it updates the roles.

It also grants Vextura's MCP tool (`vex-mcp`) permission to invoke your tenant's own functions (section 8), and
prints the revoke command. That grant is your choice: add `--no-tool-grant` to set up the tenant without it, and
see, revoke or grant it again at any time ([Your tool grant](#your-tool-grant-your-choice)).

## 4. Sign in

```sh
printf '%s\n' "$PW" | vexctl login --tenant "$TENANT" --username "$TENANT-root" --password-stdin \
  --url https://api-beta.vextura.ai; unset PW
vexctl auth status
```

`login` also creates this machine's own service account; its secret goes to the OS keychain and Claude Code
signs in with it. The sign-in refreshes on its own. `vexctl logout` deletes the machine account.

## 5. Describe your API

Create `<name>.smithy`. The example below is a complete contract; the [quick start contract](../demo/todos.smithy)
is another.

```smithy
$version: "2"

namespace acme.orders

use vextura.mcp#vexMcpService
use vextura.apigw#gwRoute

/// Orders of the Acme shop.
@vexMcpService(
    targetUrl: "https://api.acme.example"
)
service Orders {
    version: "2026-12-01"
    operations: [ListOrders, GetOrder]
}

/// List the most recent orders, newest first.
@readonly
@gwRoute(path: "/orders", method: "GET")
@http(method: "GET", uri: "/orders")
operation ListOrders {
    output := {
        @required
        orders: OrderList
    }
}

/// One order by its id. Not found when there is no such order.
@readonly
@gwRoute(path: "/orders/{id}", method: "GET")
@http(method: "GET", uri: "/orders/{id}")
operation GetOrder {
    input := {
        @required
        @httpLabel
        id: String
    }
    output: Order
}

structure Order {
    @required
    id: String

    @required
    total: Integer
}

list OrderList {
    member: Order
}
```

Rules:

- **Opt in with `@vexMcpService`.** `targetUrl` is your API's `https://` base URL, without credentials, query
  or fragment. Use your own namespace.
- **Every operation** has `///` documentation, `@http(method, uri)` (how the tool calls your API) and
  `@gwRoute(path, method)` with the same values. Mark reads `@readonly`.
- **Write the documentation for Claude.** It is the tool's description and the only manual Claude gets:
  say what the operation returns and what its inputs mean.
- **One trait per line**, as in the example: `@readonly`, `@gwRoute(…)` and `@http(…)` each on its own line,
  and member traits (`@required`, `@httpLabel`) on their own lines above the member.
- **Static paths before parameterized ones** (`/orders/search` before `/orders/{id}`).
- **Submit every contract file together** (`vexctl contract submit a.smithy b.smithy`): a submit is your
  tenant's complete set of tools (section 6).
- Tool names are derived from the file name (`orders.smithy` gives `orders__orders_get_order`).

## 6. Validate, preview, submit

```sh
vexctl contract validate orders.smithy     # offline checks
vexctl contract plan orders.smithy         # Vextura's dry run: the tools it would create, change or delete
vexctl contract submit orders.smithy       # plans, then applies exactly that plan
vexctl contract status                     # IN_SYNC when every tool matches the contract
```

A contract submit is your tenant's complete set of MCP tools: submit all your contract files together, or the earlier tools are removed.
Name every file in one command, for example `vexctl contract submit orders.smithy echo.smithy`: the plan shows
the tools you already have as `UNCHANGED`, and a tool from a file you left out as `DELETE`. To change a tool,
edit its contract and submit all your files again.

The submit result lists `vextura.apigw#gwRoute` under `unclaimed_traits`. That is expected, not an error:
Vextura does not publish a public REST route on its gateway for a customer contract yet. Your MCP tools are
created and work.

## 7. Connect Claude Code

```sh
vexctl mcp connect
```

This adds your tenant's MCP server (`https://api-beta.vextura.ai/mcp/tenants/<tenant>/mcp`) to Claude Code
with `vexctl mcp token` as its sign-in helper, so no token is stored in Claude Code's settings. Options:
`--name`, `--scope local|user|project`.

Start `claude` in a folder you trust (accept the trust prompt the first time) and from a shell where
`vexctl` is on the `PATH`. `/mcp` shows the server; then ask Claude to use your tools.

## 8. Run your own code as a function

Instead of Vextura calling an API you host, Vextura can run your code as your tenant's function. `vexctl
generate` turns a contract and a story with acceptance criteria into a Go service: typed types, one operation
per contract operation, typed errors, use-case stubs in `application/`, tests, a `Dockerfile` and
`deploy/manifest.json`. The code is yours: your repository, your CI, your registry. You need Go 1.25+ and the
Smithy CLI (or pass the contract's JSON AST as `--contract model.json`). `vexctl tenant init` (section 3) gave
your root the `fn-admin` role that deploy and invoke need.

The input is a function-service contract, like `example/` in each release archive (`notes.smithy` and
`story.md`). A contract made for section 5 (`@vexMcpService` with `targetUrl`) is a different style and is not
a generate input.

```sh
mkdir notes && cd notes && git init
cp -R <release archive>/example/* .
vexctl generate --contract smithy/ --story story.md
go test ./...
```

Implement the use cases in `application/` until `go test ./...` passes. Files headed `Code generated ... DO NOT
EDIT` are regenerated by the next `vexctl generate`; the others are yours. Your code sees the caller's verified
tenant (`domain.TenantFrom(ctx)`): scope your data by it.

Push the image to a registry you own (your own GHCR, or any other); Vextura does not host images. Build for
`linux/amd64`, then deploy it pinned by digest and call it:

```sh
docker buildx build --platform linux/amd64 -t ghcr.io/<you>/notes:1 --push .
vexctl fn deploy --image ghcr.io/<you>/notes@sha256:<digest>   # or --image <function>=<ref> per function
vexctl fn list
vexctl fn invoke notes ListNotes --input '{}' --idempotency-key "$(uuidgen)"
```

Give the **full image reference**, registry host included (`ghcr.io/<you>/notes@sha256:<digest>`), on
`--image` and in the manifest's `image`. A bare reference without the registry host (`<you>/notes@sha256:…`)
deploys, but every invoke of that function then fails with `DependencyUnavailable`. `vexctl fn list` shows the
reference each function runs.

`fn invoke` needs `--idempotency-key`: a new key for each distinct call. The image must be **`linux/amd64`**: on an Apple-silicon Mac a plain `docker build` makes an arm64 image and the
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
with its own username and token. More in the
[README](../README.md#generate-a-service-from-your-contract).

### Call your function directly (curl, or from your own code)

`vexctl fn invoke` is the simplest call. To call your function over plain HTTPS (a raw HTTP test, a script,
your own AI or tooling), use three calls: a session token, a function token, then the invocation. They go only
to your own tenant. You need `curl`, `jq` and `uuidgen`. Tokens stay in shell variables and reach `curl` on
stdin (`@-`), never on the command line.

```sh
GW=https://api-beta.vextura.ai; T=<tenant>; FN=notes
# a. session token: the same password grant vexctl login uses (type the password hidden, press Enter)
read -rs PW
SESSION=$(printf '%s' "$PW" | curl -sS "$GW/auth/auth/token" --data-urlencode grant_type=password --data-urlencode "tenant=$T" --data-urlencode username="$T-root" --data-urlencode password@- | jq -r '.access_token // empty'); unset PW
# b. function token: audience vex-fn, scope vex-fn:invoke (vex-fn:read to read results); lives about 5 minutes
FNTOKEN=$(printf '%s' "$SESSION" | curl -sS "$GW/auth/auth/token" --data-urlencode grant_type=urn:ietf:params:oauth:grant-type:token-exchange --data-urlencode "tenant=$T" --data-urlencode subject_token@- --data-urlencode subject_token_type=urn:ietf:params:oauth:token-type:access_token --data-urlencode audience=vex-fn --data-urlencode scope=vex-fn:invoke | jq -r '.access_token // empty')
# c. invoke
printf 'Authorization: Bearer %s\n' "$FNTOKEN" | curl -sS -X POST "$GW/fn/tenants/$T/functions/$FN/invocations" -H @- -H 'Content-Type: application/json' -H "Idempotency-Key: $(uuidgen)" --data '{"operation":"ListNotes","input":{}}'
```

The token path really is `/auth/auth/token` (the gateway's `/auth` prefix, then the issuer's own path). The
invoke answers `200` with `{id, tenant, function, operation, status, output, started_at, finished_at}`;
`status` is `succeeded` (read `output`) or `failed`. Use a new `Idempotency-Key` for each distinct call; the
same key again replays the recorded result. To read a result later, exchange a token with
`scope=vex-fn:read` and call `GET $GW/fn/tenants/$T/invocations/<id>` the same way (`-H @-`). When the function
token expires (about 5 minutes), run step b again. Calling your functions from your own backend with a machine
account is not documented yet.

### Your tool grant (your choice)

Your tenant decides whether Vextura's MCP tool (`vex-mcp`) may invoke your functions for your tenant's users.
`vexctl tenant init` grants it by default (section 3); you can see it, revoke it and grant it again at any time.
The grant is a binding your tenant owns (role `tool-fn-invoker`, every function of your tenant in that region).
It lets `vex-mcp` call your functions only, never read your secrets (that is the separate `vexctl secret grant`).
Run these as your tenant's root:

```sh
vexctl tool list                          # vex-mcp  b-tool-vex-mcp-fn-invoker  tool-fn-invoker  <scope>
vexctl tool revoke vex-mcp                # remove it: Claude tools on your functions are refused from now on
vexctl tool grant vex-mcp --region beta   # grant it again
```

`tool list` shows only the header row when there is no grant. A rerun of `vexctl tenant init` keeps your revoke
(it prints `skipped: revoked by tenant`); `tool grant` is the only way back.

### Claude tools for your functions

Your deployed functions can be Claude's MCP tools: one tool per operation, called on your own tenant with the
caller's sign-in. You need the tool grant above and a contract that names your function. This is a different
contract from section 5: `@vexMcpService` without `targetUrl`, and `@vexFn` on each operation with `name` set to
the function you deployed (as `vexctl fn list` shows it). For a function `sample-echo`, `echo.smithy`:

```smithy
$version: "2"

namespace acme.echo

use vextura.mcp#vexMcpService
use vextura.fn#vexFn

/// My echo function as Claude tools.
@vexMcpService
service EchoFn {
    version: "1"
    operations: [Echo]
}

/// Echo a message back with the caller's tenant.
@vexFn(name: "sample-echo", runtime: "docker")
operation Echo {
    input := {
        @required
        message: String
    }
    output := {
        message: String
        tenant: String
    }
}
```

Deploy the function first (above, full image reference), then submit the contract and connect Claude Code:

```sh
vexctl tool list                                   # vex-mcp must be granted
vexctl contract submit echo.smithy --dry-run       # the plan, nothing applied
vexctl contract submit echo.smithy                 # creates one tool per operation; name your other contract files too
vexctl contract status                             # IN_SYNC, HEALTHY
vexctl mcp connect                                 # section 7
```

- **Skip `vexctl contract validate` for this contract.** Its offline checks still expect the section 5 style and
  wrongly reject a function contract (`no-platform-fn`, `target-url-required`, `http-binding`). `contract
  submit` does not run them; Vextura checks the contract when you submit.
- **Tool names are `<endpoint>__<tool>`.** The contract above gives the tool `echo__echo_echo`. In Claude Code,
  `/mcp` lists your tenant's tools by name.
- **A contract submit is your tenant's complete set of MCP tools: submit all your contract files together, or the earlier tools are removed.** See section 6.
  If you also have API contracts (section 5), submit them with your function contracts in one command, for example
  `vexctl contract submit orders.smithy echo.smithy`.
- After `vexctl tool revoke vex-mcp` a call of the tool returns an error (`vex-fn refused the function call for
  the caller's tenant`); after `vexctl tool grant vex-mcp --region beta` it works again, with no new submit.

## 9. Claude Code plugin (optional)

The plugin (0.6.1, needs vexctl v0.13.0) lets Claude Code walk you through the same steps, including running
your code as a function, calling it directly with curl, managing your tool grant and making your function
Claude's MCP tools (the `vextura-function` skill).

```sh
claude plugin marketplace add vextura-pub/releases
claude plugin install vextura@vextura
```

Then say "I want to start with Vextura", or "generate a service from my contract and deploy it". See the [README](../README.md#claude-code-plugin) for its skills.

## API keys

If your API needs a key, keep the key in your tenant's vault and point the contract at it. Vextura sends it to
your API as `Authorization: Bearer <key>` on every tool call. The key never goes into the contract, Claude
Code's settings or the chat.

1. Store the key (type it hidden, press Enter) and let your tenant's MCP server read it:

   ```sh
   read -rs KEY; printf '%s' "$KEY" | vexctl secret put orders/api-key --region beta; unset KEY
   vexctl secret grant orders/api-key --region beta --subjects vex-mcp
   ```

   `orders/api-key` is a path you choose. The subject is exactly `vex-mcp`; the grant covers that one secret
   only.

2. Reference it in the service's `@vexMcpService`:

   ```smithy
   @vexMcpService(
       targetUrl: "https://api.acme.example"
       credentialRef: "vault:orders/api-key"
   )
   ```

3. Submit (with every contract file, section 5) and check: `vexctl contract submit orders.smithy`, then
   `vexctl contract status`.

To rotate the key, run the `secret put` line again with the new key. The next tool call uses it; no new grant
or submit is needed.

## Not available yet

- Public REST endpoints on the Vextura gateway for your contracts (the unclaimed `gwRoute`, section 6).
- `vexctl upgrade`: run the install script again (section 1).

## Troubleshooting

| You see | Do |
|---|---|
| `unknown command "signup"` or Cobra-style help | Another, older `vexctl` comes first on your `PATH`. `which vexctl`, then fix the `PATH`. |
| `forbidden for this sign-in` on `contract plan` | Your tenant was set up with an older `vexctl`: install the latest and run `vexctl tenant init --region beta` again. |
| `plan` succeeds but creates 0 tools | Put each trait on its own line (section 5). |
| `dependency unavailable: HTTP 502` on `plan` | Check one trait per line, then plan each file alone to find the one that fails. |
| `/mcp` shows "Failed to connect" | Start `claude` in a trusted folder, from a shell where `which vexctl` works. |
| `invalid_credential` right after `tenant init` | Wait a minute and retry. |
| A tool says the vault refused the credential | Run `vexctl secret grant <path> --region beta --subjects vex-mcp` (exactly `vex-mcp`). |
| `signup` says the tenant already exists | The tenant name or the username is taken: pick another. |
| `generate` says `no codegen channel ... install it` | Run the install script again (section 1); it installs the generator. |
| `codegen core answered outside its protocol` | The contract is not a function-service contract (for example a `targetUrl` MCP contract): start from the archive's `example/` (section 8). |
| curl session token: `401` / `invalid_grant` | Check the tenant and username; within about 5 minutes of `tenant init`, wait a minute and retry. An empty `SESSION` means the call failed: rerun it without the `jq` part to see the error. |
| curl invoke: `401` | The function token expired (about 5 minutes) or has another scope: run step b again with `vex-fn:invoke`. |
| `fn invoke` refuses the call without an idempotency key | Add `--idempotency-key "$(uuidgen)"`. |
| The function will not start / `exec format error` | The image is not `linux/amd64`: rebuild with `docker buildx build --platform linux/amd64 ... --push` and deploy the new digest. |
| Every `fn invoke` (or Claude tool call) of a deployed function fails with `DependencyUnavailable` | The image reference has no registry host: deploy again with the full reference (`ghcr.io/<you>/<image>@sha256:<digest>`, section 8). |
| `contract validate` says `no-platform-fn` or `target-url-required` for a `@vexFn` contract | Expected for a function contract: skip validate and run `contract submit` (section 8). |
| A Claude tool on your function returns `vex-fn refused the function call for the caller's tenant` | Your tenant has revoked the tool grant: `vexctl tool list`; `vexctl tool grant vex-mcp --region beta` if you want it back. |
| `unknown command` for `tool list`, `tool grant` or `tool revoke` | `vexctl` is older than v0.12.1: run the install script again (section 1). |
| Image pull denied / unauthorized | The GHCR package is private (the default): make it public, or add the `read:packages` pull secret and `image_pull_secret` (section 8). |

## Command reference

| Command | Does |
|---|---|
| `vexctl signup …` | create a tenant and its root user |
| `vexctl tenant init --region R [--no-tool-grant]` | default roles, token settings and the `vex-mcp` tool grant (idempotent, keeps a revoke) |
| `vexctl login …` / `vexctl logout` | sign in this machine / delete its account |
| `vexctl auth status` | current sign-in |
| `vexctl role list` | your tenant's roles |
| `vexctl service-account list` | your tenant's machine accounts |
| `vexctl contract validate F` | offline checks |
| `vexctl contract plan F` | dry run |
| `vexctl contract submit F [--dry-run]` | plan and apply |
| `vexctl contract status` | sync and health of your tools |
| `vexctl secret put P --region R` | store your API's key (value on stdin) |
| `vexctl secret grant P --region R --subjects vex-mcp` | let your MCP server use that key |
| `vexctl mcp connect` | add your MCP server to Claude Code |
| `vexctl mcp token` | the sign-in header Claude Code uses |
| `vexctl generate --contract smithy/ --story story.md` | a Go service from your contract and story |
| `vexctl fn deploy [manifest] --image REF` | deploy your function (full image reference pinned by digest; default `deploy/manifest.json`) |
| `vexctl fn list` | your tenant's functions |
| `vexctl fn invoke FN OP --input JSON --idempotency-key K` | call one operation of your function |
| `vexctl tool list` | the tool grants your tenant holds |
| `vexctl tool revoke vex-mcp` | stop Claude tools invoking your functions |
| `vexctl tool grant vex-mcp --region R` | let Claude tools invoke your functions again |

Every command takes `--profile P` to keep several sign-ins apart, and most take `-o json`.

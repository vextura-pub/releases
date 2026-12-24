---
name: vextura-function
description: Generate a Go service from the user's Smithy contract and story with `vexctl generate`, implement its use cases, test it, push its image to the user's own registry, deploy it as the tenant's function with `vexctl fn deploy`, and invoke it with `vexctl fn invoke` or directly over HTTPS with curl (token exchange + invocations), and make it Claude's MCP tools with `vexctl contract submit` and `vexctl mcp connect`. Use when the user wants Vextura to run their code (not call an API they host), or says "generate a service", "deploy a function", "call my function with curl", "make my function a Claude tool". Needs a tenant (vextura-onboard first).
---

# vextura-function

The second path on Vextura: instead of Vextura calling an API the user hosts (vextura-interview ->
vextura-contract -> vextura-connect), Vextura **runs the user's code** as their tenant's function. The code,
the repository, the CI and the container registry stay the user's.

Every step runs on the user's machine with `vexctl` (v0.21.0 or later for section 8); only the optional direct call (step 6) uses `curl`, and only against the user's own tenant. Never ask for, echo, or pass a
password, token or registry credential on a command line or in the chat: secrets go on stdin, typed by the
user in their own terminal. The region comes from the user's onboarding (vextura-onboard); never guess it.

## 0. Prerequisites (check, do not install silently)

- Signed in: `vexctl auth status` shows a session. If not, run vextura-onboard first.
- `vexctl tenant init --region <region>` was run once as the tenant's root: it gives the root the fn-admin
  role that `fn deploy` and `fn invoke` need.
- Go 1.25 or later (`go version`).
- The Smithy CLI (`smithy --version`), or the contract as a Smithy JSON AST file (`--contract model.json`).
- Docker with buildx, and push access to a container registry the user owns (for example their own GHCR,
  `ghcr.io/<github-user>`). Vextura does not host images.
- The generate channel that the vexctl install script installs (in `~/.vex/v2`, or under
  `$VEX_VEXCTL_STORE_DSN` when set). If `vexctl generate` says "no codegen channel ... install it", ask the
  user to re-run the vexctl install script from the Vextura releases page (the plugin's README links it).

## 1. Contract and story

`vexctl generate` takes a **function-service contract**: a plain Smithy service whose operations Vextura
runs as the function's operations, in the style of `example/notes.smithy` in the vexctl release archive
(`@httpBearerAuth` service, `@http` operations, typed errors). Start from that example when the user has no
contract. A contract written by vextura-contract for an API the user hosts (`@vextura.mcp#vexMcpService`
with `targetUrl`) is a different style: generate refuses it ("codegen core answered outside its protocol").

The story is Markdown with an `## Acceptance criteria` section, one testable line per criterion, as in the
archive's `example/story.md`:

```markdown
# <svc>

## Acceptance criteria
- AC-1: Given <state>, when <operation> runs with <input>, then <observable result>.
```

A story from vextura-interview works when its acceptance criteria describe the operations' behaviour; drop
its Base URL (Vextura hosts the function). Show the contract and story and ask the user to confirm.

## 2. Generate

In the service's own repository (`git init` first when new), with the contract in `smithy/`:

```sh
vexctl generate --contract smithy/ --story story.md
go test ./...
```

It writes typed types, one function operation per contract operation, typed errors, use-case stubs in
`application/`, tests from the acceptance criteria, a `Dockerfile` and `deploy/manifest.json`. Add
`--dry-run` to list the files first. Report the file count and the test result.

## 3. Implement the use cases

- Files headed `Code generated ... DO NOT EDIT` are regenerated on every `vexctl generate`: never edit them.
  Every other file (the use cases in `application/`) is the user's.
- Implement each use case so its acceptance-criterion test passes; rerun `go test ./...` until green.
- The tenant the code sees (`domain.TenantFrom(ctx)`) is the caller's verified tenant: scope all data by it.
- After a contract change, rerun `vexctl generate` (same flags); the user's files are kept.

Try one operation locally over stdio (one event per line), for example:

```sh
echo '{"id":"1","version":"2","type":"fn.invoke","tenant":"t","operation":"<Op>","data":{}}' | go run ./cmd/<svc>
```

## 4. Build, push, pin by digest

The user builds and pushes to a registry they own (their own GHCR, or ECR, GCR, Docker Hub, Harbor, ...).
Vextura does not host images. **The image must be `linux/amd64`**: on an Apple-silicon Mac a plain `docker
build` makes an arm64 image and the function will not start. Build and push in one step:

```sh
docker buildx build --platform linux/amd64 -t ghcr.io/<github-user>/<svc>:<tag> --push .
docker buildx imagetools inspect ghcr.io/<github-user>/<svc>:<tag>
```

Deploy by digest: take the `sha256:` digest from the push output (or the `Digest:` line of `imagetools
inspect`) and use `ghcr.io/<github-user>/<svc>@sha256:<digest>`, never a moving tag.

**GHCR packages are private by default**, even when the GitHub repository is public. Choose one:

1. Make the package public: GitHub > Packages > the package > Package settings > Change visibility > Public.
   Nothing else is needed.
2. Keep it private and give Vextura a pull credential: a GitHub token with the `read:packages` scope only,
   stored in the user's own vault, and named in `deploy/manifest.json` as
   `"image_pull_secret": "registry/ghcr"`. Ask the user to run, in their own terminal (the token is typed at a
   hidden prompt):

```sh
read -rs TOKEN; printf '{"username":"<github-user>","password":"%s"}' "$TOKEN" | vexctl secret put --region <region> registry/ghcr; unset TOKEN
```

Another private registry works the same way with its own username and token, under `registry/<name>`.
Vextura pulls the image with that credential on every instance start and does not keep it; the function runs
in a sandbox.

## 5. Deploy, list, invoke

```sh
vexctl fn deploy --image ghcr.io/<github-user>/<svc>@sha256:<digest>
vexctl fn list
vexctl fn invoke <function> <Op> --input '{}' --idempotency-key "$(uuidgen)"
```

- `fn deploy` reads `deploy/manifest.json` (or the manifest path given first), writes the function manifest,
  then syncs. With several functions, pass `--image <function>=<ref>` once per function.
- **Always give the full image reference, registry host included** (`ghcr.io/<github-user>/<svc>@sha256:...`),
  the one the image was pushed to, in `--image` and in `deploy/manifest.json`. A reference without its registry
  (`<user>/<svc>:<tag>`) deploys without an error, but every invoke of that function then fails with
  `DependencyUnavailable`. This is a known platform bug; until it is fixed, deploy again with the full
  reference.
- `fn invoke` needs `--idempotency-key`: a new key per distinct call; the same key repeats the same call.
  `--input` is the operation's input as JSON. A call takes about two seconds; the result shows the caller's
  tenant.
- **Logs:** what the function writes to **stderr** during a call comes back with that call. `fn invoke` and
  `vexctl fn invocation get <id>` print `log_tail` (the last 4 KiB of that invocation's stderr) and
  `log_truncated: true` when earlier output was cut; `-o json` carries both fields. No stderr, no `log_tail`.
  Stdout stays the function's reply channel: log to stderr only. **Never write secrets, tokens or passwords to
  stderr**: the tail is stored with the invocation and shown to anyone in the tenant who can read it.

## 6. Call your function directly (curl, or from your own code)

`vexctl fn invoke` is the simplest call. To call the deployed function over plain HTTPS (for a raw HTTP test,
from a script, or from the user's own AI or tooling), use the three calls below. They go only to the user's
own tenant: its token issuer and its own function. Needs `curl`, `jq` and `uuidgen`.

The gateway URL and the tenant come from the user's onboarding (the plugin's README lists the gateway URL);
never guess them. Tokens stay in shell variables: never print them, and never put a password or token on a
command line. The password is typed at a hidden prompt; secrets reach `curl` on stdin only (`@-`).

**a. Session token** (the same password grant `vexctl login` uses; run in the user's own terminal):

```sh
GW=<gateway-url>; T=<tenant>; FN=<function>
read -rs PW
SESSION=$(printf '%s' "$PW" | curl -sS "$GW/auth/auth/token" --data-urlencode grant_type=password --data-urlencode "tenant=$T" --data-urlencode username=<user> --data-urlencode password@- | jq -r '.access_token // empty'); unset PW
```

**b. Function token** (token exchange: audience `vex-fn`, scope `vex-fn:invoke` to call, `vex-fn:read` to read
a result later; the token lives about 5 minutes, so exchange again when it expires):

```sh
FNTOKEN=$(printf '%s' "$SESSION" | curl -sS "$GW/auth/auth/token" --data-urlencode grant_type=urn:ietf:params:oauth:grant-type:token-exchange --data-urlencode "tenant=$T" --data-urlencode subject_token@- --data-urlencode subject_token_type=urn:ietf:params:oauth:token-type:access_token --data-urlencode audience=vex-fn --data-urlencode scope=vex-fn:invoke | jq -r '.access_token // empty')
```

The token path really is `/auth/auth/token` (the gateway's `/auth` prefix, then the issuer's own path).

**c. Invoke** (the bearer header is read from stdin, so the token is never on the command line):

```sh
printf 'Authorization: Bearer %s\n' "$FNTOKEN" | curl -sS -X POST "$GW/fn/tenants/$T/functions/$FN/invocations" -H @- -H 'Content-Type: application/json' -H "Idempotency-Key: $(uuidgen)" --data '{"operation":"<Op>","input":{}}'
```

It answers `200` with `{id, tenant, function, operation, status, output, started_at, finished_at}`, plus
`log_tail` and `log_truncated` when the function wrote to stderr (step 5, Logs): `status` is `succeeded` (read
`output`) or `failed`. Use a new `Idempotency-Key` per distinct call; sending the same key
again replays the recorded result instead of running the operation again.

**Public `/t/` routes** (a `@gwRoute` under `/t/<tenant>/<function>/...`, served by the gateway) take the tenant's
**session token** (step a, the password-grant token `vexctl login` holds), not the function token of step b, which
is for `/fn/tenants/...` invocations only and is refused on `/t/` routes. Send it the same way, from stdin:
`printf 'Authorization: Bearer %s\n' "$SESSION" | curl -sS -X POST "$GW/t/$T/$FN/<path>" -H @- ...`. The path must start
with `/t/<tenant>/<function>/` where `<function>` is the operation's `@gwUpstream(kind: "fn", name: ...)`; `vexctl
contract plan` and `submit` refuse any other path before calling anything (exit 4).

**Read a result later** with a function token exchanged with `scope=vex-fn:read` (step b), and the `id` from
the invoke answer:

```sh
printf 'Authorization: Bearer %s\n' "$FNTOKEN" | curl -sS "$GW/fn/tenants/$T/invocations/<id>" -H @-
```

The user's own backend calls routes with a service account: see section 8.

**End-to-end check** (when the user asks Claude to run their service): `vexctl fn deploy` -> `vexctl fn list`
-> `vexctl fn invoke` (step 5), then the curl calls above for a raw HTTP test; report both results.

## Your tool grant (the tenant's choice)

The tenant decides whether the platform's MCP tool (`vex-mcp`) may invoke its functions on behalf of the
tenant's users; the Claude tools of step 7 work only while it does. `vexctl tenant init` grants it by default; the tenant can see, revoke and grant it again at
any time. The grant is a binding the tenant owns in its own IAM (role `tool-fn-invoker`, scope: every function
of the tenant in that region); it lets `vex-mcp` call functions only, never read secrets (that is the separate
`vexctl secret grant`). Run these as the tenant's root:

```sh
vexctl tool list
vexctl tool revoke vex-mcp
vexctl tool grant vex-mcp --region <region>
```

- `tool list` shows the grant (`vex-mcp  b-tool-vex-mcp-fn-invoker  tool-fn-invoker  <scope>`), or only the
  header row when there is none.
- `tool revoke vex-mcp` deletes every binding that names `vex-mcp` and prints `vex-mcp holds no grant in this
  tenant now`; from then on its calls to the tenant's functions are refused. Running it again changes nothing.
- `tool grant vex-mcp --region <region>` creates the grant again (rerunning it prints `already-set`).
- A rerun of `tenant init` keeps the revoke: it prints `skipped: revoked by tenant` and
  `to grant it again: vexctl tool grant vex-mcp --region <region>`, and grants nothing.

## 7. Claude tools for your function (MCP)

The tenant's deployed function can be Claude's tools: one MCP tool per operation, served by the tenant's own
MCP server. The tool call runs the function as the signed-in user's tenant. It needs the function deployed
(step 5) and the tenant's tool grant ("Your tool grant", above): with the grant revoked, the tool answers that the call
was not made.

**a. A tools contract** (for example `smithy/<svc>-tools.smithy`): a service opted in with
`@vextura.mcp#vexMcpService`, and on each operation `@vextura.fn#vexFn` naming the deployed function (replace `sample-echo` with the name `vexctl fn list` shows). The
operation names are the function's operations (as `vexctl fn invoke` takes them); the input shape is the tool's
input; the documentation comment is the tool's description. No `targetUrl` and no `@http`: Vextura runs the
function.

```smithy
$version: "2"

namespace acme.echo

use vextura.mcp#vexMcpService
use vextura.fn#vexFn

/// The tenant's echo function as Claude tools.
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

**b. Do not run `vexctl contract validate` on this contract.** It wrongly rejects a function tools contract
(`no-platform-fn`, `target-url-required`, `http-binding`); this is a known bug. `contract submit` does not run
those offline checks. Go straight to submit.

**c. Submit it** (creates the tools for the signed-in tenant):

```sh
vexctl contract submit smithy/<svc>-tools.smithy
```

It plans, then applies that plan. Each tool shows as a `CREATE` entry with `resource_kind: tool`, a
`resource_id` such as `echo.echo_echo`, and `function` and `operation` in its `after` value; `read_back` says
`verified: true`. The result lists `vextura.fn#vexFn` under `unclaimed_traits`: expected, not an error (the
function itself comes from `vexctl fn deploy`, not from submit). Submitting the same file again changes
nothing; after a contract change, submit again.

**A contract submit is your tenant's complete set of MCP tools: submit all your contract files together, or the earlier tools are removed.** Tools that are not in the
submitted files get a `DELETE` entry. If the tenant already has tools from another contract (an API contract
from vextura-connect, or another tools contract), name every file in one command, for example
`vexctl contract submit smithy/<svc>-tools.smithy vextura/<other>/smithy/<other>.smithy`; the result shows the
existing tools as `UNCHANGED`. When the tenant may already have tools, run the same command with `--dry-run`
first and read its `DELETE` entries; if one is unexpected, tell the user and add the missing file.

**d. Connect Claude Code** (once per project or machine):

```sh
vexctl mcp connect
```

It prints the MCP URL and adds the tenant's MCP server with `vexctl mcp token` as its headersHelper (no token is
stored). Claude sees each tool as `<endpoint>__<tool>`: the submit result's `resource_id` with its `.` replaced
by two underscores, for example `echo.echo_echo` becomes `echo__echo_echo`. `/mcp` in Claude Code lists the
server and its tools.

**Check it** (when the user asks Claude to): call the tool, then `vexctl tool revoke vex-mcp` and call it again
(the call is refused: `vex-fn refused the function call for the caller's tenant`), then
`vexctl tool grant vex-mcp --region <region>` and call it once more (it works). The grant is the tenant's own
choice: leave it the way the user wants it.

## 8. Call your API from a browser or your server

Three ways to call a route of your tenant. Every route has the shape **`/t/<tenant>/<function>/<path>`**, where
`<function>` is the operation's `@gwUpstream(kind: "fn", name: "<function>")`; `vexctl contract validate`, `plan`
and `submit` refuse any other path before calling anything.

**a. A public read from a browser.** A route with `@gwAuth(mode: "none")` needs no token. The platform rate-limits
it per IP and calls your function itself. CORS is enabled on every `/t/` route (`Access-Control-Allow-Origin: *`,
the `Authorization` header allowed, no cookies), so a web page can call it directly.

```smithy
@readonly
@http(method: "GET", uri: "/products")
@gwRoute(path: "/t/<tenant>/catalog/products", method: "GET")
@gwAuth(mode: "none")
@gwUpstream(kind: "fn", name: "catalog")
operation ListProducts {}
```

```js
const GATEWAY = "<gateway-url>"; // from your onboarding (the plugin README lists it), never guessed
const res = await fetch(`${GATEWAY}/t/<tenant>/catalog/products`);
const products = await res.json();
```

**A public route is visible to anyone who knows its URL, and anyone may call it.** Do not put anything private
behind `mode: "none"`. `vexctl contract validate`, `plan` and `submit` print one warning per such route:
`PUBLIC route <METHOD> <path> (operation <op>): anyone can call it without a token; rate-limited per IP`. It is a
warning, not an error.

**b. Server to server.** Your own backend calls routes with a service account that may call exactly the routes you
name. The secret is written only to a file with mode 0600; it is never printed.

```sh
vexctl service-account create orders-backend --route "GET /t/<tenant>/catalog/products" --region <region> --secret-file ./orders-backend.secret
vexctl call GET /t/<tenant>/catalog/products --as <client-id> --secret-file ./orders-backend.secret   # a quick check
```

The server then asks the issuer for a token (`client_credentials`, audience `vex-api-gw`) and sends it as a
bearer on each call. The secret reaches `curl` on stdin only:

```sh
printf '%s' "$(cat ./orders-backend.secret)" | curl -sS "$GW/auth/auth/token" --data-urlencode grant_type=client_credentials --data-urlencode "tenant=$T" --data-urlencode client_id=<client-id> --data-urlencode client_secret@- --data-urlencode audience=vex-api-gw
```

It answers `{access_token, expires_in}`. A minimal Go client that caches the token until it expires, then calls the route:

```go
package main

import (
	"encoding/json"
	"io"
	"net/http"
	"net/url"
	"os"
	"strings"
	"sync"
	"time"
)

type client struct {
	gw, tenant, id, secretFile string // gw is the gateway URL from your profile
	mu                         sync.Mutex
	token                      string
	expires                    time.Time
}

func (c *client) bearer() (string, error) {
	c.mu.Lock()
	defer c.mu.Unlock()
	if c.token != "" && time.Now().Before(c.expires.Add(-time.Minute)) {
		return c.token, nil
	}
	secret, err := os.ReadFile(c.secretFile)
	if err != nil {
		return "", err
	}
	resp, err := http.PostForm(c.gw+"/auth/auth/token", url.Values{
		"grant_type": {"client_credentials"}, "tenant": {c.tenant}, "client_id": {c.id},
		"client_secret": {strings.TrimSpace(string(secret))}, "audience": {"vex-api-gw"}})
	if err != nil {
		return "", err
	}
	defer resp.Body.Close()
	var t struct {
		AccessToken string `json:"access_token"`
		ExpiresIn   int    `json:"expires_in"`
	}
	if err := json.NewDecoder(resp.Body).Decode(&t); err != nil || t.AccessToken == "" {
		return "", io.ErrUnexpectedEOF
	}
	c.token, c.expires = t.AccessToken, time.Now().Add(time.Duration(t.ExpiresIn)*time.Second)
	return c.token, nil
}

func (c *client) get(path string) (*http.Response, error) { // path: /t/<tenant>/<function>/<path>
	tok, err := c.bearer()
	if err != nil {
		return nil, err
	}
	req, _ := http.NewRequest(http.MethodGet, c.gw+path, nil)
	req.Header.Set("Authorization", "Bearer "+tok)
	return http.DefaultClient.Do(req)
}
```

**c. Logged-in end users of your app (your own identity provider).** Live on every tenant.

1. Register the provider once: `vexctl tenant user-issuer set auth0 --issuer <issuer-url> --jwks-uri <jwks-url> --audience <api-id>`. Check it with `vexctl tenant user-issuer list` (`get <name>`, `delete <name>` also exist). Issuer and JWKS must be https on a public host; 1 to 5 audiences; up to 3 providers per tenant; `--claim k=v` requires a claim value.
2. Mark each route the users may call with `@gwAuth(mode: "oidc")` in the contract and deploy it.
3. From the browser, call the route with the user's access token from your provider: `Authorization: Bearer <access-token>`.

**How your function reads the end user.** On an oidc route the platform verifies the token, then adds a top-level `caller` member to the invoke event (VexEvent v2, read from stdin), next to the request fields:

```json
"caller": {"issuer": "<issuer-url>", "subject": "<user-id>", "email": "<user-email>", "kind": "end_user"}
```

`caller` is present only on `@gwAuth(mode: "oidc")` routes. Public routes and service-account calls carry no `caller`, so treat its absence as "not a signed-in end user". Trust `caller`, never an identity the request body claims.

## Not available yet (say so when asked; do not promise or work around it)

- Upgrading vexctl in place: there is no upgrade command; re-run the install script.

## Errors: what to tell the user

| You see | Meaning and next step |
|---|---|
| `no codegen channel ... install it` | The generate channel is missing: re-run the vexctl install script, then rerun step 2. |
| `codegen core answered outside its protocol` | The contract is not a function-service contract (for example a `targetUrl` MCP contract): start from the archive's `example/notes.smithy` style. |
| generate cannot read `smithy/` | The Smithy CLI is missing: install it, or pass the JSON AST with `--contract model.json`. |
| `go test` fails on a stub | A use case in `application/` is not implemented yet: implement it (step 3). |
| `login required` | Not signed in: run vextura-onboard (or `vexctl login` in the user's terminal). |
| fn deploy or invoke: forbidden / missing role | The root has no fn-admin yet: `vexctl tenant init --region <region>` as root, then retry. |
| fn invoke or a tool call: `DependencyUnavailable` right after a successful deploy | The image was deployed without its registry host (`<user>/<svc>:<tag>`): `vexctl fn deploy --image <function>=<registry>/<user>/<svc>@sha256:<digest>` with the full reference (step 5). |
| `contract validate` on the tools contract: `no-platform-fn`, `target-url-required`, `http-binding` | A known bug for function tools contracts: skip validate and run `vexctl contract submit` (step 7b). |
| a tool answers `the tool call was not made: vex-fn refused the function call for the caller's tenant` | The tenant's tool grant is revoked: `vexctl tool grant vex-mcp --region <region>` if the user wants the tools to work (it is their choice). |
| a tool is missing from `/mcp` | Usually a later submit of a different contract removed it (a submit is the tenant's complete set of tools): submit all the contract files together in one `vexctl contract submit` and check its `CREATE` entries; the tool name is `<endpoint>__<tool>` (step 7c, 7d). |
| fn invoke: idempotency key required | Add `--idempotency-key "$(uuidgen)"`. |
| the function will not start / `exec format error` | The image is not `linux/amd64` (for example built on an Apple-silicon Mac): rebuild with `docker buildx build --platform linux/amd64 ... --push`, then deploy the new digest. |
| image pull denied / unauthorized / not found | The package is private (GHCR's default): make it public, or add the pull credential and `image_pull_secret` (step 4). Also check the token still has `read:packages` and the digest is right. |
| curl token call: `401` / `invalid_grant` (session token) | Check the tenant and username; within about 5 minutes of `vexctl tenant init`, wait a minute and retry. `SESSION` empty means the call failed: rerun it without the `jq` part to see the error (it carries no token). |
| curl invoke: `401` | The function token expired (about 5 minutes) or was exchanged for another scope: redo step 6b with `vex-fn:invoke`. |
| curl invoke: `403` | The signed-in user lacks the fn role: `vexctl tenant init --region <region>` as root. |
| `unknown command` for `generate` or `fn deploy --image` | vexctl is older than v0.10.0: re-run the install script. |
| `unknown command` for `tool list`, `tool grant` or `tool revoke` | vexctl is older than v0.11.0: re-run the install script. |
| the tool grant is back after a revoke and a `tenant init` rerun | vexctl is older than v0.12.1, whose init keeps the revoke: re-run the install script, then `vexctl tool revoke vex-mcp` again. |

Show any other error as printed and stop; never work around it with another tool.

## Reply

Reply with the generated file count and test result, the image reference deployed (by digest), what
`vexctl fn list` shows, and the invoke result.
With step 7, also the MCP URL `vexctl mcp connect` printed and the tool names as Claude sees them
(`<endpoint>__<tool>`).

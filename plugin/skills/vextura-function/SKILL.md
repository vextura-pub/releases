---
name: vextura-function
description: Generate a Go service from the user's Smithy contract and story with `vexctl generate`, implement its use cases, test it, push its image to the user's own registry, deploy it as the tenant's function with `vexctl fn deploy`, and invoke it with `vexctl fn invoke`. Use when the user wants Vextura to run their code (not call an API they host), or says "generate a service", "deploy a function". Needs a tenant (vextura-onboard first).
---

# vextura-function

The second path on Vextura: instead of Vextura calling an API the user hosts (vextura-interview ->
vextura-contract -> vextura-connect), Vextura **runs the user's code** as their tenant's function. The code,
the repository, the CI and the container registry stay the user's.

Every step runs on the user's machine with `vexctl` (v0.10.0 or later). Never ask for, echo, or pass a
password, token or registry credential on a command line or in the chat: secrets go on stdin, typed by the
user in their own terminal. The region comes from the user's onboarding (vextura-onboard); never guess it.

## 0. Prerequisites (check, do not install silently)

- Signed in: `vexctl auth status` shows a session. If not, run vextura-onboard first.
- `vexctl tenant init --region <region>` was run once as the tenant's root: it gives the root the fn-admin
  role that `fn deploy` and `fn invoke` need.
- Go 1.25 or later (`go version`).
- The Smithy CLI (`smithy --version`), or the contract as a Smithy JSON AST file (`--contract model.json`).
- Docker (or another OCI image builder) and push access to a container registry the user already uses.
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

The user builds and pushes to their own registry (any: GHCR, ECR, GCR, Docker Hub, Harbor, ...), then reads
the pushed digest:

```sh
docker build -t <registry>/<org>/<svc>:<tag> . && docker push <registry>/<org>/<svc>:<tag>
docker inspect --format '{{index .RepoDigests 0}}' <registry>/<org>/<svc>:<tag>
```

Deploy the `<registry>/<org>/<svc>@sha256:<digest>` reference that prints, never a moving tag.

**Private registry** (skip when the image is public): the user stores a pull credential in their own vault
and names its path in `deploy/manifest.json` as `"image_pull_secret": "registry/<name>"`. Ask the user to
run, in their own terminal (the token is typed at a hidden prompt):

```sh
read -rs TOKEN; printf '{"username":"<registry-user>","password":"%s"}' "$TOKEN" | vexctl secret put --region <region> registry/<name>; unset TOKEN
```

Vextura pulls the image with it on every instance start and does not keep it. Pulling from any registry,
public or private, is supported; the function runs in a sandbox.

## 5. Deploy, list, invoke

```sh
vexctl fn deploy --image <registry>/<org>/<svc>@sha256:<digest>
vexctl fn list
vexctl fn invoke <function> <Op> --input '{}' --idempotency-key "$(uuidgen)"
```

- `fn deploy` reads `deploy/manifest.json` (or the manifest path given first), writes the function manifest,
  then syncs. With several functions, pass `--image <function>=<ref>` once per function.
- `fn invoke` needs `--idempotency-key`: a new key per distinct call; the same key repeats the same call.
  `--input` is the operation's input as JSON. A call takes about two seconds; the result shows the caller's
  tenant.

## Not available yet (say so when asked; do not promise or work around it)

- MCP tools (Claude tools) that call the tenant's own functions: not yet. Claude tools today call an API the
  user hosts (vextura-connect).
- A public REST endpoint on the Vextura gateway for the user's contract: not yet. Call the function with
  `vexctl fn invoke`.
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
| fn invoke: idempotency key required | Add `--idempotency-key "$(uuidgen)"`. |
| the function fails to start: image pull refused | Private image without a pull credential, a wrong `image_pull_secret` path, or an expired registry token: redo the private-registry step. |
| `unknown command` for `generate` or `fn deploy --image` | vexctl is older than v0.10.0: re-run the install script. |

Show any other error as printed and stop; never work around it with another tool.

## Reply

Reply with the generated file count and test result, the image reference deployed (by digest), what
`vexctl fn list` shows, and the invoke result.

# Quick start: Claude calls an API through Vextura in 10 minutes

You create your Vextura tenant, describe an HTTPS API in a short contract, and Claude Code calls that API as
tools. No code to write and nothing to host: the API keeps running where it is, and Vextura provides the
sign-in, the permissions and the MCP server.

This quick start uses a free public to-do API, [JSONPlaceholder](https://jsonplaceholder.typicode.com), so
you can see the whole flow before connecting your own API. When you are ready for yours, follow the
[user guide](../docs/onboarding.md).

You need macOS or Linux, `curl`, and [Claude Code](https://claude.com/claude-code).

## 1. Install vexctl

```sh
curl -fsSL https://raw.githubusercontent.com/vextura-pub/releases/main/install.sh | sh
```

The installer checks the download's SHA-256 checksum and installs `vexctl` to `~/.local/bin`. If it prints
`add … to your PATH`, add it (and to your `~/.zshrc` or `~/.bashrc` so new terminals have it too):

```sh
export PATH="$HOME/.local/bin:$PATH"
```

Check: `which vexctl` prints `…/.local/bin/vexctl`.

## 2. Create your tenant

Your tenant is your company's own space on Vextura. Choose its name: 3 to 32 characters, lowercase letters,
digits and dashes (for example your company name). Your password is typed once, hidden, and reaches
`vexctl` on stdin only.

```sh
TENANT=<your-company>
read -rs PW                      # type a password and press Enter (nothing is shown)
printf '%s\n' "$PW" | vexctl signup --tenant "$TENANT" --username "$TENANT-root" \
  --email <you@company.com> --company "<Your Company>" --password-stdin --url https://api-beta.vextura.ai
```

You see: `signed up tenant <your-company>; signed in as <your-company>-root …`

## 3. Set up your tenant (once)

```sh
vexctl tenant init --region beta
```

This creates your tenant's roles and token settings, then prints `tenant initialised`. It is safe to run
again.

## 4. Sign in this computer

```sh
printf '%s\n' "$PW" | vexctl login --tenant "$TENANT" --username "$TENANT-root" --password-stdin \
  --url https://api-beta.vextura.ai; unset PW
vexctl auth status
```

You see: `signed in to tenant <your-company> …` and `machine account sa-… (secret in the keychain)`. Claude
Code signs in with this machine account; its secret stays in your OS keychain.

## 5. Get the example contract

In the folder where you keep this project:

```sh
curl -fsSLO https://raw.githubusercontent.com/vextura-pub/releases/main/demo/todos.smithy
```

Open [`todos.smithy`](todos.smithy): `targetUrl` says where the API is, and it describes two operations. The
`///` comments become the tool descriptions Claude reads. Routes live under `/t/<tenant>/<function>/`: replace
`<tenant>` with your tenant slug and `todos-fn` with your function name before `contract plan`; vexctl v0.19.5 or later
refuses a route outside your tenant's path space before calling anything.

## 6. Check and preview

```sh
vexctl contract validate todos.smithy
vexctl contract plan todos.smithy
```

You see `offline checks passed`, then a plan with `create_count: 2`: one tool per operation. The plan
changes nothing.

## 7. Create the tools

```sh
vexctl contract submit todos.smithy
vexctl contract status
```

You see `create_count: 2` and `verified: true` (Vextura reads the tools back and checks them against the
contract), then `state: IN_SYNC`.

## 8. Connect Claude Code

```sh
vexctl mcp connect
```

You see `connected MCP server vextura-<your-company>: https://api-beta.vextura.ai/mcp/tenants/<your-company>/mcp`.
No token is stored in Claude Code's settings: it gets a fresh one from `vexctl` each time it connects.

## 9. Ask Claude

In the same folder, start Claude Code:

```sh
claude
```

Accept the "trust this folder" prompt if Claude Code shows it. Type `/mcp` to see `vextura-<your-company>`
connected, then ask:

> Using the vextura tools, get to-do item 7 and tell me its title and whether it is completed.

Claude answers that to-do item 7 is "illo expedita consequatur quia in" and that it is not completed. Try
also "list the first five to-dos" or "how many to-dos are completed?".

## Next: your own API

Write a contract for your API (the [user guide](../docs/onboarding.md) explains the rules), then run steps 6
to 8 with it. Submitting your contract replaces the example tools with yours.

# Demo: Claude calls your API in 10 minutes

In this demo you create your own Vextura tenant, describe an HTTPS API in a short contract, and let Claude
Code call that API as tools. No code to write, nothing to host: the API keeps running where it is, and
Vextura provides the sign-in, the permissions and the MCP server.

The demo uses a free public to-do API, [JSONPlaceholder](https://jsonplaceholder.typicode.com), standing in
for your own. Every command below was run as written on the beta region.

You need: macOS or Linux, `curl`, and [Claude Code](https://claude.com/claude-code) for step 8.

## 0. Install vexctl into a demo folder

```sh
mkdir -p ~/vextura-demo && cd ~/vextura-demo
curl -fsSL https://raw.githubusercontent.com/vextura-pub/releases/main/install.sh | VEXCTL_DIR=~/vextura-demo/bin sh
export PATH=~/vextura-demo/bin:$PATH; hash -r
which vexctl
```

Expected: `vexctl installed to …/vextura-demo/bin/vexctl`, and `which` prints that same path.

## 1. Create your tenant

Pick a tenant name: 3 to 32 characters, lowercase letters, digits and dashes (for example `acme-demo`).
The password is typed once, hidden, and reaches `vexctl` on stdin only.

```sh
TENANT=acme-demo                 # your tenant name
read -rs PW                      # type a password and press Enter (nothing is shown)
printf '%s\n' "$PW" | vexctl signup --tenant "$TENANT" --username "$TENANT-root" \
  --email you@company.com --company "Acme" --password-stdin --url https://api-beta.vextura.ai
```

Expected: `signed up tenant acme-demo; signed in as acme-demo-root …`

## 2. Set up the tenant (once)

```sh
vexctl tenant init --region beta
```

Expected: the roles `mcp-user`, `mcp-admin` and `trait-service`, three bindings, and the token settings are
created, then `tenant initialised`. Safe to run again.

## 3. Sign in this machine

```sh
printf '%s\n' "$PW" | vexctl login --tenant "$TENANT" --username "$TENANT-root" --password-stdin \
  --url https://api-beta.vextura.ai; unset PW
vexctl auth status
```

Expected: `signed in to tenant acme-demo …` and `machine account sa-… (secret in the keychain)`. That machine
account is what Claude Code signs in with later; its secret stays in your OS keychain.

## 4. Get the contract

```sh
curl -fsSLO https://raw.githubusercontent.com/vextura-pub/releases/main/demo/todos.smithy
```

Open [`todos.smithy`](todos.smithy): it says where the API is (`targetUrl`) and describes two operations. The
`///` comments become the tool descriptions Claude reads.

## 5. Check and preview

```sh
vexctl contract validate todos.smithy
vexctl contract plan todos.smithy
```

Expected: `offline checks passed`, then a plan with `create_count: 2`, one tool per operation. The plan
writes nothing.

## 6. Submit: the tools are created

```sh
vexctl contract submit todos.smithy
vexctl contract status
```

Expected: `create_count: 2` and `verified: true` (Vextura reads the tools back and checks they match), then
`state: IN_SYNC` and `conformance_state: HEALTHY`.

## 7. Connect Claude Code

```sh
vexctl mcp connect
```

Expected: `connected MCP server vextura-acme-demo: https://api-beta.vextura.ai/mcp/tenants/acme-demo/mcp`.
No token is stored in Claude Code's settings: it asks `vexctl mcp token` for a fresh one when it connects.

## 8. Ask Claude

Start Claude Code in the same folder, in the same terminal (so it finds `vexctl` on the `PATH`):

```sh
claude
```

The first time, accept the "trust this folder" prompt: Claude Code only runs `vexctl mcp token` in a folder
you trust. Type `/mcp` to see `vextura-acme-demo` connected, then ask:

> Using the vextura tools, get to-do item 7 and tell me its title and whether it is completed.

Expected answer: to-do item 7 is "illo expedita consequatur quia in" and it is not completed. Try also
"list the first five to-dos" or "how many to-dos are completed?".

## Next: your own API

Replace `targetUrl` and the operations in the contract with your API, then run steps 5 to 7 again. The
[user guide](../docs/onboarding.md) explains the contract rules.

## Clean up

To remove the demo from Claude Code: `claude mcp remove vextura-acme-demo` (use your tenant name). To sign
this machine out and delete its machine account: `vexctl logout`.

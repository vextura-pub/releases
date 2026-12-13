---
name: vextura-connect
description: Connect the user's validated contract to Claude: sign in to their Vextura tenant, store the API credential in their own vault, submit the contract (which creates the MCP tools), and add the tenant's MCP server to Claude Code; reply with the MCP URL and the tool names. Use after vextura-contract, or when the user says "connect it". Step 3 of 3.
---

# vextura-connect

Every step runs `vexctl` on the user's machine. Never ask for, echo, or pass a password, token or API key
on a command line or in the chat: secrets go on stdin, typed by the user in their own terminal.

## 1. Sign in (once per machine)

If `vexctl mcp token >/dev/null` fails and the user has no Vextura tenant yet, run vextura-onboard first
(sign-up, tenant init, login) and come back here. With a tenant, ask the user to run this in their own
terminal (the gateway URL and tenant come from their Vextura onboarding; never guess them):

```sh
read -rs PW; printf '%s\n' "$PW" | vexctl login --tenant <tenant> --username <user> --password-stdin --url <gateway-url>; unset PW
```

`login` also creates this machine's own service account of the tenant; its secret goes to the OS keychain.
Within about 5 minutes of a new tenant's `vexctl tenant init`, an `invalid_credential` answer is not a
failure: wait a minute and retry (vextura-onboard's error table).

## 2. Store the API credential (skip when the contract has no credentialRef)

The path is the one in `credentialRef: "vault:<path>"`. Ask the user to run, in their own terminal:

```sh
read -rs KEY; printf '%s' "$KEY" | vexctl secret put <path> --region <region>; unset KEY
vexctl secret grant <path> --region <region> --subjects vex-mcp
```

The grant lets the tenant's MCP server read that one secret for tool calls; nothing else can. The subject is
exactly `vex-mcp` (the reader's token subject), never `service:vex-mcp`. vex-mcp sends the value upstream as
`Authorization: Bearer <value>`. To rotate the key, run the `secret put` line again: the next tool call uses
it, with no new grant or submit. If a tool says the vault refused the credential, the grant is missing or its
subject is not exactly `vex-mcp`.

## 3. Submit the contract

```sh
vexctl contract submit vextura/<svc>/smithy/<svc>.smithy
```

It plans (a dry run), then applies exactly that plan for the signed-in tenant. Report the plan lines and
the applied result. A failure names the claim that failed: show it and stop.

A contract submit is your tenant's complete set of MCP tools: submit all your contract files together, or the earlier tools are removed. Tools that are not in the
submitted files get a `DELETE` entry. If the tenant already has tools from another contract (for example a
function tools contract, vextura-function step 7), name every file in one command:
`vexctl contract submit vextura/<svc>/smithy/<svc>.smithy <other>.smithy`. If the result has a `DELETE` entry
the user did not expect, tell them and submit again with all the files.

The result lists `vextura.apigw#gwRoute` under `unclaimed_traits`. That is expected, not an error: Vextura
does not publish a public REST route on its gateway for a customer contract yet. The MCP tools are created
and work; tell the user so and go on.

Tools for the tenant's own Vextura functions (code Vextura runs, not an API the user hosts) use a different
contract, with `@vextura.fn#vexFn` instead of `targetUrl`, and depend on the tenant's tool grant, which is the
tenant's choice (`vexctl tool list` shows it, `vexctl tool revoke vex-mcp` removes it): follow vextura-function,
step 7.

## 4. Connect Claude Code

```sh
vexctl mcp connect
```

It adds the tenant's own MCP server (URL from the login profile) with `vexctl mcp token` as its
headersHelper, so Claude signs in on its own and no token is stored in Claude's settings.

## Reply

Reply with:

- the MCP URL `vexctl mcp connect` printed;
- the tool names: the tool resources the submit result lists (vex-mcp names them `<endpoint>__<tool>`);
- that `/mcp` in Claude Code shows the server, and that the API keeps running on the user's own host.

## Not available yet (say so when asked; do not promise or work around it)

- A public REST endpoint on the Vextura gateway for the user's contract (the unclaimed `gwRoute` above).
- Upgrading vexctl in place: there is no upgrade command; re-run the vexctl install script.

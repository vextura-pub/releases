---
name: vextura-onboard
description: Self-service onboarding for a user with no Vextura tenant yet: gather the tenant details, have the user sign up, initialise the tenant and sign this machine in with vexctl in their own terminal, and check the session. Use first, when the user wants to start with Vextura, has no tenant or account, or vextura-connect finds no sign-in. Step 0 (vextura-onboard -> vextura-interview -> vextura-contract -> vextura-connect, or vextura-onboard -> vextura-function).
---

# vextura-onboard

The entry point for a new customer. Every step runs `vexctl` (v0.12.1 or later) on the user's machine.
Never ask for, echo, or pass a password on a command line or in the chat: the user types it at a hidden
prompt in their own terminal and it reaches `vexctl` on stdin only.

## 0. Already onboarded?

Ask once: "Do you already have a Vextura tenant?" If yes, or if `vexctl auth status` already shows a
signed-in session, skip to step 4 (sign in) or straight to vextura-interview / vextura-connect.

## 1. Gather (one message, numbered; state defaults instead of asking)

1. **Tenant slug**: your organisation's id on Vextura, 3 to 32 characters of `a-z`, `0-9` and `-`, not
   starting or ending with `-` (e.g. `acme`). Some names are reserved; the sign-up says so.
2. **Username** of the tenant's first (root) user. Default: `<tenant>-root`.
3. **Email** of that user.
4. **Company** name, as it should be displayed.
5. **Gateway URL** and **region**: both come from the Vextura onboarding information (the plugin's README
   lists the current ones). Never guess them.

Check the slug against the rule above before going on; ask again when it does not match.

## 2. Sign up (the user runs it, in their own terminal)

Ask the user to run this in their own terminal, not in the chat (it reads the new password at a hidden
prompt and never puts it on the command line):

```sh
read -rs PW; printf '%s\n' "$PW" | vexctl signup --tenant <tenant> --username <user> --email <email> --company "<company>" --password-stdin --url <gateway-url>; unset PW
```

It creates the tenant and its root user, then signs in as that root (the gateway URL is stored in the
`default` profile, so later commands do not need `--url`). Ask the user to paste the output lines (they
never contain a password or token).

## 3. Initialise the tenant

A new tenant has no roles yet. As its root, run (safe to rerun; each step prints created, updated or
already-set):

```sh
vexctl tenant init --region <region>
```

The last step is a default the user may refuse: it grants the platform's MCP tool (`vex-mcp`) permission to
invoke the tenant's own functions on behalf of the tenant's users, printed as `vex-iam binding
b-tool-vex-mcp-fn-invoker (tool vex-mcp): created` with its revoke command. Tell the user it is their choice
and how to manage it (vextura-function, "Your tool grant"). To initialise without it, add `--no-tool-grant`.

## 4. Sign this machine in

Ask the user to run, in their own terminal:

```sh
read -rs PW; printf '%s\n' "$PW" | vexctl login --tenant <tenant> --username <user> --password-stdin; unset PW
```

`login` also creates this machine's own service account of the tenant; its secret goes to the OS
keychain. Then check the session:

```sh
vexctl auth status
```

## Errors: what to tell the user

| vexctl says | Meaning and next step |
|---|---|
| `tenant <t> already exists` | The slug is taken (sign-up never takes an existing tenant). Choose another slug and rerun step 2. If it is the user's own tenant, skip to step 4. |
| `tenant slug <t> is reserved` / `username <u> is reserved` | Choose another slug or username and rerun step 2. |
| `too many sign-ups from this address` (HTTP 429) | Rate limited: wait a minute, then rerun step 2 unchanged. |
| `tenant <t> was created, but signing in failed` | The tenant exists: go on with step 4, then step 3, then step 4 again. |
| login: `a new tenant has no roles yet ... run vexctl tenant init` | Step 3 was skipped or failed: run step 3, then step 4 again. |
| `invalid_credential` within about 5 minutes of step 3 | Not a failure: the new tenant's settings are still reaching the gateway. Wait a minute and retry the same command; keep retrying for up to 5 minutes. Only after that, treat it as a wrong username or password. |
| `only the tenant's root user can run tenant init` | Sign in as the root user (step 4 with the root username), then rerun step 3. |

Show any other error as printed and stop; never work around it with another tool.

## Reply

Reply with the tenant, the signed-in user and what `vexctl auth status` shows, then offer the two next
paths and let the user choose:

1. **Claude uses an API you host**: vextura-interview -> vextura-contract -> vextura-connect (your API's
   operations become Claude tools). With a validated contract already, go straight to vextura-connect.
2. **Vextura runs your code**: vextura-function (generate a Go service from a contract and story, push its
   image to your registry, deploy it as your tenant's function, invoke it with vexctl).

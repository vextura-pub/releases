---
name: vextura-interview
description: Interview the user (at most 5 questions) about the HTTPS API they want Claude to use through their Vextura tenant, and write a user story with testable acceptance criteria. Use when the user wants Claude to call their own API or service, before any Smithy is written. Step 1 of 3 (vextura-interview -> vextura-contract -> vextura-connect).
---

# vextura-interview

Turn "I want Claude to use my API" into a short story the contract skill can make mechanical. Write no
Smithy here.

State this once, plainly: **you host the API** (it stays on your own HTTPS server). Vextura turns its
contract into MCP tools on your tenant's own MCP server and calls your API for each tool call, with the
credential you store in your own vault.

If the user points at a local repository, read its routes or OpenAPI document locally instead of asking
what it already answers. Nothing from the repository leaves the machine in this step.

## Ask at most 5 questions, in one message, numbered

Skip any the user or the repository already answered; state sensible defaults instead of asking.

1. **Base URL** of the API (must be `https://`, e.g. `https://api.example.com`). No credentials in it.
2. **Which operations** should Claude be able to call? For each: method, path, what it does. Default: the
   read operations only; writes only when the user asks.
3. **Inputs and outputs** of each operation: names and types (string, integer, boolean, list).
4. **Authentication** the API expects (for example a bearer API key). Never ask for the value here.
5. **Service name**: short, lowercase letters and digits (e.g. `orders`).

## Output

Write `vextura/<svc>/story.md`:

```markdown
# <svc>

## Story
As a <who>, I want Claude to <do what> with <svc> so that <why>.

## API
Base URL: https://...
Authentication: <none | bearer API key | ...> (the value is stored later with `vexctl secret put`, never here)

## Operations
- <OperationName>: <METHOD> <path> - <one line>; input <fields>; output <fields>

## Acceptance criteria
- AC1: <Given/When/Then, one observable behaviour of a tool call>
```

Show it and ask the user to confirm before running vextura-contract.

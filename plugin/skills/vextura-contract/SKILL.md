---
name: vextura-contract
description: Write a Smithy contract for the user's own HTTPS API from vextura/<svc>/story.md (or the local repo's routes or OpenAPI), opted in to MCP tools with @vextura.mcp#vexMcpService, and loop on `vexctl contract validate` until it passes. Use after vextura-interview, or when the user asks for a Vextura contract for an API. Step 2 of 3.
---

# vextura-contract

The contract is the source of truth: Vextura derives the MCP tools from it (one tool per published
operation, the operation's `///` documentation as the tool description, its input as the tool's schema).
Write it carefully: the documentation is the model's only manual for the API.

## Write `vextura/<svc>/smithy/<svc>.smithy`

Use exactly this shape; replace the example names. The namespace is the customer's own (never `vextura.*`).

```smithy
$version: "2"

namespace acme.orders

use vextura.mcp#vexMcpService
use vextura.mcp#vexMcp
use vextura.apigw#gwRoute

/// Orders of the acme shop.
@vexMcpService(
    targetUrl: "https://api.acme.example"
    credentialRef: "vault:orders/api-key"
)
service Orders {
    version: "2026-11-20"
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

- **Opt-in.** Only a service with `@vexMcpService` gets tools. `targetUrl` is the API's `https://` base URL
  (no credentials, query or fragment). `credentialRef` is `vault:<path>` (a reference to the user's own
  vault, never the secret); omit it when the API needs no credential.
- **Every exposed operation** has `///` documentation, `@http(method, uri)` (how the tool calls the API) and
  `@gwRoute(path, method)` with the same values (it publishes the operation). `@readonly` on reads.
- **Hide an operation** from Claude with `@vexMcp(exclude: "true")`.
- Static paths before parameterized siblings (`/orders/search` before `/orders/{id}`).
- No `@vexFn`: in this version the user's own API serves every operation.

## Validate, and loop

```sh
vexctl contract validate vextura/<svc>/smithy/<svc>.smithy
```

Fix every `error` finding and run it again until it exits 0. Read `warning` findings to the user. Then
`vexctl contract plan vextura/<svc>/smithy/<svc>.smithy` (needs `vexctl login`) is the authoritative check:
Vextura's own dry run, which writes nothing. Show its plan (the tools it would create) and go to
vextura-connect.

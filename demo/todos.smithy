$version: "2"

namespace acme.todos

use vextura.mcp#vexMcpService
use vextura.apigw#gwRoute
use vextura.apigw#gwUpstream

/// To-do items of the Acme team.
@vexMcpService(
    targetUrl: "https://jsonplaceholder.typicode.com"
)
service Todos {
    version: "2026-12-02"
    operations: [ListTodos, GetTodo]
}

/// List all to-do items.
@readonly
// Replace <tenant> with your tenant slug and todos-fn with your function: routes live under /t/<tenant>/<function>/.
@gwRoute(path: "/t/<tenant>/todos-fn/todos", method: "GET")
@gwUpstream(kind: "fn", name: "todos-fn")
@http(method: "GET", uri: "/todos")
operation ListTodos {
    output := {
        @required
        todos: TodoList
    }
}

/// One to-do item by its numeric id (1-200). Not found when there is no such item.
@readonly
// Replace <tenant> and todos-fn as above.
@gwRoute(path: "/t/<tenant>/todos-fn/todos/{id}", method: "GET")
@gwUpstream(kind: "fn", name: "todos-fn")
@http(method: "GET", uri: "/todos/{id}")
operation GetTodo {
    input := {
        @required
        @httpLabel
        id: String
    }
    output: Todo
}

structure Todo {
    @required
    id: Integer

    @required
    title: String

    @required
    completed: Boolean

    userId: Integer
}

list TodoList {
    member: Todo
}

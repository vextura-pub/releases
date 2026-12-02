$version: "2"

namespace acme.todos

use vextura.mcp#vexMcpService
use vextura.apigw#gwRoute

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
@gwRoute(path: "/todos", method: "GET")
@http(method: "GET", uri: "/todos")
operation ListTodos {
    output := {
        @required
        todos: TodoList
    }
}

/// One to-do item by its numeric id (1-200). Not found when there is no such item.
@readonly
@gwRoute(path: "/todos/{id}", method: "GET")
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

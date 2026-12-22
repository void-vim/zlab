Simple http-server (CRUD)

```bash
# Create
curl -X POST http://127.0.0.1:8080/todos -d '{"title":"learn zig"}'

# Read all
curl http://127.0.0.1:8080/todos

# Read one
curl http://127.0.0.1:8080/todos/1

# Update
curl -X PUT http://127.0.0.1:8080/todos/1 -d '{"title":"learn zig","done":true}'

# Delete
curl -X DELETE http://127.0.0.1:8080/todos/1
```

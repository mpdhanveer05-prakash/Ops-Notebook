environment = "test"

services = {
  db = {
    image = "postgres:17-alpine"
  }
  cache = {
    image = "valkey/valkey:8-alpine"
  }
  web = {
    image    = "nginx:1.27-alpine"
    port     = 8085
    replicas = 2
  }
}

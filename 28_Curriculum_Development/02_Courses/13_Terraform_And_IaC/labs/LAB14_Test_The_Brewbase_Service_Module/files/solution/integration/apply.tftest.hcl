# Apply-mode test: creates a real container through the Docker provider and
# destroys it again when the test file finishes. Needs a running Docker daemon.
variables {
  environment = "dev"
  host_port   = 18081
}

run "container_is_created" {
  command = apply

  assert {
    condition     = docker_container.web.name == "brewbase-web-dev"
    error_message = "Container was not created with the expected name."
  }

  assert {
    condition     = output.url == "http://localhost:18081"
    error_message = "Unexpected URL output."
  }
}

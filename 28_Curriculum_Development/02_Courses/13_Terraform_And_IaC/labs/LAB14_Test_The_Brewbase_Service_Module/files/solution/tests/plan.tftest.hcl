# Plan-mode tests with a mock provider: no Docker daemon is needed.
mock_provider "docker" {}

variables {
  environment = "dev"
}

run "naming_follows_convention" {
  command = plan

  assert {
    condition     = docker_container.web.name == "brewbase-web-dev"
    error_message = "Container name must be brewbase-web-<environment>."
  }
}

run "labels_are_complete" {
  command = plan

  assert {
    condition     = alltrue([for k in ["app", "environment", "managed-by"] : contains([for l in docker_container.web.labels : l.label], k)])
    error_message = "Every container needs app, environment and managed-by labels."
  }
}

run "rejects_latest_tag" {
  command = plan

  variables {
    image = "nginx:latest"
  }

  expect_failures = [var.image]
}

run "rejects_unknown_environment" {
  command = plan

  variables {
    environment = "qa"
  }

  expect_failures = [var.environment]
}

run "rejects_privileged_port" {
  command = plan

  variables {
    host_port = 80
  }

  expect_failures = [var.host_port]
}

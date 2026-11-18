# TODO (learner): write the for_each version here (README step 3). `init` works on this skeleton; there is nothing to apply yet.
terraform {
  required_providers {
    docker = {
      source  = "kreuzwerker/docker"
      version = "~> 4.0"
    }
  }
}

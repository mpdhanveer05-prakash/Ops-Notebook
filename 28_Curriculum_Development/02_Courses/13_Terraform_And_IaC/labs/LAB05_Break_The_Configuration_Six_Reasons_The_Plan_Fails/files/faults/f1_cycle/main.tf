# Brewbase dev stack, part 1: the API needs the database address and the database needs the API address.
resource "terraform_data" "api" {
  input = "api-${terraform_data.db.output}"
}

resource "terraform_data" "db" {
  input = "db-${terraform_data.api.output}"
}

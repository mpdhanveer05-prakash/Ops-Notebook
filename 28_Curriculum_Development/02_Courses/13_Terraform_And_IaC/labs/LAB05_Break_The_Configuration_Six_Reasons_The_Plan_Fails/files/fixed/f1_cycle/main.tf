# The database does not need the API address, so the second reference is removed.
resource "terraform_data" "db" {
  input = "db-brewbase"
}

resource "terraform_data" "api" {
  input = "api-${terraform_data.db.output}"
}

# A precondition must reference something outside itself, hence the variable.
resource "terraform_data" "gate" {
  input = "seeded failure"

  lifecycle {
    precondition {
      condition     = !var.fail_plan
      error_message = "Seeded failure: this stack fails its plan on purpose so the FAILED state has rows."
    }
  }
}

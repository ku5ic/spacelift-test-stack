# timestamp() differs on every plan, so every run has a change to confirm.
# With autodeploy off, seeded stacks stop in UNCONFIRMED.
resource "terraform_data" "heartbeat" {
  input = timestamp()
}

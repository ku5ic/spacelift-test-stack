# One tracked run per seeded stack that has a run role, so the Runs views and
# stack states fill in. keepers re-trigger them only when seed_generation
# changes. Unconfirmed stacks stay pinned: a new tracked run would queue
# behind their UNCONFIRMED one and never start.
resource "spacelift_run" "seed" {
  for_each = { for name, s in local.seed_stacks : name => s if s.role != "never" }

  stack_id = spacelift_stack.seed[each.key].id

  keepers = {
    generation = each.value.role == "unconfirmed" ? "pinned" : tostring(var.seed_generation)
  }

  # A run reads its stack's settings when it starts, and these only reference
  # the stack, so without this the first run can plan before they exist.
  depends_on = [
    spacelift_environment_variable.seed_item_count,
    spacelift_context_attachment.seed,
    spacelift_context.seed_chatty,
    spacelift_policy_attachment.seed_plan,
    spacelift_policy_attachment.seed_approval,
    spacelift_stack_dependency.seed,
  ]
}

# 288 runs a day each while the local install is up, enough to page a
# stack's run history within a few hours.
resource "spacelift_scheduled_run" "seed_busy" {
  for_each = { for name, s in local.seed_stacks : name => s if s.role == "busy" }

  stack_id = spacelift_stack.seed[each.key].id
  name     = "seed-busy"
  every    = ["*/5 * * * *"]
}

# Long logs without a provisioner: an after_plan hook on every seed-chatty
# stack, attached by label like shared-hooks-context.
resource "spacelift_context" "seed_chatty" {
  count = local.seed_enabled ? 1 : 0

  name        = "seed-chatty-logs"
  description = "Prints 120 timestamped lines after each plan, for log streaming and scrolling"
  space_id    = spacelift_space.seed[0].id
  labels      = ["seed", "autoattach:seed-chatty"]

  after_plan = ["for i in $(seq 1 120); do echo \"[seed-chatty] line $i of 120 at $(date -u +%T)\"; sleep 0.5; done"]
}

resource "spacelift_policy_attachment" "seed_approval" {
  for_each = local.seed_needs_approval

  policy_id = spacelift_policy.approval_production.id
  stack_id  = spacelift_stack.seed[each.key].id
}

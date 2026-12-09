# One tracked run per seeded stack whose role runs, so the Runs views and
# stack states fill in. keepers re-trigger them when seed_generation changes,
# for roles that rerun.
resource "spacelift_run" "seed" {
  for_each = { for name, s in local.seed_stacks : name => s if local.seed_roles[s.role].run }

  stack_id = spacelift_stack.seed[each.key].id

  keepers = {
    generation = local.seed_roles[each.value.role].rerun ? tostring(var.seed_generation) : "pinned"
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

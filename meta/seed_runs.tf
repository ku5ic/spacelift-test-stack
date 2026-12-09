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

# Busy stacks get their run history queued up front, 55 runs each, enough to
# page past 50 rows. The schedule below never creates runs on the local
# install (no run there has ever come from a schedule), so it can't be the
# source of volume.
resource "spacelift_run" "seed_history" {
  for_each = {
    for pair in setproduct([for name, s in local.seed_stacks : name if s.role == "busy"], range(55)) :
    "${pair[0]}/${pair[1]}" => pair[0]
  }

  stack_id = spacelift_stack.seed[each.value].id

  keepers = {
    generation = tostring(var.seed_generation)
  }

  # Same reason as spacelift_run.seed: queue only after the stack's config.
  depends_on = [spacelift_run.seed]
}

# Fills the stack's Scheduling tab. On an install whose scheduler works it
# also adds 288 runs a day.
resource "spacelift_scheduled_run" "seed_busy" {
  for_each = { for name, s in local.seed_stacks : name => s if s.role == "busy" }

  stack_id = spacelift_stack.seed[each.key].id
  name     = "seed-busy"
  every    = ["*/5 * * * *"]
}

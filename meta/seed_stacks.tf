resource "spacelift_stack" "seed" {
  for_each = local.seed_stacks

  name         = each.key
  description  = each.value.index % 3 == 0 ? null : "${each.value.service} for ${each.value.space.team} in ${each.value.space.env}"
  repository   = var.vcs_repository
  branch       = var.vcs_branch
  project_root = local.seed_roles[each.value.role].root
  space_id     = spacelift_space.seed_env[each.value.space.key].id
  autodeploy   = local.seed_roles[each.value.role].autodeploy

  # The push opt-out keeps runs to seed_generation bumps and schedules.
  labels = concat(
    [
      "seed",
      "team:${each.value.space.team}",
      "env:${each.value.space.env}",
      "role:${each.value.role}",
      each.value.service,
      "feature:disable_default_push_policy_behavior",
    ],
    contains(local.seed_chatty, each.key) ? ["seed-chatty"] : [],
  )

  terraform_version       = each.value.opentofu ? null : "1.5.7"
  terraform_workflow_tool = each.value.opentofu ? null : "TERRAFORM_FOSS"

  dynamic "opentofu" {
    for_each = each.value.opentofu ? [1] : []

    content {
      version = "1.8.2"
    }
  }
}

resource "spacelift_environment_variable" "seed_item_count" {
  for_each = local.seed_large_stacks

  stack_id   = spacelift_stack.seed[each.key].id
  name       = "TF_VAR_item_count"
  value      = tostring(local.seed_large_item_count)
  write_only = false
}

resource "spacelift_stack_dependency" "seed" {
  for_each = local.seed_dependencies

  stack_id            = spacelift_stack.seed[each.key].id
  depends_on_stack_id = spacelift_stack.seed[each.value].id
}

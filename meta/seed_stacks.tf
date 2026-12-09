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
  # 1 in 8 finished stacks also streams long logs through seed-chatty-logs.
  labels = concat(
    local.seed_team_labels[each.value.space.team],
    [
      "env:${each.value.space.env}",
      "role:${each.value.role}",
      each.value.service,
      "feature:disable_default_push_policy_behavior",
    ],
    each.value.role == "finished" && each.value.bucket == 13 ? ["seed-chatty"] : [],
  )

  terraform_version       = each.value.opentofu ? null : local.seed_terraform_version
  terraform_workflow_tool = each.value.opentofu ? null : "TERRAFORM_FOSS"

  dynamic "opentofu" {
    for_each = each.value.opentofu ? [1] : []

    content {
      version = "1.8.2"
    }
  }
}

# 1 in 8 finished stacks gets enough resources to page the Resources view
# and a run's Changes tab.
resource "spacelift_environment_variable" "seed_item_count" {
  for_each = { for name, s in local.seed_stacks : name => s if s.role == "finished" && s.bucket == 7 }

  stack_id   = spacelift_stack.seed[each.key].id
  name       = "TF_VAR_item_count"
  value      = "250"
  write_only = false
}

resource "spacelift_stack_dependency" "seed" {
  for_each = local.seed_dependencies

  stack_id            = spacelift_stack.seed[each.key].id
  depends_on_stack_id = spacelift_stack.seed[each.value].id
}

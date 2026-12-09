resource "spacelift_context" "seed" {
  for_each = local.seed_contexts

  name        = each.key
  description = "Shared settings for ${each.value.team}"
  space_id    = spacelift_space.seed_team[each.value.team].id
  labels      = local.seed_team_labels[each.value.team]
}

resource "spacelift_environment_variable" "seed_context" {
  for_each = local.seed_contexts

  context_id = spacelift_context.seed[each.key].id
  name       = "SEED_CONTEXT"
  value      = each.key
  write_only = false
}

# Every 5th context also gets a write-only variable, so both kinds render
# without spending a mutation per context.
resource "spacelift_environment_variable" "seed_context_token" {
  for_each = { for name, c in local.seed_contexts : name => c if c.index % 5 == 0 }

  context_id = spacelift_context.seed[each.key].id
  name       = "SEED_TOKEN"
  value      = "SEED_PLACEHOLDER"
  write_only = true
}

resource "spacelift_context_attachment" "seed" {
  for_each = local.seed_context_attachments

  context_id = spacelift_context.seed[each.value].id
  stack_id   = spacelift_stack.seed[each.key].id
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

resource "spacelift_policy" "seed" {
  for_each = local.seed_policies

  name     = each.key
  type     = each.value.kind.type
  body     = file("${path.module}/policies/${each.value.kind.file}")
  space_id = spacelift_space.seed_team[each.value.team].id
  labels   = concat(local.seed_team_labels[each.value.team], [lower(each.value.kind.type)])
}

resource "spacelift_policy_attachment" "seed_plan" {
  for_each = local.seed_policy_attachments

  policy_id = spacelift_policy.seed[each.value].id
  stack_id  = spacelift_stack.seed[each.key].id
}

# Half the unconfirmed stacks also need an approval before they apply.
resource "spacelift_policy_attachment" "seed_approval" {
  for_each = { for name, s in local.seed_stacks : name => s if s.role == "unconfirmed" && s.bucket == 18 }

  policy_id = spacelift_policy.approval_production.id
  stack_id  = spacelift_stack.seed[each.key].id
}

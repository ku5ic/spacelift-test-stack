resource "spacelift_context" "seed" {
  for_each = local.seed_contexts

  name        = each.key
  description = "Shared settings for ${each.value}"
  space_id    = spacelift_space.seed_team[each.value].id
  labels      = ["seed", "team:${each.value}"]
}

# One plain and one write-only variable per context, so both render.
resource "spacelift_environment_variable" "seed_context" {
  for_each = merge([
    for name in keys(local.seed_contexts) : {
      "${name}/SEED_CONTEXT" = { context = name, name = "SEED_CONTEXT", value = name, write_only = false }
      "${name}/SEED_TOKEN"   = { context = name, name = "SEED_TOKEN", value = "SEED_PLACEHOLDER", write_only = true }
    }
  ]...)

  context_id = spacelift_context.seed[each.value.context].id
  name       = each.value.name
  value      = each.value.value
  write_only = each.value.write_only
}

resource "spacelift_context_attachment" "seed" {
  for_each = local.seed_context_attachments

  context_id = spacelift_context.seed[each.value].id
  stack_id   = spacelift_stack.seed[each.key].id
}

resource "spacelift_policy" "seed" {
  for_each = local.seed_policies

  name     = each.key
  type     = each.value.kind.type
  body     = file("${path.module}/policies/${each.value.kind.file}")
  space_id = spacelift_space.seed_team[each.value.team].id
  labels   = ["seed", "team:${each.value.team}", lower(each.value.kind.type)]
}

resource "spacelift_policy_attachment" "seed_plan" {
  for_each = local.seed_policy_attachments

  policy_id = spacelift_policy.seed[each.value].id
  stack_id  = spacelift_stack.seed[each.key].id
}

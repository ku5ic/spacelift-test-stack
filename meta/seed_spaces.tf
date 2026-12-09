# test-stack > seed > team-NN > team-NN-{dev,staging,prod,sandbox}

resource "spacelift_space" "seed" {
  count = local.seed_enabled ? 1 : 0

  name             = "seed"
  parent_space_id  = spacelift_space.test_stack.id
  description      = "Generated volume for list and paging screens; sized by seed_scale"
  inherit_entities = true
  labels           = ["seed"]
}

resource "spacelift_space" "seed_team" {
  for_each = toset(local.seed_teams)

  name             = each.key
  parent_space_id  = spacelift_space.seed[0].id
  inherit_entities = true
  labels           = local.seed_team_labels[each.key]
}

resource "spacelift_space" "seed_env" {
  for_each = { for s in local.seed_env_spaces : s.key => s }

  name             = each.key
  parent_space_id  = spacelift_space.seed_team[each.value.team].id
  description      = "${each.value.env} for ${each.value.team}"
  inherit_entities = true
  labels           = concat(local.seed_team_labels[each.value.team], ["env:${each.value.env}"])
}

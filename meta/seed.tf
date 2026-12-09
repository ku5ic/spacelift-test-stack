# Seed layer: generated volume on top of the hand-written showcase, so every
# list screen pages and bulk actions have targets. Sized by var.seed_scale.
# Names derive from the index alone, so moving small -> page only adds.

locals {
  seed_sizes = {
    none    = { teams = 0, stacks = 0, contexts = 0, policies = 0, modules = 0, catalog = 0 }
    small   = { teams = 4, stacks = 120, contexts = 60, policies = 60, modules = 60, catalog = 60 }
    page    = { teams = 4, stacks = 250, contexts = 120, policies = 120, modules = 120, catalog = 120 }
    preprod = { teams = 14, stacks = 600, contexts = 120, policies = 130, modules = 150, catalog = 120 }
  }
  seed         = local.seed_sizes[var.seed_scale]
  seed_enabled = local.seed.teams > 0

  seed_envs     = ["dev", "staging", "prod", "sandbox"]
  seed_services = ["api", "web", "worker", "db", "cache", "queue", "auth", "billing", "search", "dns"]

  seed_teams = [for t in range(local.seed.teams) : format("team-%02d", t + 1)]
  seed_env_spaces = flatten([
    for team in local.seed_teams : [for env in local.seed_envs : { key = "${team}-${env}", team = team, env = env }]
  ])

  # Share of stacks per role, by index modulo 20: 7 never run, 8 finish,
  # 3 fail, 2 wait for confirmation. The first 5 are busy instead.
  seed_role_by_bucket = concat(
    [for _ in range(7) : "never"],
    [for _ in range(8) : "finished"],
    [for _ in range(3) : "failed"],
    [for _ in range(2) : "unconfirmed"],
  )
  seed_busy_count = 5

  seed_roles = {
    never       = { root = "workloads/synthetic/ok", autodeploy = true }
    finished    = { root = "workloads/synthetic/ok", autodeploy = true }
    busy        = { root = "workloads/synthetic/ok", autodeploy = true }
    failed      = { root = "workloads/synthetic/fail", autodeploy = true }
    unconfirmed = { root = "workloads/synthetic/drift", autodeploy = false }
  }

  seed_stacks = {
    for i in range(local.seed.stacks) :
    format("%s-%s-%03d", local.seed_env_spaces[i % length(local.seed_env_spaces)].key, local.seed_services[i % length(local.seed_services)], i) => {
      index   = i
      space   = local.seed_env_spaces[i % length(local.seed_env_spaces)]
      service = local.seed_services[i % length(local.seed_services)]
      role    = i < local.seed_busy_count ? "busy" : local.seed_role_by_bucket[i % length(local.seed_role_by_bucket)]
      # Preprod runs a little more OpenTofu than Terraform.
      opentofu = i % 9 < 5
    }
  }
}

locals {
  # Every 10th stack that runs the ok root gets enough resources to page the
  # Resources view and a run's Changes tab.
  seed_large_stacks = toset([
    for name, s in local.seed_stacks : name
    if local.seed_roles[s.role].root == "workloads/synthetic/ok" && s.index % 10 == 7
  ])
  seed_large_item_count = 250

  # Chains of 4 among the first 20 finished stacks, so a tracked run on a
  # chain's head fans out through its dependents.
  seed_chain_length = 4
  seed_finished     = [for name, s in local.seed_stacks : name if s.role == "finished"]
  seed_chained      = slice(local.seed_finished, 0, min(20, length(local.seed_finished)))
  seed_dependencies = {
    for j, name in local.seed_chained : name => local.seed_chained[j - 1]
    if j % local.seed_chain_length != 0
  }
}

locals {
  # Busy stacks plus every 10th finished one stream long logs on each run.
  seed_chatty = toset([
    for name, s in local.seed_stacks : name
    if s.role == "busy" || (s.role == "finished" && s.index % 10 == 3)
  ])

  # Half the unconfirmed stacks also need an approval before they apply.
  seed_needs_approval = toset([
    for name, s in local.seed_stacks : name
    if s.role == "unconfirmed" && s.index % 2 == 0
  ])
}

locals {
  # Bodies reuse the showcase Rego. LOGIN and ACCESS are left out: both act
  # account-wide, and a seeded LOGIN policy can lock members out.
  seed_policy_kinds = [
    { type = "PLAN", file = "plan-required-tags.rego" },
    { type = "APPROVAL", file = "approval-production.rego" },
    { type = "PLAN", file = "plan-protect-destroy.rego" },
    { type = "TRIGGER", file = "trigger-on-foundation-success.rego" },
    { type = "GIT_PUSH", file = "git-push-project-scoped.rego" },
    { type = "APPROVAL", file = "task-restrict.rego" },
    { type = "NOTIFICATION", file = "notification-failures-only.rego" },
  ]

  # Contexts and policies live in team spaces, so a team's stacks inherit them.
  seed_contexts = {
    for c in range(local.seed.contexts) :
    format("%s-config-%03d", local.seed_teams[c % local.seed.teams], c) => local.seed_teams[c % local.seed.teams]
  }
  seed_policies = {
    for p in range(local.seed.policies) :
    format("%s-%s-%03d", local.seed_teams[p % local.seed.teams], lower(local.seed_policy_kinds[floor(p / local.seed.teams) % length(local.seed_policy_kinds)].type), p) => {
      team = local.seed_teams[p % local.seed.teams]
      kind = local.seed_policy_kinds[floor(p / local.seed.teams) % length(local.seed_policy_kinds)]
    }
  }

  seed_contexts_by_team      = { for team in local.seed_teams : team => [for name, t in local.seed_contexts : name if t == team] }
  seed_plan_policies_by_team = { for team in local.seed_teams : team => [for name, p in local.seed_policies : name if p.team == team && p.kind.type == "PLAN"] }

  # Every other stack gets one of its team's contexts, every 4th one of its
  # team's PLAN policies. Approval, trigger and push policies stay unattached:
  # they would change how the seeded runs behave.
  seed_context_attachments = {
    for name, s in local.seed_stacks : name => local.seed_contexts_by_team[s.space.team][s.index % length(local.seed_contexts_by_team[s.space.team])]
    if s.index % 2 == 0 && length(local.seed_contexts_by_team[s.space.team]) > 0
  }
  seed_policy_attachments = {
    for name, s in local.seed_stacks : name => local.seed_plan_policies_by_team[s.space.team][s.index % length(local.seed_plan_policies_by_team[s.space.team])]
    if s.index % 4 == 0 && length(local.seed_plan_policies_by_team[s.space.team]) > 0
  }
}

locals {
  # Blueprints, templates, worker pools and named webhooks all come in
  # local.seed.catalog, spread across team spaces like the contexts.
  seed_catalog = {
    for i in range(local.seed.catalog) :
    format("%s-%s-%03d", local.seed_teams[i % local.seed.teams], local.seed_services[i % length(local.seed_services)], i) => {
      index = i
      team  = local.seed_teams[i % local.seed.teams]
    }
  }
  seed_modules = {
    for i in range(local.seed.modules) :
    format("seed-%s-%03d", local.seed_services[i % length(local.seed_services)], i) => local.seed_teams[i % local.seed.teams]
  }

  # The first module gets a version history for its Versions tab.
  seed_module_versions = local.seed.modules > 0 ? toset(["0.1.0", "0.2.0", "0.3.0", "1.0.0", "1.1.0"]) : toset([])

  seed_plugin_template_count = local.seed_enabled ? 12 : 0
  seed_webhook_endpoint      = var.notification_webhook_url != "" ? var.notification_webhook_url : "https://example.invalid/seed"
}

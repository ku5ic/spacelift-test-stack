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

  seed_services = ["api", "web", "worker", "db", "cache", "queue", "auth", "billing", "search", "dns"]

  seed_teams       = [for t in range(local.seed.teams) : format("team-%02d", t + 1)]
  seed_team_labels = { for team in local.seed_teams : team => ["seed", "team:${team}"] }
  seed_env_spaces = flatten([
    for team in local.seed_teams : [
      for env in ["dev", "staging", "prod", "sandbox"] : { key = "${team}-${env}", team = team, env = env }
    ]
  ])

  # Same Terraform pin as the showcase stacks, the newest the FOSS workflow runs.
  seed_terraform_version = "1.5.7"
  seed_vcs               = { provider = var.vcs_provider, repository = var.vcs_repository, branch = var.vcs_branch }

  # What each role does. A role's share comes from seed_role_by_bucket.
  seed_roles = {
    never    = { root = "workloads/synthetic/ok", autodeploy = true, run = false, rerun = false }
    finished = { root = "workloads/synthetic/ok", autodeploy = true, run = true, rerun = true }
    busy     = { root = "workloads/synthetic/ok", autodeploy = true, run = true, rerun = true }
    failed   = { root = "workloads/synthetic/fail", autodeploy = true, run = true, rerun = true }
    # A rerun would queue behind the UNCONFIRMED run and never start.
    unconfirmed = { root = "workloads/synthetic/drift", autodeploy = false, run = true, rerun = false }
  }

  # Index modulo 20 picks the role. 7 never run, 8 finish, 3 fail, 2 wait
  # for confirmation, and the first 5 stacks are busy instead.
  seed_role_by_bucket = concat(
    [for _ in range(7) : "never"],
    [for _ in range(8) : "finished"],
    [for _ in range(3) : "failed"],
    [for _ in range(2) : "unconfirmed"],
  )

  # In index order. Map iteration is by key, so anything that needs "the
  # first N" reads this list, not local.seed_stacks.
  seed_stack_list = [
    for i in range(local.seed.stacks) : {
      index   = i
      bucket  = i % length(local.seed_role_by_bucket)
      space   = local.seed_env_spaces[i % length(local.seed_env_spaces)]
      service = local.seed_services[i % length(local.seed_services)]
      role    = i < 5 ? "busy" : local.seed_role_by_bucket[i % length(local.seed_role_by_bucket)]
      # Preprod runs a little more OpenTofu than Terraform.
      opentofu = i % 9 < 5
    }
  ]
  seed_stack_names = [for s in local.seed_stack_list : format("%s-%s-%03d", s.space.key, s.service, s.index)]
  seed_stacks      = zipmap(local.seed_stack_names, local.seed_stack_list)

  # Chains of 4 among the 20 lowest-index finished stacks, so a tracked run on
  # a chain's head fans out, and scaling up leaves the chains alone.
  seed_finished = [for i, s in local.seed_stack_list : local.seed_stack_names[i] if s.role == "finished"]
  seed_chained  = slice(local.seed_finished, 0, min(20, length(local.seed_finished)))
  seed_dependencies = {
    for j, name in local.seed_chained : name => local.seed_chained[j - 1]
    if j % 4 != 0
  }
}

locals {
  # Contexts, policies, modules and the catalog spread round-robin over the
  # team spaces, so a team's stacks inherit its share.
  seed_spread = {
    for kind in ["contexts", "policies", "modules", "catalog"] : kind => [
      for i in range(local.seed[kind]) : {
        index   = i
        team    = local.seed_teams[i % local.seed.teams]
        service = local.seed_services[i % length(local.seed_services)]
      }
    ]
  }

  # Bodies reuse the showcase Rego. LOGIN, ACCESS and NOTIFICATION stay out,
  # since they apply without an attachment to every run or login in scope,
  # and a seeded LOGIN policy can lock members out.
  seed_policy_kinds = [
    { type = "PLAN", file = "plan-required-tags.rego" },
    { type = "APPROVAL", file = "approval-production.rego" },
    { type = "PLAN", file = "plan-protect-destroy.rego" },
    { type = "TRIGGER", file = "trigger-on-foundation-success.rego" },
    { type = "GIT_PUSH", file = "git-push-project-scoped.rego" },
    { type = "APPROVAL", file = "task-restrict.rego" },
  ]
  seed_policy_list = [
    for p in local.seed_spread.policies :
    merge(p, { kind = local.seed_policy_kinds[floor(p.index / local.seed.teams) % length(local.seed_policy_kinds)] })
  ]

  seed_contexts = { for c in local.seed_spread.contexts : format("%s-config-%03d", c.team, c.index) => c }
  seed_policies = { for p in local.seed_policy_list : format("%s-%s-%03d", p.team, lower(p.kind.type), p.index) => p }
  seed_modules  = { for m in local.seed_spread.modules : format("seed-%s-%03d", m.service, m.index) => m }
  seed_catalog  = { for c in local.seed_spread.catalog : format("%s-%s-%03d", c.team, c.service, c.index) => c }

  seed_contexts_by_team      = { for team in local.seed_teams : team => [for name, c in local.seed_contexts : name if c.team == team] }
  seed_plan_policies_by_team = { for team in local.seed_teams : team => [for name, p in local.seed_policies : name if p.team == team && p.kind.type == "PLAN"] }

  # Every other stack gets one of its team's contexts, every 4th one of its
  # team's PLAN policies. Approval, trigger and push policies stay unattached,
  # since they would change how the seeded runs behave.
  seed_context_attachments = {
    for name, s in local.seed_stacks : name => local.seed_contexts_by_team[s.space.team][s.index % length(local.seed_contexts_by_team[s.space.team])]
    if s.index % 2 == 0
  }
  seed_policy_attachments = {
    for name, s in local.seed_stacks : name => local.seed_plan_policies_by_team[s.space.team][s.index % length(local.seed_plan_policies_by_team[s.space.team])]
    if s.index % 4 == 0
  }

  # Seed webhooks point at notification_webhook_url when it's set. Otherwise
  # they sit disabled on a placeholder, because the provider needs an endpoint.
  seed_webhook = var.notification_webhook_url != "" ? { endpoint = var.notification_webhook_url, enabled = true } : { endpoint = "https://example.invalid/seed", enabled = false }
}

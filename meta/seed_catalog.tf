resource "spacelift_module" "seed" {
  for_each = local.seed_modules

  name               = each.key
  repository         = var.vcs_repository
  branch             = var.vcs_branch
  project_root       = "modules/synthetic"
  terraform_provider = "random"
  space_id           = spacelift_space.seed_team[each.value.team].id
  description        = "Seed module for ${each.value.team}"
  labels             = local.seed_team_labels[each.value.team]
  workflow_tool      = "TERRAFORM_FOSS"
}

# The first module gets a version history for its Versions tab.
resource "spacelift_version" "seed" {
  for_each = local.seed.modules > 0 ? toset(["0.1.0", "0.2.0", "0.3.0", "1.0.0", "1.1.0"]) : toset([])

  module_id      = spacelift_module.seed[keys(local.seed_modules)[0]].id
  version_number = each.key
}

# Even-indexed blueprints publish, odd ones stay DRAFT, so both states list.
resource "spacelift_blueprint" "seed" {
  for_each = local.seed_catalog

  name   = each.key
  space  = spacelift_space.seed_team[each.value.team].id
  state  = each.value.index % 2 == 0 ? "PUBLISHED" : "DRAFT"
  labels = local.seed_team_labels[each.value.team]

  template = templatefile("${path.module}/blueprints/seed-stack.yaml.tftpl", {
    blueprint_name    = each.key
    default_name      = "${each.key}-stack"
    space_id          = spacelift_space.seed_env["${each.value.team}-dev"].id
    vcs               = local.seed_vcs
    terraform_version = local.seed_terraform_version
  })
}

resource "spacelift_template" "seed" {
  for_each = local.seed_catalog

  name   = each.key
  space  = spacelift_space.seed_team[each.value.team].id
  labels = local.seed_team_labels[each.value.team]
}

# Body shape from the provider's spacelift_template_deployment example.
resource "spacelift_template_version" "seed" {
  for_each = local.seed_catalog

  template_id    = spacelift_template.seed[each.key].id
  version_number = "1.0.0"
  state          = "PUBLISHED"
  template = templatefile("${path.module}/templates/seed-template.yaml.tftpl", {
    stack_prefix      = each.key
    vcs               = local.seed_vcs
    terraform_version = local.seed_terraform_version
  })
}

# Empty pools: they list and show their settings, and no launcher joins them.
resource "spacelift_worker_pool" "seed" {
  for_each = local.seed_catalog

  name        = each.key
  description = "Seed worker pool for ${each.value.team}; no workers"
  space_id    = spacelift_space.seed_team[each.value.team].id
  labels      = local.seed_team_labels[each.value.team]
}

resource "spacelift_named_webhook" "seed" {
  for_each = local.seed_catalog

  name     = each.key
  endpoint = local.seed_webhook.endpoint
  enabled  = local.seed_webhook.enabled
  space_id = spacelift_space.seed_team[each.value.team].id
  labels   = local.seed_team_labels[each.value.team]
}

resource "spacelift_plugin_template" "seed" {
  for_each = toset([for i in range(local.seed_enabled ? 12 : 0) : format("seed-plugin-%02d", i + 1)])

  name        = each.key
  description = "Seed plugin template"
  labels      = ["seed"]
  manifest    = templatefile("${path.module}/plugins/seed-plugin.yaml.tftpl", { name = each.key })
}

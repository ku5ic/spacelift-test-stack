# Plans meta/ against a mocked Spacelift provider, so the seed layer's
# shape is checked with no credentials: `tofu -chdir=meta test`.
# Mocked ids are identical across instances, so checks that need to know
# which entity an attachment points at read the locals instead.

mock_provider "spacelift" {}

variables {
  vcs_repository   = "spacelift-test-stack"
  aws_iam_role_arn = "arn:aws:iam::123456789012:role/seed-test"
}

run "small_is_the_default" {
  command = plan

  assert {
    condition     = length(spacelift_space.seed) + length(spacelift_space.seed_team) + length(spacelift_space.seed_env) == 21
    error_message = "small should plan 21 seed spaces: 1 root, 4 teams, 16 envs."
  }

  assert {
    condition     = length(spacelift_stack.seed) == 120
    error_message = "small should plan 120 seed stacks."
  }

  assert {
    condition = alltrue([
      for n in [
        length(spacelift_context.seed),
        length(spacelift_policy.seed),
        length(spacelift_module.seed),
        length(spacelift_blueprint.seed),
        length(spacelift_template.seed),
        length(spacelift_worker_pool.seed),
        length(spacelift_named_webhook.seed),
      ] : n == 60
    ])
    error_message = "small should plan 60 each of contexts, policies, modules, blueprints, templates, worker pools and named webhooks."
  }

  assert {
    condition = alltrue([
      for labels in concat(
        [for s in spacelift_stack.seed : s.labels],
        [for c in spacelift_context.seed : c.labels],
        [for p in spacelift_policy.seed : p.labels],
        [for m in spacelift_module.seed : m.labels],
        [for b in spacelift_blueprint.seed : b.labels],
        [for t in spacelift_template.seed : t.labels],
        [for w in spacelift_worker_pool.seed : w.labels],
        [for w in spacelift_named_webhook.seed : w.labels],
      ) : contains(labels, "seed") && !contains(labels, "test-stack") && length([for l in labels : l if startswith(l, "autoattach:")]) == 0
    ])
    error_message = "Seed entities carry the seed label and never test-stack or autoattach: labels."
  }

  assert {
    condition     = alltrue([for s in spacelift_stack.seed : contains(s.labels, "feature:disable_default_push_policy_behavior")])
    error_message = "Seed stacks must opt out of push-triggered runs."
  }

  assert {
    condition     = alltrue([for name in ["team-01-dev-api-000", "team-02-sandbox-dns-119"] : contains(keys(spacelift_stack.seed), name)])
    error_message = "Stack names drifted from the naming scheme the page-scale check relies on."
  }

  # Runs and schedules.
  assert {
    condition     = length(spacelift_run.seed) == length([for s in spacelift_stack.seed : s if !contains(s.labels, "role:never")])
    error_message = "Every seed stack except never-run ones should get exactly one run."
  }

  assert {
    condition     = alltrue([for name, r in spacelift_run.seed : !contains(spacelift_stack.seed[name].labels, "role:never")])
    error_message = "Never-run stacks must not get a run."
  }

  # Scheduled runs never create runs on the local install, so busy stacks
  # get their history queued directly: 55 runs each, past a 50-row page.
  assert {
    condition     = length(spacelift_run.seed_history) == 110 && length(distinct([for key in keys(spacelift_run.seed_history) : split("/", key)[0]])) == 2
    error_message = "The 2 busy stacks each get 55 queued runs."
  }

  assert {
    condition     = length(spacelift_scheduled_run.seed_busy) == 2
    error_message = "The busy stacks keep a schedule for the Scheduling tab."
  }

  # Logs and approvals.
  assert {
    condition     = contains(spacelift_context.seed_chatty[0].labels, "autoattach:seed-chatty") && length([for s in spacelift_stack.seed : s if contains(s.labels, "seed-chatty")]) > 0
    error_message = "The chatty context autoattaches to the stacks labelled seed-chatty."
  }

  assert {
    condition     = length(spacelift_policy_attachment.seed_approval) > 0 && alltrue([for name, a in spacelift_policy_attachment.seed_approval : contains(spacelift_stack.seed[name].labels, "role:unconfirmed")])
    error_message = "The approval policy attaches to part of the unconfirmed subset and nowhere else."
  }

  # Contexts and policies.
  assert {
    condition     = length(spacelift_environment_variable.seed_context) == 60 && length(spacelift_environment_variable.seed_context_token) == 12
    error_message = "Every context gets a plain variable, and every 5th a write-only one."
  }

  assert {
    condition     = alltrue([for p in spacelift_policy.seed : !contains(["LOGIN", "ACCESS", "NOTIFICATION"], p.type)])
    error_message = "Seed policies never include LOGIN, ACCESS or NOTIFICATION, which all apply without an attachment."
  }

  assert {
    condition     = length(spacelift_policy_attachment.seed_plan) > 0 && alltrue([for stack, policy in local.seed_policy_attachments : local.seed_policies[policy].kind.type == "PLAN"])
    error_message = "Only PLAN policies attach to seed stacks. Approval, trigger and push policies would change how their runs behave."
  }

  assert {
    condition     = length(spacelift_context_attachment.seed) > 0
    error_message = "Some seed stacks should have a context attached."
  }

  # Catalog.
  assert {
    condition     = length(spacelift_version.seed) > 1 && length(spacelift_plugin_template.seed) > 0
    error_message = "One seed module publishes several versions, and plugin templates exist."
  }

  # Required keys from the plugin manifest JSON schema in spacelift-io/plugins:
  # name, version, description and author at the top, and name_prefix and
  # description on each context.
  assert {
    condition = alltrue([
      for t in spacelift_plugin_template.seed : alltrue(concat(
        [for k in ["name", "version", "description", "author"] : can(yamldecode(t.manifest)[k])],
        [for c in yamldecode(t.manifest).contexts : can(c.name_prefix) && can(c.description)],
      ))
    ])
    error_message = "Seed plugin manifests must carry every key the plugin manifest schema requires."
  }

  assert {
    condition     = length(distinct([for b in spacelift_blueprint.seed : b.state])) == 2
    error_message = "Seed blueprints mix DRAFT and PUBLISHED."
  }

  assert {
    condition     = alltrue([for w in spacelift_named_webhook.seed : !w.enabled && w.endpoint == "https://example.invalid/seed"])
    error_message = "With no notification_webhook_url, seed webhooks stay disabled on a placeholder endpoint."
  }
}

run "page_only_adds_to_small" {
  command = plan

  variables {
    seed_scale = "page"
  }

  assert {
    condition     = length(spacelift_stack.seed) == 250
    error_message = "page should plan 250 seed stacks."
  }

  assert {
    condition     = alltrue([for name in ["team-01-dev-api-000", "team-02-sandbox-dns-119"] : contains(keys(spacelift_stack.seed), name)])
    error_message = "page must keep small's stack keys, or scaling up replaces stacks."
  }

  assert {
    condition     = alltrue([for name in keys(local.seed_dependencies) : local.seed_stacks[name].index < 120])
    error_message = "Dependency chains at page must use the same lowest-index stacks as small, or scaling up rebuilds them."
  }
}

run "preprod_scale" {
  command = plan

  variables {
    seed_scale = "preprod"
  }

  assert {
    condition     = length(spacelift_stack.seed) == 600
    error_message = "preprod should plan 600 seed stacks."
  }

  assert {
    condition     = length(spacelift_space.seed) + length(spacelift_space.seed_team) + length(spacelift_space.seed_env) == 71
    error_message = "preprod should plan 71 seed spaces: 1 root, 14 teams, 56 envs."
  }

  assert {
    condition     = length(spacelift_context.seed) == 120 && length(spacelift_policy.seed) == 130
    error_message = "preprod should plan 120 contexts and 130 policies."
  }
}

run "none_removes_the_seed_layer" {
  command = plan

  variables {
    seed_scale = "none"
  }

  assert {
    condition     = length(spacelift_space.seed) + length(spacelift_space.seed_team) + length(spacelift_space.seed_env) + length(spacelift_stack.seed) == 0
    error_message = "none should plan no seed spaces or stacks."
  }

  assert {
    condition     = spacelift_stack.foundation.name == "test-stack-foundation"
    error_message = "none must leave the showcase stacks in place."
  }
}

run "unknown_scale_is_rejected" {
  command = plan

  variables {
    seed_scale = "huge"
  }

  expect_failures = [var.seed_scale]
}

run "generation_bump_skips_unconfirmed_stacks" {
  command = plan

  variables {
    seed_generation = 2
  }

  assert {
    condition = alltrue(concat(
      [for name, r in spacelift_run.seed : contains(spacelift_stack.seed[name].labels, "role:unconfirmed") ? r.keepers.generation != "2" : r.keepers.generation == "2"],
      [for r in spacelift_run.seed_history : r.keepers.generation == "2"],
    ))
    error_message = "A seed_generation bump re-runs every role except unconfirmed, whose next run would queue behind its UNCONFIRMED one."
  }
}

run "catalog_with_a_webhook_url" {
  command = plan

  variables {
    notification_webhook_url = "https://webhook.example/seed-test"
  }

  assert {
    condition     = alltrue([for w in spacelift_named_webhook.seed : w.enabled && w.endpoint == "https://webhook.example/seed-test"])
    error_message = "A configured notification_webhook_url turns the seed webhooks on."
  }
}

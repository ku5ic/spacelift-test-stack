# Plans meta/ against a mocked Spacelift provider, so the seed layer's
# shape is checked with no credentials: `tofu -chdir=meta test`.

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
    condition     = alltrue([for s in spacelift_stack.seed : contains(s.labels, "seed") && !contains(s.labels, "test-stack") && length([for l in s.labels : l if startswith(l, "autoattach:")]) == 0])
    error_message = "Seed stacks carry the seed label and never test-stack or autoattach: labels."
  }

  assert {
    condition     = alltrue([for s in spacelift_stack.seed : contains(s.labels, "feature:disable_default_push_policy_behavior")])
    error_message = "Seed stacks must opt out of push-triggered runs."
  }

  assert {
    condition     = alltrue([for name in ["team-01-dev-api-000", "team-02-sandbox-dns-119"] : contains(keys(spacelift_stack.seed), name)])
    error_message = "Stack names drifted from the naming scheme the page-scale check relies on."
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

run "every_stack_with_a_run_role_gets_one_run" {
  command = plan

  assert {
    condition     = length(spacelift_run.seed) == length([for s in spacelift_stack.seed : s if !contains(s.labels, "role:never")])
    error_message = "Every seed stack except never-run ones should get exactly one run."
  }

  assert {
    condition     = alltrue([for name, r in spacelift_run.seed : !contains(spacelift_stack.seed[name].labels, "role:never")])
    error_message = "Never-run stacks must not get a run."
  }

  assert {
    condition     = length(spacelift_scheduled_run.seed_busy) == 5
    error_message = "The 5 busy stacks each get a schedule."
  }

  assert {
    condition     = alltrue([for s in spacelift_scheduled_run.seed_busy : s.every == tolist(["*/5 * * * *"])])
    error_message = "Busy stacks run every 5 minutes."
  }
}

run "generation_bump_skips_unconfirmed_stacks" {
  command = plan

  variables {
    seed_generation = 2
  }

  assert {
    condition = alltrue([
      for name, r in spacelift_run.seed :
      r.keepers.generation == (contains(spacelift_stack.seed[name].labels, "role:unconfirmed") ? "pinned" : "2")
    ])
    error_message = "A seed_generation bump re-runs every role except unconfirmed, whose next run would queue behind its UNCONFIRMED one."
  }
}

run "chatty_logs_and_approvals" {
  command = plan

  assert {
    condition     = contains(spacelift_context.seed_chatty[0].labels, "autoattach:seed-chatty")
    error_message = "The chatty context autoattaches to seed-chatty stacks."
  }

  assert {
    condition     = length([for s in spacelift_stack.seed : s if contains(s.labels, "seed-chatty")]) >= 5
    error_message = "At least the busy stacks carry the seed-chatty label."
  }

  assert {
    condition     = length(spacelift_policy_attachment.seed_approval) > 0 && alltrue([for name, a in spacelift_policy_attachment.seed_approval : contains(spacelift_stack.seed[name].labels, "role:unconfirmed")])
    error_message = "The approval policy attaches to part of the unconfirmed subset and nowhere else."
  }
}

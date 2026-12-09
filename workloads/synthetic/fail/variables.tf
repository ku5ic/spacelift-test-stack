variable "fail_plan" {
  description = "Fail every plan. On by default: seeded stacks use this root to land in FAILED with a readable error."
  type        = bool
  default     = true
}

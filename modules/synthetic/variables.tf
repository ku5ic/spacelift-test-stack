variable "prefix" {
  description = "Prefix for the generated name"
  type        = string
  default     = "seed"
}

variable "length" {
  description = "Words in the generated name"
  type        = number
  default     = 2
}

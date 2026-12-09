variable "item_count" {
  description = "Pets and passwords to create. The seed sets TF_VAR_item_count per stack, up to 250 for the Resources view."
  type        = number
  default     = 5

  validation {
    condition     = var.item_count >= 0 && floor(var.item_count) == var.item_count
    error_message = "item_count must be a whole number, 0 or more."
  }
}

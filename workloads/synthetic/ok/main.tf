locals {
  item_keys = toset([for i in range(var.item_count) : format("item-%03d", i)])
}

resource "random_pet" "item" {
  for_each = local.item_keys

  length = 3
}

resource "random_password" "item" {
  for_each = local.item_keys

  length = 24
}

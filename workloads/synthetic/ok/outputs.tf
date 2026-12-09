output "pet_names" {
  value = [for key in sort(keys(random_pet.item)) : random_pet.item[key].id]
}

output "item_count" {
  value = var.item_count
}

output "first_password" {
  value     = try(random_password.item["item-000"].result, null)
  sensitive = true
}

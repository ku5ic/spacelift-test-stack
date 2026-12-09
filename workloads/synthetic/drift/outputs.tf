output "anchor" {
  value = random_pet.anchor.id
}

output "last_plan_at" {
  value = terraform_data.heartbeat.output
}

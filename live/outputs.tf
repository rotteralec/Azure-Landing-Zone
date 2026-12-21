output "spoke_names" {
  description = "Deployed spokes."
  value       = keys(var.spokes)
}


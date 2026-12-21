variable "name" {
  description = "Base name used in resource names."
  type        = string
}

variable "resource_group_name" {
  description = "Resource group to deploy into."
  type        = string
}

variable "location" {
  description = "Azure region."
  type        = string
}

variable "hub" {
  description = "Hub address space and subnets (name => CIDR)."
  type = object({
    address_space = string
    subnets       = map(string)
  })
}

variable "spokes" {
  description = "Spoke address spaces and subnets, keyed by spoke name."
  type = map(object({
    address_space = string
    subnets       = map(string)
  }))

  validation {
    condition     = !contains(keys(var.spokes), "hub")
    error_message = "A spoke cannot be named hub."
  }
}

variable "tags" {
  description = "Tags applied to every resource."
  type        = map(string)
}


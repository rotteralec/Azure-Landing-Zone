variable "resource_group_id" {
  description = "Resource group the policies apply to."
  type        = string
}

variable "allowed_locations" {
  description = "Regions resources may be created in."
  type        = list(string)
}

variable "required_tag" {
  description = "Tag name every resource should carry."
  type        = string
}


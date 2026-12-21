variable "environment" {
  description = "Environment name."
  type        = string

  validation {
    condition     = contains(["dev", "prod"], var.environment)
    error_message = "Environment must be dev or prod."
  }
}

variable "hub" {
  description = "Hub network. Must include a private-endpoints subnet."
  type = object({
    address_space = string
    subnets       = map(string)
  })

  validation {
    condition     = contains(keys(var.hub.subnets), "private-endpoints")
    error_message = "The hub needs a subnet named private-endpoints."
  }
}

variable "spokes" {
  description = "Spoke networks, keyed by name."
  type = map(object({
    address_space = string
    subnets       = map(string)
  }))

variable "key_vault_purge_protection" {
  description = "Block permanent deletion of the vault during the soft-delete window. Cannot be turned off once enabled."
  type        = bool
  default     = true

  validation {
    condition     = var.environment != "prod" || var.key_vault_purge_protection
    error_message = "Purge protection is required in prod."
  }
}

variable "log_daily_quota_gb" {
  description = "Daily Log Analytics ingestion cap in GB, to limit cost."
  type        = number
  default     = 1
}

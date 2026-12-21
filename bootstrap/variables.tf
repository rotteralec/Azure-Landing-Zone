variable "location" {
  description = "Azure region for all resources."
  type        = string
  default     = "eastus2"
}

variable "environments" {
  description = "Environments to prepare. Add \"prod\" when you are ready for it."
  type        = set(string)
  default     = ["dev"]

  validation {
    condition     = length(setsubtract(var.environments, ["dev", "prod"])) == 0
    error_message = "Environments must be dev and/or prod."
  }
}

variable "github_subject_prefix" {
  description = "OIDC subject prefix for the repo, e.g. repo:owner@123/name@456. See the README for the lookup command."
  type        = string

  validation {
    condition     = can(regex("^repo:[^/:]+/[^/:]+$", var.github_subject_prefix))
    error_message = "Must look like repo:owner@123/name@456 (or repo:owner/name on repos using the older format)."
  }
}


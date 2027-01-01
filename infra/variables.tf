variable "project_id" { type = string }

variable "region" {
  type    = string
  default = "asia-northeast1"
}

variable "service_name" {
  type    = string
  default = "ec-cardshop"
}

variable "github_repository" {
  type        = string
  description = "owner/name of the repository allowed to deploy"
}

variable "custom_domain" {
  type        = string
  default     = ""
  description = "Leave empty to use the run.app URL"
}

variable "db_tier" {
  type        = string
  default     = "db-f1-micro"
  description = "Shared-core tiers have no SLA. Use a dedicated tier once the shop has real traffic."
}

variable "max_instances" {
  type    = number
  default = 2
}

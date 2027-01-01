terraform {
  required_version = ">= 1.8"
  required_providers {
    google = { source = "hashicorp/google", version = "~> 6.0" }
    random = { source = "hashicorp/random", version = "~> 3.6" }
  }
  # The state holds the database password. For shared use, move it to a private bucket:
  # backend "gcs" { bucket = "..." }
}

provider "google" {
  project = var.project_id
  region  = var.region
}

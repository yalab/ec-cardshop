data "google_project" "this" {}

locals {
  run_host  = "${var.service_name}-${data.google_project.this.number}.${var.region}.run.app"
  app_hosts = var.custom_domain == "" ? local.run_host : "${var.custom_domain},${local.run_host}"
  # Replaced by the first deploy; Terraform ignores the image afterwards.
  placeholder_image = "us-docker.pkg.dev/cloudrun/container/hello"
  databases         = ["", "_cache", "_queue"]
}

resource "google_project_service" "apis" {
  for_each = toset([
    "run.googleapis.com", "sqladmin.googleapis.com", "secretmanager.googleapis.com",
    "artifactregistry.googleapis.com", "iam.googleapis.com", "iamcredentials.googleapis.com",
    "sts.googleapis.com", "storage.googleapis.com",
  ])
  service            = each.value
  disable_on_destroy = false
}

resource "google_artifact_registry_repository" "app" {
  repository_id = var.service_name
  location      = var.region
  format        = "DOCKER"
  depends_on    = [google_project_service.apis]
}

# --- Database ---

resource "google_sql_database_instance" "db" {
  name                = "${var.service_name}-db"
  database_version    = "POSTGRES_17"
  region              = var.region
  deletion_protection = true

  settings {
    tier    = var.db_tier
    edition = "ENTERPRISE"

    # Solid Queue runs several processes per instance; the micro tier default is too low.
    database_flags {
      name  = "max_connections"
      value = "100"
    }

    backup_configuration {
      enabled                        = true
      point_in_time_recovery_enabled = true
      start_time                     = "18:00" # 03:00 JST
    }

    # Reachable only through the Cloud SQL connector: no authorized networks are listed.
    ip_configuration {
      ipv4_enabled = true
    }
  }

  depends_on = [google_project_service.apis]
}

resource "google_sql_database" "app" {
  for_each = toset(local.databases)
  name     = "ec_cardshop_production${each.value}"
  instance = google_sql_database_instance.db.name
}

resource "random_password" "db" {
  length  = 32
  special = false
}

resource "google_sql_user" "app" {
  name     = "ec_cardshop"
  instance = google_sql_database_instance.db.name
  password = random_password.db.result
}

# --- Secrets ---

resource "google_secret_manager_secret" "db_password" {
  secret_id = "${var.service_name}-db-password"
  replication {
    auto {}
  }
  depends_on = [google_project_service.apis]
}

resource "google_secret_manager_secret_version" "db_password" {
  secret      = google_secret_manager_secret.db_password.id
  secret_data = random_password.db.result
}

# The value is added by hand so that it never enters the Terraform state.
resource "google_secret_manager_secret" "master_key" {
  secret_id = "${var.service_name}-rails-master-key"
  replication {
    auto {}
  }
  depends_on = [google_project_service.apis]
}

# --- Card images ---

resource "google_storage_bucket" "uploads" {
  name                        = "${var.project_id}-${var.service_name}-uploads"
  location                    = var.region
  uniform_bucket_level_access = true
  public_access_prevention    = "enforced" # images are served through the app
  versioning {
    enabled = true
  }
  depends_on = [google_project_service.apis]
}

# --- Runtime identity ---

resource "google_service_account" "runtime" {
  account_id = "${var.service_name}-run"
  depends_on = [google_project_service.apis]
}

resource "google_project_iam_member" "runtime_sql" {
  project = var.project_id
  role    = "roles/cloudsql.client"
  member  = google_service_account.runtime.member
}

resource "google_secret_manager_secret_iam_member" "runtime" {
  for_each  = { db = google_secret_manager_secret.db_password.id, master = google_secret_manager_secret.master_key.id }
  secret_id = each.value
  role      = "roles/secretmanager.secretAccessor"
  member    = google_service_account.runtime.member
}

resource "google_storage_bucket_iam_member" "runtime" {
  bucket = google_storage_bucket.uploads.name
  role   = "roles/storage.objectAdmin"
  member = google_service_account.runtime.member
}

locals {
  env = {
    APP_HOSTS            = local.app_hosts
    DB_HOST              = "/cloudsql/${google_sql_database_instance.db.connection_name}"
    DB_USER              = google_sql_user.app.name
    DB_POOL              = "10"
    GCS_BUCKET           = google_storage_bucket.uploads.name
    GOOGLE_CLOUD_PROJECT = var.project_id
  }
  secret_env = {
    DB_PASSWORD      = google_secret_manager_secret.db_password.secret_id
    RAILS_MASTER_KEY = google_secret_manager_secret.master_key.secret_id
  }
}

resource "google_cloud_run_v2_service" "app" {
  name     = var.service_name
  location = var.region
  ingress  = "INGRESS_TRAFFIC_ALL"

  template {
    service_account = google_service_account.runtime.email

    # Solid Queue runs inside Puma, so one instance stays up with CPU always allocated.
    scaling {
      min_instance_count = 1
      max_instance_count = var.max_instances
    }

    containers {
      image = local.placeholder_image

      resources {
        limits   = { cpu = "1", memory = "1Gi" }
        cpu_idle = false
      }

      dynamic "env" {
        for_each = merge(local.env, { SOLID_QUEUE_IN_PUMA = "true" })
        content {
          name  = env.key
          value = env.value
        }
      }

      dynamic "env" {
        for_each = local.secret_env
        content {
          name = env.key
          value_source {
            secret_key_ref {
              secret  = env.value
              version = "latest"
            }
          }
        }
      }

      volume_mounts {
        name       = "cloudsql"
        mount_path = "/cloudsql"
      }
    }

    volumes {
      name = "cloudsql"
      cloud_sql_instance {
        instances = [google_sql_database_instance.db.connection_name]
      }
    }
  }

  lifecycle {
    ignore_changes = [template[0].containers[0].image, client, client_version]
  }

  depends_on = [google_secret_manager_secret_iam_member.runtime, google_secret_manager_secret_version.db_password, google_sql_database.app]
}

# The shop is public. Admin pages are protected by the application.
resource "google_cloud_run_v2_service_iam_member" "public" {
  name     = google_cloud_run_v2_service.app.name
  location = var.region
  role     = "roles/run.invoker"
  member   = "allUsers"
}

# Runs migrations during a deploy, and one-off tasks such as admin:create.
resource "google_cloud_run_v2_job" "migrate" {
  name     = "${var.service_name}-migrate"
  location = var.region

  template {
    template {
      service_account = google_service_account.runtime.email
      max_retries     = 0

      containers {
        image   = local.placeholder_image
        command = ["./bin/rails"]
        args    = ["db:prepare"]

        resources {
          limits = { cpu = "1", memory = "1Gi" }
        }

        dynamic "env" {
          for_each = local.env
          content {
            name  = env.key
            value = env.value
          }
        }

        dynamic "env" {
          for_each = local.secret_env
          content {
            name = env.key
            value_source {
              secret_key_ref {
                secret  = env.value
                version = "latest"
              }
            }
          }
        }

        volume_mounts {
          name       = "cloudsql"
          mount_path = "/cloudsql"
        }
      }

      volumes {
        name = "cloudsql"
        cloud_sql_instance {
          instances = [google_sql_database_instance.db.connection_name]
        }
      }
    }
  }

  lifecycle {
    ignore_changes = [template[0].template[0].containers[0].image, client, client_version]
  }

  depends_on = [google_secret_manager_secret_iam_member.runtime, google_secret_manager_secret_version.db_password, google_sql_database.app]
}

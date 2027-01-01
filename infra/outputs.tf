output "url" { value = "https://${local.run_host}" }
output "workload_identity_provider" { value = google_iam_workload_identity_pool_provider.github.name }
output "deploy_service_account" { value = google_service_account.deployer.email }
output "master_key_secret" { value = google_secret_manager_secret.master_key.secret_id }

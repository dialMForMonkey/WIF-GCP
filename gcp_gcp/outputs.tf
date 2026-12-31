output "origin_sa_email" {
  description = "Origin service account that issues the ID token."
  value       = google_service_account.origin.email
}

output "origin_sa_unique_id" {
  description = "Unique ID of the origin SA (used in the WIF provider condition)."
  value       = google_service_account.origin.unique_id
}

output "dest_sa_email" {
  description = "Destination service account impersonated via WIF."
  value       = google_service_account.dest_vm_admin.email
}

output "vm_sa_email" {
  description = "Service account attached to VMs created in the destination project."
  value       = google_service_account.vm_runner.email
}

output "wif_audience" {
  description = "WIF provider audience (must be used when generating the origin SA ID token)."
  value       = local.wif_audience
}

output "wif_principal" {
  description = "WIF principal resulting from the origin SA token."
  value       = local.wif_principal
}

output "origin_token_command" {
  description = "Command to generate the origin SA ID token on the local machine."
  value = join(" ", [
    "gcloud auth print-identity-token",
    "--impersonate-service-account=${google_service_account.origin.email}",
    "--audiences='${local.wif_audience}'",
    "> ${var.origin_token_file}",
  ])
}

output "credential_config" {
  description = "Credential config (external_account) to save as wif-dest.json and use via GOOGLE_APPLICATION_CREDENTIALS."
  value = jsonencode({
    type                              = "external_account"
    audience                          = local.wif_audience
    subject_token_type                = "urn:ietf:params:oauth:token-type:jwt"
    token_url                         = "https://sts.googleapis.com/v1/token"
    service_account_impersonation_url = "https://iamcredentials.googleapis.com/v1/projects/-/serviceAccounts/${google_service_account.dest_vm_admin.email}:generateAccessToken"
    credential_source = {
      file = var.origin_token_file
    }
  })
}

output "test_create_vm_command" {
  description = "Test command (after gcloud auth login --cred-file=wif-dest.json) that creates a VM in the destination project as the destination SA."
  value = join(" ", [
    "gcloud compute instances create wif-test-vm",
    "--project=${var.dest_project_id}",
    "--zone=${var.zone}",
    "--machine-type=e2-micro",
    "--service-account=${google_service_account.vm_runner.email}",
    "--scopes=cloud-platform",
  ])
}

locals {
  wif_audience = "//iam.googleapis.com/projects/${var.origin_project_number}/locations/global/workloadIdentityPools/${var.wif_pool_id}/providers/${var.wif_provider_id}"

  wif_principal = "principal://iam.googleapis.com/projects/${var.origin_project_number}/locations/global/workloadIdentityPools/${var.wif_pool_id}/subject/${google_service_account.origin_aws.unique_id}"
}

resource "google_iam_workload_identity_pool" "aws_dest" {
  project                   = var.origin_project_id
  workload_identity_pool_id = var.wif_pool_id
  display_name              = "WIF to AWS ${var.aws_account_id}"
  description               = "New pool for the GCP -> AWS integration (SA ${var.origin_sa_id})"

  depends_on = [google_project_service.origin]
}

resource "google_iam_workload_identity_pool_provider" "aws_dest" {
  project                            = var.origin_project_id
  workload_identity_pool_id          = google_iam_workload_identity_pool.aws_dest.workload_identity_pool_id
  workload_identity_pool_provider_id = var.wif_provider_id
  display_name                       = "OIDC Google - SA ${var.origin_sa_id}"
  description                        = "Accepts only ID tokens issued by the SA ${google_service_account.origin_aws.email}"

  oidc {
    issuer_uri        = "https://accounts.google.com"
    allowed_audiences = [local.wif_audience]
  }

  attribute_mapping = {
    "google.subject" = "assertion.sub"
  }

  # Locks the provider to accept only tokens from the new origin SA (stable unique_id).
  attribute_condition = "assertion.sub == \"${google_service_account.origin_aws.unique_id}\""

  depends_on = [google_project_service.origin]
}

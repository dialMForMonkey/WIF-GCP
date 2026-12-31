locals {
  wif_audience = "//iam.googleapis.com/projects/${var.dest_project_number}/locations/global/workloadIdentityPools/${var.wif_pool_id}/providers/${var.wif_provider_id}"

  wif_principal = "principal://iam.googleapis.com/projects/${var.dest_project_number}/locations/global/workloadIdentityPools/${var.wif_pool_id}/subject/${google_service_account.origin.unique_id}"
}

resource "google_iam_workload_identity_pool" "dest" {
  provider = google.dest

  project                   = var.dest_project_id
  workload_identity_pool_id = var.wif_pool_id
  display_name              = "WIF origin ${var.origin_project_id}"
  description               = "Pool that accepts tokens from the origin SA (${var.origin_project_id})"

  depends_on = [google_project_service.dest]
}

resource "google_iam_workload_identity_pool_provider" "gcp" {
  provider = google.dest

  project                            = var.dest_project_id
  workload_identity_pool_id          = google_iam_workload_identity_pool.dest.workload_identity_pool_id
  workload_identity_pool_provider_id = var.wif_provider_id
  display_name                       = "OIDC Google - origin SA"
  description                        = "Accepts only ID tokens issued by the SA ${google_service_account.origin.email}"

  oidc {
    issuer_uri        = "https://accounts.google.com"
    allowed_audiences = [local.wif_audience]
  }

  attribute_mapping = {
    "google.subject" = "assertion.sub"
  }

  # Locks the pool to accept only tokens from the origin SA (stable unique_id).
  attribute_condition = "assertion.sub == \"${google_service_account.origin.unique_id}\""

  depends_on = [google_project_service.dest]
}

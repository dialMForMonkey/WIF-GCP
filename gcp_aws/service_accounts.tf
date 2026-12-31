resource "google_service_account" "origin_aws" {
  project      = var.origin_project_id
  account_id   = var.origin_sa_id
  display_name = "WIF origin SA for AWS integration"

  depends_on = [google_project_service.origin]
}

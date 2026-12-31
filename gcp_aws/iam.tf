# Lets the local operator generate ID tokens for the new origin SA
# (gcloud auth print-identity-token --impersonate-service-account=...).
resource "google_service_account_iam_member" "origin_operator_token_creator" {
  service_account_id = google_service_account.origin_aws.name
  role               = "roles/iam.serviceAccountTokenCreator"
  member             = var.origin_operator
}

# ---------------------------------------------------------------------------
# Origin: lets the local operator generate ID tokens for the origin SA
# (gcloud auth print-identity-token --impersonate-service-account=...)
# ---------------------------------------------------------------------------
resource "google_service_account_iam_member" "origin_operator_token_creator" {
  provider = google.origin

  service_account_id = google_service_account.origin.name
  role               = "roles/iam.serviceAccountTokenCreator"
  member             = var.origin_operator
}

# ---------------------------------------------------------------------------
# Destination: the WIF principal of the origin SA can impersonate the destination SA
# ---------------------------------------------------------------------------
resource "google_service_account_iam_member" "wif_impersonate_dest_sa" {
  provider = google.dest

  service_account_id = google_service_account.dest_vm_admin.name
  role               = "roles/iam.workloadIdentityUser"
  member             = local.wif_principal
}

# ---------------------------------------------------------------------------
# Destination: the destination SA can manage VMs in the destination project
# ---------------------------------------------------------------------------
resource "google_project_iam_member" "dest_sa_compute_admin" {
  provider = google.dest

  project = var.dest_project_id
  role    = "roles/compute.instanceAdmin.v1"
  member  = "serviceAccount:${google_service_account.dest_vm_admin.email}"

  depends_on = [google_project_service.dest]
}

# ---------------------------------------------------------------------------
# Destination: the destination SA can attach the VM SA (vm-runner) to VMs it creates
# ---------------------------------------------------------------------------
resource "google_service_account_iam_member" "dest_sa_act_as_vm_runner" {
  provider = google.dest

  service_account_id = google_service_account.vm_runner.name
  role               = "roles/iam.serviceAccountUser"
  member             = "serviceAccount:${google_service_account.dest_vm_admin.email}"
}

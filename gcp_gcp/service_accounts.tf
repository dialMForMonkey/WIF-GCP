resource "google_service_account" "origin" {
  provider = google.origin

  project      = var.origin_project_id
  account_id   = var.origin_sa_id
  display_name = "WIF origin workload SA"

  depends_on = [google_project_service.origin]
}

resource "google_service_account" "dest_vm_admin" {
  provider = google.dest

  project      = var.dest_project_id
  account_id   = var.dest_sa_id
  display_name = "WIF destination SA (VM admin)"

  depends_on = [google_project_service.dest]
}

resource "google_service_account" "vm_runner" {
  provider = google.dest

  project      = var.dest_project_id
  account_id   = var.vm_sa_id
  display_name = "Service account attached to VMs created in destination"

  depends_on = [google_project_service.dest]
}

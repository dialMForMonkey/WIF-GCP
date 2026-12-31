locals {
  dest_apis = toset([
    "iam.googleapis.com",
    "iamcredentials.googleapis.com",
    "sts.googleapis.com",
    "compute.googleapis.com",
    "cloudresourcemanager.googleapis.com",
  ])
}

resource "google_project_service" "dest" {
  provider = google.dest
  for_each = local.dest_apis

  project            = var.dest_project_id
  service            = each.value
  disable_on_destroy = false
}

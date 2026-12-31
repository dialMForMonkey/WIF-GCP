locals {
  origin_apis = toset([
    "iam.googleapis.com",
    "iamcredentials.googleapis.com",
  ])
}

resource "google_project_service" "origin" {
  provider = google.origin
  for_each = local.origin_apis

  project            = var.origin_project_id
  service            = each.value
  disable_on_destroy = false
}

provider "google" {
  alias   = "origin"
  project = var.origin_project_id
  region  = var.region
  zone    = var.zone
}

provider "google" {
  alias   = "dest"
  project = var.dest_project_id
  region  = var.region
  zone    = var.zone
}

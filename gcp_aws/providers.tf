provider "google" {
  project = var.origin_project_id
  region  = var.region
}

provider "aws" {
  region              = var.aws_region
  allowed_account_ids = [var.aws_account_id]
}

variable "origin_project_id" {
  description = "Origin GCP project ID (where the SA that starts the WIF flow lives)."
  type        = string
  default     = "66666"
}

variable "origin_project_number" {
  description = "Origin GCP project number."
  type        = string
  default     = "66666"
}

variable "dest_project_id" {
  description = "Destination GCP project ID (where the WIF pool and the destination SA live)."
  type        = string
  default     = "66666"
}

variable "dest_project_number" {
  description = "Destination GCP project number."
  type        = string
  default     = "66666"
}

variable "region" {
  description = "Default region for the providers and resources."
  type        = string
  default     = "southamerica-east1"
}

variable "zone" {
  description = "Default zone for the providers and the test VM."
  type        = string
  default     = "southamerica-east1-a"
}

variable "wif_pool_id" {
  description = "Workload Identity Pool ID in the destination project."
  type        = string
  default     = "origin-gcp-pool"
}

variable "wif_provider_id" {
  description = "OIDC provider ID of the pool in the destination project."
  type        = string
  default     = "origin-gcp-oidc"
}

variable "origin_sa_id" {
  description = "Service account ID in the origin project."
  type        = string
  default     = "wif-origin"
}

variable "dest_sa_id" {
  description = "Destination service account ID (impersonated, with Compute permissions)."
  type        = string
  default     = "wif-dest-vm-admin"
}

variable "vm_sa_id" {
  description = "Service account ID attached to VMs created in the destination project."
  type        = string
  default     = "vm-runner"
}

variable "origin_operator" {
  description = "Identity allowed to generate ID tokens for the origin SA (e.g. user:you@domain.com)."
  type        = string
  default     = "user:66666@gmail.com"
}

variable "origin_token_file" {
  description = "Local path of the file holding the origin SA ID token (used by the credential config)."
  type        = string
  default     = "/tmp/wif-origin-token.jwt"
}

# WIF between GCP projects (origin -> destination)

Terraform implementation of Workload Identity Federation between two projects in the same organization, executed from the **local machine**.

| Role | Project | Number |
|---|---|---|
| Origin | `<ORIGIN_GCP_PROJECT>` | `<ORIGIN_PROJECT_NUMBER>` |
| Destination | `<DEST_GCP_PROJECT>` | `<DEST_PROJECT_NUMBER>` |

## Architecture

```
Local machine (gcloud)
  |  generates ID token for SA wif-origin (origin project), aud = provider
  v
WIF Pool/Provider in the destination project (issuer accounts.google.com)
  |  condition: assertion.sub == wif-origin unique_id
  v
principal://iam.googleapis.com/.../subject/<unique_id>
  |  roles/iam.workloadIdentityUser on SA wif-dest-vm-admin
  v
wif-dest-vm-admin@<DEST_GCP_PROJECT>.iam.gserviceaccount.com
  |-- roles/compute.instanceAdmin.v1 on the destination project (create VMs)
  `-- roles/iam.serviceAccountUser on SA vm-runner (attach SA to the VM)
```

No JSON key is created; only short-lived tokens are used.

## Resources created

**Origin project (`<ORIGIN_GCP_PROJECT>`)**
- APIs (if not enabled yet): `iam`, `iamcredentials`
- SA `wif-origin@<ORIGIN_GCP_PROJECT>.iam.gserviceaccount.com`
- `roles/iam.serviceAccountTokenCreator` on `wif-origin` for `user:<YOUR_EMAIL>` (allows generating the ID token locally)

**Destination project (`<DEST_GCP_PROJECT>`)**
- APIs: `iam`, `iamcredentials`, `sts`, `compute`, `cloudresourcemanager`
- WIF pool `origin-gcp-pool` + OIDC provider `origin-gcp-oidc`
- SA `wif-dest-vm-admin@<DEST_GCP_PROJECT>.iam.gserviceaccount.com`
- SA `vm-runner@<DEST_GCP_PROJECT>.iam.gserviceaccount.com`
- `roles/iam.workloadIdentityUser` for the WIF principal on `wif-dest-vm-admin`
- `roles/compute.instanceAdmin.v1` for `wif-dest-vm-admin` on the destination project
- `roles/iam.serviceAccountUser` for `wif-dest-vm-admin` on `vm-runner`

## Prerequisites

- Terraform >= 1.5
- `gcloud` authenticated as a user with IAM/service usage permissions on both projects
- Terraform Application Default Credentials pointing to that user (the Google provider uses ADC, not the gcloud CLI credentials by default):

```bash
gcloud auth application-default login
```

## Step by step

### 1. Apply Terraform

```bash
terraform init
terraform fmt
terraform validate
terraform plan
terraform apply
```

### 2. Generate the origin SA ID token (valid for ~1h)

```bash
gcloud auth print-identity-token \
  --impersonate-service-account=wif-origin@<ORIGIN_GCP_PROJECT>.iam.gserviceaccount.com \
  --audiences='//iam.googleapis.com/projects/<DEST_PROJECT_NUMBER>/locations/global/workloadIdentityPools/origin-gcp-pool/providers/origin-gcp-oidc' \
  > /tmp/wif-origin-token.jwt
```

The command is also available in the output: `terraform output -raw origin_token_command`.

### 3. Save the credential config

```bash
terraform output -raw credential_config > wif-dest.json
```

### 4. Use the destination SA locally

Via `gcloud`:

```bash
gcloud auth login --cred-file=./wif-dest.json
gcloud compute instances create wif-test-vm \
  --project=<DEST_GCP_PROJECT> \
  --zone=southamerica-east1-a \
  --machine-type=e2-micro \
  --service-account=vm-runner@<DEST_GCP_PROJECT>.iam.gserviceaccount.com \
  --scopes=cloud-platform
```

Via ADC (SDKs, Terraform, etc.):

```bash
export GOOGLE_APPLICATION_CREDENTIALS=./wif-dest.json
terraform output -raw test_create_vm_command
```

The test command is also available in the `test_create_vm_command` output.

### 5. Clean up the test VM

```bash
gcloud compute instances delete wif-test-vm \
  --project=<DEST_GCP_PROJECT> \
  --zone=southamerica-east1-a
```

## Notes

- The origin SA ID token expires in about 1 hour. If it expires, repeat step 2 (and if you are using `gcloud auth login --cred-file`, log in again).
- To create VMs in a specific subnet/Shared VPC, `roles/compute.networkUser` may be required for `wif-dest-vm-admin` on the host project or subnet.
- If you want the VM to run as `wif-dest-vm-admin` itself instead of `vm-runner`, change `vm_sa_id`/`--service-account` and grant `roles/iam.serviceAccountUser` from `wif-dest-vm-admin` to itself.
- Adjust names, region, zone and operator in `terraform.tfvars`.

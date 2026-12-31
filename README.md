# Workload Identity Federation (WIF) Study with Terraform

Study repository for **Workload Identity Federation** using Terraform, with two independent labs (each one has its own Terraform state and its own detailed README):

| Folder | Scenario | Origin | Destination |
|---|---|---|---|
| [`gcp_gcp/`](gcp_gcp/README.md) | WIF **GCP -> GCP** (same organization) | GCP project `<ORIGIN_GCP_PROJECT>` | GCP project `<DEST_GCP_PROJECT>` |
| [`gcp_aws/`](gcp_aws/README.md) | **GCP -> AWS** federation | GCP project `<ORIGIN_GCP_PROJECT>` | AWS account `<AWS_ACCOUNT_ID>` |

Both labs aim at the same thing: **an origin identity assumes a privileged identity in the destination and creates a VM (Compute Engine or EC2) without generating service account JSON keys** — using only short-lived tokens. In both cases, execution starts from a **local machine** with `gcloud`/`terraform`, with no origin VM.

---

## Repository structure

```text
.
├── README.md                  # this file (overview)
├── gcp_gcp/                   # lab 1: GCP -> GCP
│   ├── README.md              # detailed lab walkthrough
│   ├── versions.tf            # Terraform >= 1.5, google provider ~> 6.0
│   ├── providers.tf           # two google providers: origin and destination
│   ├── variables.tf           # variables for projects/IDs
│   ├── apis.tf                # enables APIs in the destination project
│   ├── origin_apis.tf         # enables APIs in the origin project
│   ├── service_accounts.tf    # wif-origin, wif-dest-vm-admin, vm-runner
│   ├── wif.tf                 # WIF pool, OIDC provider and audience
│   ├── iam.tf                 # bindings (workloadIdentityUser, compute, actAs)
│   ├── outputs.tf             # audience, credential config, commands
│   ├── terraform.tfvars       # local values (not versioned)
│   └── .gitignore
└── gcp_aws/                   # lab 2: GCP -> AWS
    ├── README.md              # detailed lab walkthrough
    ├── versions.tf            # Terraform >= 1.5, google ~> 6.0 and aws ~> 6.0 providers
    ├── providers.tf           # google (origin) + aws (destination account locked)
    ├── variables.tf           # variables for project/account/roles
    ├── apis.tf                # enables APIs in the origin project
    ├── service_accounts.tf    # wif-origin-aws
    ├── wif.tf                 # new WIF pool/provider for the AWS integration
    ├── iam.tf                 # operator tokenCreator on wif-origin-aws
    ├── aws.tf                 # roles/policies/instance profile and AMI
    ├── outputs.tf             # ARNs, audience, ~/.aws/config block, commands
    ├── scripts/
    │   └── aws-credential-process.sh  # AWS CLI credential_process
    ├── terraform.tfvars       # local values (not versioned)
    └── .gitignore
```

Each folder is a separate Terraform root module (`terraform init/plan/apply` in each one). The two labs **do not share** a service account, WIF pool, provider or state; `gcp_aws` creates its own resources with its own names (`wif-origin-aws`, `aws-dest-pool`, `aws-dest-oidc`).

> Use your own project/account values when replicating the labs. Local state and variable files must not be versioned (see each folder's `.gitignore`).

---

## Lab 1 — `gcp_gcp/` (GCP -> GCP)

### What it builds

```text
SA wif-origin (origin project)
  │  ID token with aud = provider (or federated access token via STS)
  v
WIF pool origin-gcp-pool + provider origin-gcp-oidc (destination project)
  │  condition: assertion.sub == wif-origin unique_id
  v
principal://iam.googleapis.com/projects/<DEST_PROJECT_NUMBER>/locations/global/workloadIdentityPools/origin-gcp-pool/subject/<unique_id>
  │  roles/iam.workloadIdentityUser on the destination SA
  v
wif-dest-vm-admin@<DEST_GCP_PROJECT>.iam.gserviceaccount.com
  │-- roles/compute.instanceAdmin.v1 on the destination project (create/manage VMs)
  `-- roles/iam.serviceAccountUser on vm-runner (attach the runtime SA to the VM)
```

### Resources created

- **Origin `<ORIGIN_GCP_PROJECT>`**: APIs `iam`, `iamcredentials`; SA `wif-origin`; `roles/iam.serviceAccountTokenCreator` on `wif-origin` for `user:<YOUR_EMAIL>` (so local `gcloud` can generate the ID token).
- **Destination `<DEST_GCP_PROJECT>`**: APIs `iam`, `iamcredentials`, `sts`, `compute`, `cloudresourcemanager`; WIF pool `origin-gcp-pool`; OIDC provider `origin-gcp-oidc` (issuer `https://accounts.google.com`, `allowed_audiences` = provider); SA `wif-dest-vm-admin`; SA `vm-runner`; bindings for `workloadIdentityUser`, `compute.instanceAdmin.v1` and `serviceAccountUser`.

### Local flow summary

1. `terraform apply` in `gcp_gcp/`.
2. Generate the `wif-origin` ID token with the provider audience (`terraform output -raw origin_token_command`), saved to `/tmp/wif-origin-token.jwt`.
3. Save the credential config (`terraform output -raw credential_config > wif-dest.json`).
4. `gcloud auth login --cred-file=./wif-dest.json` (or `GOOGLE_APPLICATION_CREDENTIALS=./wif-dest.json`).
5. Create the VM in the destination project (`terraform output -raw test_create_vm_command`); it runs with the `vm-runner` SA.

### Concepts practiced in this lab

- WIF pool and OIDC provider with Google issuer (`accounts.google.com`).
- `attribute_mapping` (`google.subject = assertion.sub`) and `attribute_condition` locking the pool to a single SA through its `unique_id`.
- `allowed_audiences` and ID token generation with a custom audience.
- STS token exchange + service account impersonation (`roles/iam.workloadIdentityUser`).
- `principal://iam.googleapis.com/...` identifier as an IAM policy member.
- Separation between the SA that **performs** the action (`wif-dest-vm-admin`) and the VM **runtime** SA (`vm-runner`) + `iam.serviceAccounts.actAs` (`roles/iam.serviceAccountUser`).
- `external_account` credential and short-lived ID token (~1h).

### Interaction diagram — WIF GCP -> GCP

```mermaid
sequenceDiagram
    autonumber
    actor Op as Local operator
    participant CLI as Local client<br/>(gcloud / SDK / ADC)
    participant Origin as SA wif-origin<br/>(IAM Credentials origin)
    participant STS as Google STS + WIF destination<br/>(origin-gcp-pool / origin-gcp-oidc)
    participant Dest as SA wif-dest-vm-admin<br/>(IAM Credentials destination)
    participant Compute as Compute API<br/>(destination project)
    participant VM as VM with SA vm-runner

    Op->>CLI: gcloud auth print-identity-token<br/>--impersonate-service-account=wif-origin<br/>--audiences=wif_audience
    CLI->>Origin: generateIdToken(wif-origin)
    Note over Origin: allowed by roles/iam.serviceAccountTokenCreator<br/>for the user on SA wif-origin
    Origin-->>CLI: Google ID token<br/>iss=accounts.google.com, sub=wif-origin unique_id,<br/>aud=wif_audience
    Note over CLI: token saved to /tmp/wif-origin-token.jwt and referenced<br/>by the wif-dest.json credential config
    CLI->>STS: STS token exchange (audience=wif_audience, token=ID token)
    STS->>STS: validates issuer, allowed_audiences and<br/>attribute_condition: assertion.sub == unique_id
    STS-->>CLI: federated token<br/>principal://.../subject/unique_id
    CLI->>Dest: generateAccessToken(wif-dest-vm-admin)<br/>using the federated token
    Note over Dest: allowed by roles/iam.workloadIdentityUser<br/>granted to the WIF principal on the destination SA
    Dest-->>CLI: access token for wif-dest-vm-admin
    CLI->>Compute: compute.instances.insert(serviceAccount=vm-runner)
    Note over Compute: roles/compute.instanceAdmin.v1 +<br/>roles/iam.serviceAccountUser on vm-runner
    Compute-->>VM: creates the VM with SA vm-runner attached
    Compute-->>CLI: VM created
```

Diagram notes:
- Steps **1–2**: `gcloud auth print-identity-token --impersonate-service-account=wif-origin@<ORIGIN_GCP_PROJECT>.iam.gserviceaccount.com --audiences=<provider>`; requires `roles/iam.serviceAccountTokenCreator` for the user on SA `wif-origin`. In this lab, the token is written to `/tmp/wif-origin-token.jwt`.
- Steps **3–5**: performed automatically by `google-auth-library`/`gcloud auth login --cred-file` when using the `external_account` credential config (`wif-dest.json`); STS exchanges the ID token for a federated token whose subject is `principal://.../subject/<unique_id>`.
- Steps **6–7**: destination SA impersonation, authorized by `roles/iam.workloadIdentityUser` granted to the WIF principal **on** `wif-dest-vm-admin`.
- Steps **8–9**: Compute API call with the destination SA access token; `roles/compute.instanceAdmin.v1` allows creating the VM and `roles/iam.serviceAccountUser` on `vm-runner` allows attaching the runtime SA.

### Resource creation order — Terraform (`gcp_gcp/`)

The graph below shows the dependency layers (DAG). Terraform creates **in parallel** everything in the same layer that has no dependency between resources; it only waits for the previous layer when a resource references another one (`depends_on` block or attribute referencing another resource).

```mermaid
flowchart TD
    subgraph L0["Layer 0 — APIs (parallel)"]
        A1["google_project_service.origin<br/>iam.googleapis.com"]
        A2["google_project_service.origin<br/>iamcredentials.googleapis.com"]
        A3["google_project_service.dest<br/>iam.googleapis.com"]
        A4["google_project_service.dest<br/>iamcredentials.googleapis.com"]
        A5["google_project_service.dest<br/>sts.googleapis.com"]
        A6["google_project_service.dest<br/>compute.googleapis.com"]
        A7["google_project_service.dest<br/>cloudresourcemanager.googleapis.com"]
    end

    subgraph L1["Layer 1 — Service accounts (parallel)"]
        S1["google_service_account.origin<br/>wif-origin"]
        S2["google_service_account.dest_vm_admin<br/>wif-dest-vm-admin"]
        S3["google_service_account.vm_runner<br/>vm-runner"]
    end

    subgraph L2["Layer 2 — WIF pool and IAM bindings (parallel)"]
        P1["google_iam_workload_identity_pool.dest<br/>origin-gcp-pool"]
        B1["google_service_account_iam_member<br/>origin_operator_token_creator"]
        B2["google_service_account_iam_member<br/>wif_impersonate_dest_sa"]
        B3["google_project_iam_member<br/>dest_sa_compute_admin"]
        B4["google_service_account_iam_member<br/>dest_sa_act_as_vm_runner"]
    end

    subgraph L3["Layer 3 — WIF provider"]
        W1["google_iam_workload_identity_pool_provider.gcp<br/>origin-gcp-oidc"]
    end

    subgraph L4["Layer 4 — Outputs"]
        O1["outputs.tf<br/>audience, credential_config, commands"]
    end

    A1 --> S1
    A2 --> S1
    A3 --> S2
    A3 --> S3
    A4 --> S2
    A4 --> S3
    A3 --> P1
    A4 --> P1
    A5 --> P1
    A6 --> P1
    A7 --> P1
    S1 --> B1
    S1 --> B2
    S2 --> B2
    S2 --> B3
    S2 --> B4
    S3 --> B4
    P1 --> W1
    S1 --> W1
    W1 --> O1
    B1 --> O1
    B2 --> O1
    B3 --> O1
    B4 --> O1
```

Full details in [`gcp_gcp/README.md`](gcp_gcp/README.md).

---

## Lab 2 — `gcp_aws/` (GCP -> AWS)

### What it builds

```text
SA wif-origin-aws (origin project, NEW)
  │  Google ID token (iss=https://accounts.google.com, aud=<audience>, sub=<unique_id>)
  v
aws sts assume-role-with-web-identity (native accounts.google.com federation)
  │  trust policy conditions: accounts.google.com:oaud == <audience>
  │                            accounts.google.com:sub  == <wif-origin-aws unique_id>
  v
AWS Role gcp-wif-ec2-admin (account <AWS_ACCOUNT_ID>)
  │-- EC2 policy: RunInstances/Terminate/Describe*, CreateTags
  `-- iam:PassRole only for ec2-runner
  v
EC2 created with instance profile ec2-runner (runtime role without permissions)
```

A new WIF pool/provider is also created in the origin GCP project (`aws-dest-pool` / `aws-dest-oidc`) with the same audience and condition `assertion.sub == wif-origin-aws unique_id`. **Important lesson learned:** for GCP -> AWS, AWS validates the Google ID token through the **native** `accounts.google.com` provider; therefore **no** `aws_iam_openid_connect_provider` is created for that issuer (it would shadow the native one and break validation), and the actual authorization lives in the AWS role trust policy (`accounts.google.com:oaud` = `aud` claim; `accounts.google.com:sub` = `sub` claim; `accounts.google.com:aud` maps to `azp`, do not use it for audience).

### Resources created

- **GCP origin `<ORIGIN_GCP_PROJECT>`**: APIs `iam`, `iamcredentials`; SA `wif-origin-aws`; WIF pool `aws-dest-pool` + provider `aws-dest-oidc`; `roles/iam.serviceAccountTokenCreator` on `wif-origin-aws` for `user:<YOUR_EMAIL>`.
- **AWS `<AWS_ACCOUNT_ID>`**: role `gcp-wif-ec2-admin` (Google OIDC trust + EC2 policy and restricted `iam:PassRole`); role `ec2-runner` + instance profile `ec2-runner` (runtime without permissions).

### Local flow summary

1. `terraform apply` in `gcp_aws/`.
2. Add profile `gcp-wif-ec2-admin` to `~/.aws/config` with `credential_process = .../gcp_aws/scripts/aws-credential-process.sh`.
3. `AWS_PROFILE=gcp-wif-ec2-admin aws sts get-caller-identity` — it must show `assumed-role/gcp-wif-ec2-admin/...`.
4. Create the EC2 instance with `terraform output -raw test_run_instances_command | bash` (uses the latest Amazon Linux 2023 AMI and the `ec2-runner` instance profile).

The `scripts/aws-credential-process.sh` script (no account data hardcoded; reads `GCP_OPERATOR_ACCOUNT`, `GCP_ORIGIN_SA_EMAIL`, `GCP_WIF_AUDIENCE` and `AWS_ROLE_ARN` from the environment or from `~/.config/gcp-wif-aws.env`):
- generates the `wif-origin-aws` ID token with `gcloud auth print-identity-token --account=<YOUR_EMAIL> --impersonate-service-account=... --audiences=...`;
- clears `AWS_PROFILE`/AWS credentials from the environment to avoid recursion;
- calls `aws sts assume-role-with-web-identity` and returns the JSON in the `credential_process` format (refreshing automatically).

### Concepts practiced in this lab

- AWS native OIDC federation with `accounts.google.com`.
- Trust policy with `Principal.Federated`, `sts:AssumeRoleWithWebIdentity` and `oaud`/`sub` mapping of the Google ID token claims.
- `iam:PassRole` with the `iam:PassedToService` condition to attach only the runtime role.
- AWS CLI `credential_process` (automatic renewal of temporary credentials).
- Same separation pattern: role that creates the EC2 (`gcp-wif-ec2-admin`) vs EC2 runtime role (`ec2-runner`).
- Direct comparison between the GCP -> GCP path (WIF pool in the destination mediates via STS) and GCP -> AWS (AWS trusts the Google issuer directly; the WIF pool/provider in GCP serves as an audience/condition record, outside the validation path).

### Interaction diagram — GCP -> AWS federation

```mermaid
sequenceDiagram
    autonumber
    actor Op as Local operator
    participant CLI as AWS CLI + credential_process<br/>(scripts/aws-credential-process.sh)
    participant Origin as SA wif-origin-aws<br/>(IAM Credentials origin)
    participant AWSSTS as AWS STS<br/>(native accounts.google.com)
    participant Admin as Role gcp-wif-ec2-admin<br/>(trust policy + EC2 policy)
    participant EC2 as EC2 API / instance<br/>(instance profile ec2-runner)

    Op->>CLI: aws ... --profile gcp-wif-ec2-admin
    CLI->>CLI: runs credential_process
    CLI->>Origin: gcloud auth print-identity-token<br/>--impersonate-service-account=wif-origin-aws<br/>--audiences=wif_audience
    Note over Origin: allowed by roles/iam.serviceAccountTokenCreator<br/>for the user on SA wif-origin-aws
    Origin-->>CLI: Google ID token<br/>iss=accounts.google.com, sub=unique_id, aud=wif_audience
    CLI->>AWSSTS: sts:AssumeRoleWithWebIdentity<br/>role=gcp-wif-ec2-admin, token=ID token
    AWSSTS->>Admin: validates trust policy<br/>accounts.google.com:oaud == wif_audience<br/>accounts.google.com:sub == unique_id
    Admin-->>AWSSTS: AssumeRole allowed
    AWSSTS-->>CLI: temporary credentials<br/>AccessKeyId / SecretAccessKey / SessionToken / Expiration
    CLI-->>Op: credential_process JSON
    Op->>EC2: aws ec2 run-instances<br/>--iam-instance-profile Name=ec2-runner
    Note over Admin,EC2: role policy: ec2:RunInstances/Describe*/CreateTags<br/>+ iam:PassRole restricted to ec2-runner
    EC2-->>Op: EC2 created with instance profile ec2-runner
    Note over AWSSTS,EC2: The WIF pool/provider aws-dest-pool / aws-dest-oidc in the origin GCP project<br/>does NOT participate in this flow
```

Diagram notes:
- Steps **1–2**: `gcloud auth print-identity-token --account=<YOUR_EMAIL> --impersonate-service-account=wif-origin-aws@<ORIGIN_GCP_PROJECT>.iam.gserviceaccount.com --audiences=<provider>`; requires `roles/iam.serviceAccountTokenCreator` for the user on SA `wif-origin-aws`.
- Steps **3–5**: `aws sts assume-role-with-web-identity` with the Google ID token; AWS validates the token using the **native** `accounts.google.com` provider and enforces the role trust policy (`accounts.google.com:oaud` = `aud` claim; `accounts.google.com:sub` = `sub` claim). **There is no `aws_iam_openid_connect_provider` for `accounts.google.com`**.
- Step **6**: the script prints `{Version, AccessKeyId, SecretAccessKey, SessionToken, Expiration}` to stdout, the format expected by `credential_process`.
- Steps **7–8**: role `gcp-wif-ec2-admin` has the EC2 policy and `iam:PassRole` restricted to `ec2-runner` (condition `iam:PassedToService = ec2.amazonaws.com`); the EC2 instance starts with the `ec2-runner` instance profile.
- **Off-path:** the WIF pool/provider `aws-dest-pool` / `aws-dest-oidc` created in the origin GCP project is **not called** in this flow (there is no Google STS exchange); it only records the same audience and the `assertion.sub == unique_id` condition of `wif-origin-aws`. The role AWS trust policy authorizes the AssumeRole.

### Resource creation order — Terraform (`gcp_aws/`)

Dependency layers (DAG); resources in the same layer are created in parallel by Terraform.

```mermaid
flowchart TD
    subgraph L0["Layer 0 — APIs and independent data (parallel)"]
        A1["google_project_service.origin<br/>iam.googleapis.com"]
        A2["google_project_service.origin<br/>iamcredentials.googleapis.com"]
        D1["data.aws_iam_policy_document<br/>ec2_runner_assume_role"]
        D2["data.aws_ssm_parameter<br/>al2023_ami"]
    end

    subgraph L1["Layer 1 — Origin SA and runtime role (parallel)"]
        S1["google_service_account.origin_aws<br/>wif-origin-aws"]
        R1["aws_iam_role.ec2_runner"]
    end

    subgraph L2["Layer 2 — WIF pool, bindings, instance profile and trust doc (parallel)"]
        P1["google_iam_workload_identity_pool.aws_dest<br/>aws-dest-pool"]
        B1["google_service_account_iam_member<br/>origin_operator_token_creator"]
        IP["aws_iam_instance_profile.ec2_runner"]
        T1["data.aws_iam_policy_document<br/>gcp_admin_assume_role"]
    end

    subgraph L3["Layer 3 — WIF provider, admin role and policy doc (parallel)"]
        W1["google_iam_workload_identity_pool_provider.aws_dest<br/>aws-dest-oidc"]
        R2["aws_iam_role.gcp_admin<br/>gcp-wif-ec2-admin"]
        T2["data.aws_iam_policy_document<br/>gcp_admin_ec2"]
    end

    subgraph L4["Layer 4 — Admin role policy"]
        POL["aws_iam_role_policy.gcp_admin_ec2"]
    end

    subgraph L5["Layer 5 — Outputs"]
        O1["outputs.tf<br/>ARNs, audience, profile config, commands"]
    end

    A1 --> S1
    A2 --> S1
    A1 --> P1
    A2 --> P1
    S1 --> B1
    S1 --> T1
    D1 --> R1
    R1 --> IP
    R1 --> T2
    IP --> T2
    T1 --> R2
    P1 --> W1
    S1 --> W1
    R2 --> POL
    T2 --> POL
    W1 --> O1
    B1 --> O1
    R2 --> O1
    IP --> O1
    POL --> O1
```

Full details in [`gcp_aws/README.md`](gcp_aws/README.md).

---

## General prerequisites

- Terraform >= 1.5
- `gcloud` authenticated as `<YOUR_EMAIL>` with IAM permissions on the GCP projects used
- Terraform ADC (`gcloud auth application-default login`) with a user that administers the GCP projects
- For the AWS lab: credentials in `~/.aws` for account `<AWS_ACCOUNT_ID>` (the AWS provider is locked with `allowed_account_ids`) and `jq` installed

## Cleaning up the labs

```bash
terraform -chdir=gcp_aws destroy
terraform -chdir=gcp_gcp destroy
```

## Limitations and caveats (study scope)

- The labs run **locally**; ID tokens expire in about 1 hour (in the GCP -> GCP lab, with the file-based credential config, you must regenerate the token when it expires; in the AWS lab, `credential_process` refreshes it automatically).
- The projects/accounts and the operator `user:<YOUR_EMAIL>` are passed through variables/`terraform.tfvars`; to replicate in another environment, adjust `terraform.tfvars`.
- The EC2 policy of role `gcp-wif-ec2-admin` is intentionally minimal for the instance creation exercise; adjust as needed (security groups, key pairs, etc.).
- For production: use a remote state backend, dedicated administrative identities (not root), organization policies and tighter roles/policies per project/subnet/resource.

# CliXX Golden AMI Pipeline (`CLIXX-AMI-BUILD`)

Jenkins, Packer, Terraform, and Amazon Inspector pipeline that bakes a versioned Amazon Linux 2 Golden AMI (`clixx-ami-<BUILD_NUMBER>`), shares the image and backing EBS snapshots across target AWS accounts, launches the Generation 1 Clixx validation stack (EC2 Auto Scaling Group behind an HTTPS ALB with RDS MySQL and Amazon EFS), and executes an automated Amazon Inspector vulnerability assessment with stage-by-stage Slack notifications.

**[Golden AMI Case Study](https://rclaye.github.io/golden-ami.html)** · **[Clixx Platform Overview](https://rclaye.github.io/clixx.html)** · **[Platform Documentation](https://rclaye.github.io/docs/clixx/)** · **[Architecture Decision Records](https://rclaye.github.io/docs/clixx/decisions.html)**

> [!NOTE]
> **Origin & Attribution:** Clixx is a WordPress/WooCommerce reference application provided by Stack IT Solutions; the infrastructure, pipelines, and documentation here are my work. This repository started from a Stack IT Solutions starter template whose original commits (by `stackitgit` and Michael Ojejinmi) are preserved in the git history. See [Origin & My Additions](#origin--my-additions) below for details.

---

## Where This Fits in the Clixx Platform Evolution

| Generation | Compute Target | Delivery & State | Repository |
| :--- | :--- | :--- | :--- |
| **Container Image** | Docker image in Amazon ECR | Jenkins: SonarQube gate, Docker build, Ansible test DB, approval, ECR push | [Case Study](https://rclaye.github.io/image-pipeline.html) *(repo private)* |
| **Gen 1 · EC2 Monolith (This Repo)** | Packer Golden AMI on EC2 Auto Scaling Group + EFS | Jenkins: Packer build, cross-account share, Terraform deploy, Inspector scan | [`CLIXX-AMI-BUILD`](https://github.com/Rclaye/CLIXX-AMI-BUILD) |
| **Gen 2 · Amazon ECS** | ECS cluster on EC2 capacity provider behind NLB | Jenkins: Packer ECS AMI (`clixx-ami-N`), S3 remote state, Terraform plan/apply | [`CLIXX_ECS_PIPELINE`](https://github.com/Rclaye/CLIXX_ECS_PIPELINE) |
| **Gen 3 · Kubernetes** | `kubeadm` cluster on EC2 behind HTTPS ALB | Jenkins: parallel pre-flight (`tfsec`, `Infracost`), approval gates, Kustomize overlays | [`CliXX_k8_Pipeline`](https://github.com/Rclaye/CliXX_k8_Pipeline) |

---

## Architecture & Pipeline Flow

```mermaid
flowchart LR
  subgraph CI["Jenkins Pipeline (Slack Notifications at Every Stage)"]
    gate["1. Approval Gate"] --> packer["2. Packer Build\nclixx-ami-<BUILD_NUMBER>\nShare AMI + Snapshots"]
    packer --> tfplan["3. Terraform Init & Plan"]
    tfplan --> tfapply["4. Terraform Apply\nLaunch Validation Stack"]
    tfapply --> scan["5. Amazon Inspector\n1h Vulnerability Assessment"]
    scan --> destroy["6. Optional Teardown\n(DESTROY_INFRASTRUCTURE)"]
  end

  subgraph AWS["AWS Validation Environment"]
    tfapply --> alb["ALB (HTTPS / ACM)\n+ Route 53 DNS"]
    tfapply --> asg["EC2 Auto Scaling Group (1–3 × t2.micro)\nBooted from clixx-ami-<BUILD_NUMBER>"]
    tfapply --> data["RDS MySQL (from Snapshot)\n+ Encrypted Amazon EFS (Media)"]
    scan --> asg
  end
```

### Repository & Module Map

```text
.
├── images/
│   ├── image.pkr.hcl                # Packer amazon-ebs builder: filters latest AL2 AMI, runs provisioners, shares across accounts
│   └── Jenkinsfile                  # Pipeline: approval → Packer build → Terraform init/plan/apply → Inspector assessment → teardown
├── instances/
│   ├── main.tf                      # VPC, HTTPS ALB, Launch Template + ASG (1–3 instances), RDS from snapshot, encrypted EFS, Route 53, SSM
│   ├── inspector.tf                 # Amazon Inspector resource group, assessment target, and 1-hour assessment template
│   ├── inspector-agentinstall.tpl   # Inspector agent installation template
│   ├── user_data.sh                 # Boot-time script: mounts EFS and points WordPress configuration at restored RDS endpoint
│   └── variables.tf                 # Terraform input variable definitions
└── scripts/
    ├── setup_clixx.sh               # Packer shell provisioner: installs Apache, PHP, MariaDB client, NFS utilities, WP-CLI & Inspector agent
    └── clixx_key.pub                # Public SSH key baked into the image via Packer file provisioner
```

---

## How the Image Lifecycle Works

| Stage | Implementation Detail |
| :--- | :--- |
| **1. Base AMI Discovery** | Packer filters the latest official `amzn2-ami-kernel-5.10-hvm-*-x86_64-gp2` image from Amazon |
| **2. Image Baking** | `scripts/setup_clixx.sh` installs Apache, PHP, MariaDB client, NFS utilities, WP-CLI, and the Amazon Inspector agent at build time so boot-time `user_data.sh` stays minimal ([ADR-002](https://rclaye.github.io/docs/clixx/decisions.html#adr-002)) |
| **3. Versioning & Cross-Account Sharing** | Image is registered as `clixx-ami-<BUILD_NUMBER>` and shared to consuming AWS accounts via `ami_users` and `snapshot_users` |
| **4. Live Stack Validation** | Terraform provisions the Gen 1 Clixx environment (ALB, ASG of `1–3` instances launched from the new AMI, RDS restored from snapshot, encrypted EFS for shared media) |
| **5. Vulnerability Assessment** | `instances/inspector.tf` provisions an Amazon Inspector assessment target and template; Jenkins triggers an assessment run against the live instances before promotion |
| **6. ChatOps Visibility** | Slack notifications report pipeline start, AMI build completion, infrastructure deployment, Inspector scan status, and teardown |

---

## Key Engineering Decisions & Roadmap

- **Immutable infrastructure ([ADR-002](https://rclaye.github.io/docs/clixx/decisions.html#adr-002)):** OS patches, runtime packages, and the Inspector agent are baked into a versioned `clixx-ami-<BUILD_NUMBER>` artifact rather than mutating running EC2 instances.
- **Scan before trust:** Every candidate AMI is booted in a realistic validation stack and scanned by Amazon Inspector before downstream accounts adopt it.
- **Share once, launch anywhere:** Building centrally and sharing via `ami_users` and `snapshot_users` avoids duplicating Packer builds per environment account.

### Production Hardening Roadmap

1. **EBS boot volume encryption:** Enable `encrypt_boot = true` with a customer-managed KMS key in `images/image.pkr.hcl` so shared snapshots are encrypted at rest across accounts.
2. **Inspector v2 & severity gates:** Migrate from Amazon Inspector Classic assessment runs to continuous **Amazon Inspector v2** scanning (SSM-native, no standalone agent required) and fail the Jenkins pipeline automatically on High/Critical CVE findings.
3. **CIS benchmark gating:** Add an Ansible/OpenSCAP CIS Amazon Linux 2 hardening step during the Packer build before registration.

---

## Origin & My Additions

This repository began from a Stack IT Solutions starter template (initial commits by `stackitgit` and Michael Ojejinmi are preserved in the commit history). Building on that foundation, my work includes:

- **Cross-account AMI & snapshot sharing** (`ami_users` and `snapshot_users` in `images/image.pkr.hcl`) and build-number image versioning (`clixx-ami-<BUILD_NUMBER>`)
- **Automated validation stack & Amazon Inspector integration** (`instances/inspector.tf`, assessment target/template wiring, and pipeline scan stage)
- **End-to-end Jenkins pipeline orchestration** with approval gating, Slack notifications at each lifecycle stage, and parameterised teardown (`DESTROY_INFRASTRUCTURE`)

---

## Operational Evidence

Screenshots from pipeline runs — showing the Jenkins stage view (`Packer AMI build → Terraform → instance build → vulnerability scan and report`) and completed Amazon Inspector assessment runs:

- **[View Evidence on the Golden AMI Case Study →](https://rclaye.github.io/golden-ami.html)**
- **[Full Platform Evidence Gallery →](https://rclaye.github.io/docs/clixx/evidence.html)**

---

## Runbook: Reproduce & Tear Down

### Prerequisites

- AWS build account and target consuming account IDs (`aws_accounts` in `images/image.pkr.hcl`)
- RDS MySQL snapshot (`db_snapshot_identifier`), Route 53 hosted zone, and an `ISSUED` ACM certificate (`certificate_arn`)
- Jenkins controller/agent with Packer (`/usr/bin/packer`), the Terraform tool plugin, and the Slack Notification plugin
- `gitleaks` pre-commit hook installed locally (`pre-commit install`)

### 1. Configure Accounts & Variables

- Add target receiving AWS account IDs to `aws_accounts` in `images/image.pkr.hcl`.
- Supply Terraform variables (`db_*`, `wp_admin_*`, `domain_name`, `certificate_arn`, `db_snapshot_identifier`) via a git-ignored `instances/terraform.tfvars` file or `TF_VAR_*` credentials in Jenkins.

### 2. Run the Pipeline (Jenkins or Local CLI)

**Option A — Via Jenkins Pipeline (Recommended):**
1. Create a Jenkins Pipeline job pointing at `images/Jenkinsfile` and configure AWS and Slack credentials.
2. Run **Build with Parameters** (`DESTROY_INFRASTRUCTURE` unchecked to inspect the stack, or checked for an automated build-scan-destroy cycle).
3. Approve the start gate, wait for Packer to register and share `clixx-ami-<BUILD_NUMBER>`, and review the Amazon Inspector assessment report.

**Option B — Via Local CLI:**
```bash
# 1. Bake and share the Golden AMI
cd images
packer init image.pkr.hcl
packer build -var "ami_name=clixx-ami-1" image.pkr.hcl

# 2. Launch the validation stack
cd ../instances
terraform init
terraform plan -out=tfplan
terraform apply tfplan

# 3. Trigger the Amazon Inspector assessment run
aws inspector start-assessment-run \
  --assessment-run-name clixx-hardening-1 \
  --assessment-template-arn "$(terraform output -raw assessment_template_arn)"
```

### 3. Teardown & Cost Controls

> [!WARNING]
> **Billable AWS Resources:** The validation stack launches EC2 instances, an Application Load Balancer, RDS MySQL, and Amazon EFS, and each Packer run registers an AMI and EBS snapshot. Destroy the validation stack after scanning and deregister superseded AMIs.

```bash
cd instances && terraform destroy
```

---

## Author

**Richard Claye** — Senior Cloud & Platform Engineer  
[Portfolio](https://rclaye.github.io/) · [LinkedIn](https://www.linkedin.com/in/richard-claye-293477445) · [GitHub](https://github.com/rclaye)

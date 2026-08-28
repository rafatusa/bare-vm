# bare-vm

A single, minimal EC2 virtual machine on AWS — provisioned with Terraform, configured with Ansible, deployed by GitHub Actions.

This is deliberately a **bare VM**: one instance with a stable public IP and nginx serving a static page. There is no application runtime, no database and no load balancer. It is a clean foundation to build on or to use as a scratch box.

## What gets created

| Resource | Detail |
|---|---|
| EC2 instance | `t3.micro`, Ubuntu 22.04 LTS, 20 GB encrypted gp3 root volume, IMDSv2 required |
| Elastic IP | Stable public address, survives reboots |
| Security group | Inbound `22` (SSH) and `80` (HTTP); all outbound |
| Key pair | Registered from the platform-managed SSH public key |
| Networking | **Reuses the account's default VPC** — no new network is created |

Estimated cost: **~$8–12/month** (t3.micro on-demand plus an Elastic IP, which is billed even while the instance is stopped). Excludes data transfer.

## Layout

```
infra/                     Terraform (all IaC lives here)
  versions.tf              Provider pinning + empty S3 backend
  variables.tf             Inputs (project_name, region, ssh_public_key, ...)
  main.tf                  VPC/AMI lookups, key pair, security group, instance, EIP
  outputs.tf               public_ip, instance_id, ssh_user
ansible/
  site.yml                 Installs and configures nginx
  templates/
    site.conf.j2           nginx server block (+ /healthz)
    index.html.j2          The page served at /
.udap/
  architecture.d2          Architecture source of truth
  pipeline.yaml            Pipeline spec (CI workflows are rendered from this)
```

## Deploying

Deployment runs through the UDAP platform, which supplies every credential and the Terraform state backend as repository secrets. The pipeline has three stages:

1. **provision** — `terraform apply` creates the instance, security group and Elastic IP.
2. **configure** — reads the IP from Terraform state, then runs the Ansible playbook over SSH to install nginx.
3. **verify** — re-reads the IP and health-checks `http://<ip>/` with retries until the server answers.

Each stage reads the instance IP from `terraform output` itself rather than passing it between jobs — values derived from the project name are masked by GitHub and would arrive empty.

## Accessing the server

Get the address from Terraform, then SSH in as `ubuntu` using the project's private key (downloadable from the platform's Integrations page):

```bash
cd infra
terraform output -raw public_ip

ssh -i /path/to/project_key ubuntu@$(terraform output -raw public_ip)
```

Useful checks once you are on the box:

```bash
systemctl status nginx      # is the web server up?
sudo journalctl -u nginx    # web server logs
sudo nginx -t               # validate config before reloading
```

## Changing the served page

Edit `ansible/templates/index.html.j2` and redeploy. The configure stage is idempotent, so re-running the pipeline only applies what actually changed.

## Hardening notes

SSH is open to `0.0.0.0/0` by default so the CI runner (whose IP is not fixed) can configure the host. To narrow it, set the `ssh_ingress_cidr` variable to your own address — but note that the pipeline will then be unable to reach the instance to reconfigure it.

Not included by design (Tier 1): HTTPS/TLS, monitoring, backups, autoscaling.

## Tearing down

Use the platform's **Destroy** action, which dispatches the generated destroy workflow and runs `terraform destroy` against the same state backend. Do not delete resources by hand — that orphans the Terraform state.

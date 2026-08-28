# bare-vm — working notes

## What this is
User asked for "a bare VM" on EC2 — explicitly declined the marketplace blueprints
(fastapi / django / static-site). Tier 1, no app runtime, no database, no LB.
nginx serves a static page purely so the verify stage has something real to
health-check; a VM with nothing listening cannot be proven up.

## Environment (probed 2026-08-28)
- AWS account 241533126054, user `talha`, us-east-1, all probe checks ok.
- Default VPC `vpc-08750793f051e477b` (172.31.0.0/16, 6 subnets) — REUSED, not rebuilt.
- Quotas: 64 vCPU, 5 EIPs, 5 VPCs. Deployment is well inside all of them.
- GitHub connected; AWS is the only connected cloud.

## Decisions
- **Reuse the default VPC.** Tier 1 + a single public web host: building a VPC
  would add cost and moving parts with no isolation requirement behind them.
- **Elastic IP over the ephemeral public IP.** The verify stage and the user need
  a stable URL across reboots and re-runs. Costs ~$3.60/mo, billed even when idle.
- **Deterministic subnet** via `sort(data.aws_subnets.default.ids)[0]` so retries
  never move the instance to a different AZ.
- **AMI by data lookup** (Canonical owner 099720109477, jammy 22.04) — never a
  hardcoded AMI id; those are region-specific and get superseded.
- **Ubuntu 22.04 → SSH_USER is `ubuntu`.** OS invariant: apt, not dnf. If the
  image family ever changes, SSH_USER must change with it.
- **Each stage reads its own IP** from `terraform output -raw public_ip` after a
  fresh init. Threading it via job outputs would break: PROJECT_NAME is a secret
  and GitHub drops job outputs containing secret substrings.

## Gotchas guarded against
- `cache_valid_time` deliberately OMITTED on the apt refresh — cloud images ship a
  prebuilt index that looks fresh and names superseded package versions, giving
  404s on every install. Plain `update_cache: true` with retries instead.
- All Ansible modules are `ansible.builtin.*` — ansible-core ships no third-party
  collections, so community.general / ansible.posix modules would fail at PARSE
  time (before the first task runs).
- Default nginx site is removed; otherwise it shadows our vhost on IP access.
- `flush_handlers` before the port-80 wait, so the reload happens before we check.
- IMDSv2 required + encrypted root volume: cheap defaults, no Tier-2 creep.

## Status
- [x] Meta approved (bare-vm), design approved, plan approved
- [x] infra/ + ansible/ + README written
- [ ] validate_project
- [ ] test_project
- [ ] push → deploy

## If SSH fails in configure
Follow the SSH KEY CONTRACT ladder, do NOT guess:
1. Check the denial signature — gssapi methods listed = RHEL/AL host = wrong AMI
   family for SSH_USER=ubuntu. Fix the AMI or re-deploy so SSH_USER re-derives.
2. `ssh-keygen -y -f ~/.ssh/deploy_key` and compare to SSH_PUBLIC_KEY. Match =
   instance has stale authorized_keys (replace the INSTANCE, keys seed at launch).
   Mismatch = platform key store inconsistent = account-level, escalate.

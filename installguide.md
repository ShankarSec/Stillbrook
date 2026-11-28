# Stillbrook — Installation Guide

Stillbrook is a Docker-based cyber range for practising a 13-stage attack
chain against a deliberately vulnerable fictional company. All targets are
local; nothing in this lab should ever be exposed to a public network.

## Prerequisites

- Linux (Kali, Ubuntu 22.04+, or any distribution with Docker)
- Docker Engine >= 24.0
- Docker Compose v2 (>= 2.20)
- RAM >= 8 GB
- Disk >= 10 GB free

Verify with:

```bash
docker --version
docker compose version
free -h
df -h .
```

## Quick Start (5 minutes)

```bash
git clone https://github.com/YOUR_USERNAME/Stillbrook.git
cd Stillbrook
cp .env.example .env
# no changes needed — defaults work
docker compose up -d --build
```

This builds all images, creates the two isolated Docker networks and runs
the one-shot `vault-init` service. The web login credentials are derived
from the story (see Stage 0–1 of the attack path).

## Verify Installation

```bash
docker compose ps -a
# 9 services Up, vault-init Exited (0)

curl -s -o /dev/null -w '%{http_code}\n' http://127.0.0.1   # 200
nmap -p 21,80,443,2222,8080,9090 127.0.0.1                 # all 6 open

./scripts/lab_isolation.sh status
```

Expected published ports, all bound to `127.0.0.1`:

| Port | Service |
|---:|---|
| 21 | vsftpd 2.3.4 (FTP backdoor) |
| 80 | nginx → Gunicorn/Flask web app |
| 443 | nginx TLS (redirects to HTTP) |
| 2222 | SSH jumpbox |
| 8080 | Tomcat decoy |
| 9090 | fake monitoring decoy (503) |

## Optional: Host Network Isolation

Docker's `internal: true` network already blocks container egress, but the
host itself can still reach the internal bridge. The isolation script drops
host traffic to `172.28.0.0/16` so the Vault host is only reachable through
the lab's pivot path. It is re-applied after every reboot:

```bash
sudo cp scripts/stillbrook-isolation.service /etc/systemd/system/
sudo systemctl enable --now stillbrook-isolation
```

To manage it manually: `./scripts/lab_isolation.sh {install|remove|status}`.

## Manual Start / Initialization

The normal `docker compose up -d --build` performs all initialization. If
you want to re-seed the Gitea challenge repository after a clean volume
reset, run:

```bash
./scripts/init_gitea.sh
```

## Reset (Start Over)

`reset_lab.sh` is destructive: it removes Compose volumes (database, Gitea
data, jumpbox home and Vault state) and rebuilds everything from source.
Back up anything you added before running it.

```bash
./scripts/reset_lab.sh
```

For a manual equivalent:

```bash
docker compose down -v --remove-orphans
docker compose up -d --build
./scripts/init_gitea.sh
```

## Attack Path Overview

| Stage | Focus |
|---:|---|
| 0 | Story reconnaissance |
| 1 | Credential derivation from Password Policy v4.2.1 |
| 2 | Web login / initial access |
| 3 | Dashboard and endpoint enumeration |
| 4 | Department discovery |
| 5 | IDOR on `/api/v2/fin/exports/<id>` |
| 6 | Time-based blind SQLi on `/api/search` |
| 7 | Hidden PHP webshell (token from finance report 4) |
| 8 | Internal Redis / PostgreSQL / Gitea enumeration |
| 9 | FTP backdoor and credential attacks |
| 10 | Pivot into `172.28.0.0/16` |
| 11 | Privilege escalation on vault-host |
| 12 | Vault unseal and final flag |

The final flag has the format `stillbrook{<32 hex chars>}` and is generated
fresh at every `vault-init` run.

## Troubleshooting

- **Build fails on `.bash_history`** → `git checkout -- docker/ssh/.bash_history`
- **Port already in use** → `docker compose down`, then check with `ss -lntp`
- **OOM** → close other containers or raise the Docker memory limit
- **Flag is placeholder** → `vault-init` generates it at runtime; re-run
  `docker compose run --rm vault-init` after a fresh build
- **Webshell returns 403** → fetch the per-run token from report 4 via the
  IDOR endpoint (`/api/v2/fin/exports/4`) and pass it as `?t=<token>`
- **SSH login denied** → use the password from `.env` / the story, and add
  `-o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null` because
  jumpbox host keys regenerate on every start

## Rules of Engagement

Target only `127.0.0.1` and the lab's internal Docker networks. Do not
scan or attack any external system. All credentials, hashes and flags in
this repository are synthetic lab data.

## License

Apache License 2.0 — see `LICENSE`.

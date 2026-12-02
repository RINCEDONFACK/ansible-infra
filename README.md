# ansible-infra

Prepares and hardens the servers for the applications: a VPS (`inventories/production`) or the EC2 servers created
on AWS by [terraform-infra](https://github.com/RINCEDONFACK/terraform-infra) (`inventories/aws`), with the same roles.

Prepares and hardens the VPS for the applications that GitHub Actions deploys there (siteweb first). The applications
themselves are not deployed from here: each one has its own pipeline (SSH as `deployer` + Docker Compose).

| Role | What |
|---|---|
| `bootstrap` | `admin` (sudo, your key, password from the vault), `deployer` (pipeline key, docker, no sudo), sudo log in `/var/log/sudo.log` |
| `common` | full upgrade, automatic security updates, reboot after a new kernel, unneeded packages removed, `/dev/shm` noexec, cron files root-only, umask 027, time zone Africa/Douala, chrony, persistent journal |
| `firewall` | ufw on IPv4 and IPv6: incoming denied, SSH rate-limited, 80 and 443 open |
| `ssh` | port 2222, no root, keys only, `AllowUsers admin deployer`, 3 tries, modern algorithms only |
| `fail2ban` | sshd jail: 3 failures in 10 min, banned 1 h |
| `sysctl` | kernel network and memory hardening (`/etc/sysctl.d/99-hardening.conf`) |
| `docker`, `traefik` | Docker Engine with log rotation, shared Traefik on the `app-net` network: HTTPS with Let's Encrypt (`myresolver`), HTTP redirected |

`playbooks/bootstrap.yml` (bootstrap, common), `playbooks/security.yml` (firewall, ssh, fail2ban, sysctl) and
`playbooks/site.yml` (everything). Each one is safe to run again and finds by itself whether the server still answers
as root on 22 (fresh) or as admin on 2222 (hardened).

## First run on a new VPS

```bash
brew install ansible                # then, for the password hash: $(brew --prefix ansible)/libexec/bin/pip install passlib
ssh-keygen -t ed25519               # your key, for admin (~/.ssh/id_ed25519.pub)
ssh-keygen -t ed25519 -f ~/.ssh/siteweb_deployer -C github-actions -N ""   # the pipeline's key
ssh-add --apple-use-keychain ~/.ssh/id_ed25519   # Ansible cannot type the key's passphrase
ssh-copy-id root@<IP>               # root by key, the provider's password one last time
# put the IP in inventories/production/hosts.yml
make deps
make vault                          # vault_admin_password: <strong password>
make site                           # on a fresh server, no make check: the tasks build on one another
```

Keep a second `ssh root@<IP>` session open during the first `make site`: if anything goes wrong, it is your way back.
The admin password also opens the Contabo VNC console, the last resort if SSH is closed. Afterwards:
`ssh -p 2222 admin@<IP>`, and `make check` before each later `make site`.

## Not done yet

- Backups (restic, off the server) and e-mail alerts: until then, take a snapshot in the Contabo panel after the
  first run.
- auditd, AIDE, rkhunter, Lynis, CrowdSec, monitoring.

## Adding a server

Add it under `web` in `inventories/production/hosts.yml`; settings for one server only go in
`inventories/production/host_vars/<name>.yml`. A staging environment is a copy of `inventories/production`, run with
`-i inventories/staging/hosts.yml`.

## The AWS servers created by terraform-infra

Same roles, same playbooks, same accounts and port: only the inventory changes.

| | VPS (`inventories/production`) | AWS (`inventories/aws`) |
|---|---|---|
| Servers | listed by IP in `hosts.yml` | found by their `AnsibleGroup=web` tag (`aws_ec2.yml`, dynamic) |
| SSH | straight to the IP | through AWS Systems Manager: no SSH port open to the internet |
| HTTPS | Traefik with Let's Encrypt | the AWS load balancer; Traefik serves HTTP on 80 (`traefik_tls: false`) |
| Firewall | ufw: SSH, 80, 443 | ufw: SSH, 80, plus the security groups in front |

Terraform gives every server Ubuntu 24.04 and your public key for root, like a fresh VPS. Then, from your machine:

```bash
pip install boto3                   # for the dynamic inventory; plus the AWS CLI Session Manager plugin
aws sso login                       # or any AWS credentials
make deps
ansible-vault create inventories/aws/group_vars/all/vault.yml   # vault_admin_password: <strong password>
ansible-inventory -i inventories/aws/aws_ec2.yml --graph       # the servers found
make site INVENTORY=inventories/aws/aws_ec2.yml
```

The Auto Scaling group adds servers by itself when the load grows: run the same `make site` again to configure the new
ones (the others report `ok`, nothing changes). The load balancer only sends them traffic once Traefik answers `/ping`.

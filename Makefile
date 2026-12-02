# Fresh server: make vault (once), then make site. Later runs: make check, then make site.
# The vault password is asked for, unless it is in .vault_pass (git-ignored).
VAULT = $(if $(wildcard .vault_pass),--vault-password-file .vault_pass,--ask-vault-pass)
# Another inventory than production: make site INVENTORY=inventories/lab/hosts.yml
# The servers created by terraform-infra on AWS: make site INVENTORY=inventories/aws/aws_ec2.yml
PLAYBOOK = ansible-playbook $(VAULT) $(if $(INVENTORY),-i $(INVENTORY))
VAULT_FILE = inventories/production/group_vars/all/vault.yml

.PHONY: deps vault lint check site bootstrap security

deps:
	ansible-galaxy collection install -r requirements.yml

# Encrypted secrets: vault_admin_password (sudo and VNC console of the admin account).
vault:
	@if [ -f $(VAULT_FILE) ]; then ansible-vault edit $(VAULT_FILE); else ansible-vault create $(VAULT_FILE); fi

lint:
	ansible-lint

# Dry run: what would change, without changing it. Not on a fresh server: the tasks build on one another.
check:
	$(PLAYBOOK) playbooks/site.yml --check --diff

site:
	$(PLAYBOOK) playbooks/site.yml

bootstrap:
	$(PLAYBOOK) playbooks/bootstrap.yml

security:
	$(PLAYBOOK) playbooks/security.yml

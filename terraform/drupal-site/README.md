# Drupal on OCI Always Free

Tokyo stack for Ubuntu 24.04. Nginx uses one AMD Micro. Drupal 11 and PostgreSQL 16 each use one Ampere A1 OCPU and 6 GB RAM. Three 50 GB boot volumes consume 150 GB. The private VMs use NAT for package and security updates.

Set the target compartment, availability domain, compatible Ubuntu platform image IDs, SSH public key, and the administrator's IPv4 /32 as Resource Manager stack variables. The GitHub workflow selects the stack by alias. Review the Plan before approving Apply.

## Staged rollout

Set the Resource Manager stack variable `deploy_private_tier` to `false` for the initial Nginx deployment. The proxy starts before its Drupal upstream is available. Set it to `true` in a subsequent reviewed Plan to add the private subnet, NAT Gateway, Drupal, and PostgreSQL.

## First login after an approved Apply

1. Wait for `sudo cloud-init status --wait` on all three VMs. The proxy public IP is in the Terraform output. Reach the private VMs through the proxy using SSH ProxyJump.
2. On the PostgreSQL VM, run `sudo -u postgres psql`, use `\password drupal` to set the database password interactively, then exit. The role, database and `pg_trgm` extension are created at boot.
3. Open a local tunnel with `ssh -L 8080:127.0.0.1:80 ubuntu@PROXY_PUBLIC_IP`. Open `http://localhost:8080/core/install.php` to install Drupal. Select PostgreSQL, host `10.42.20.20`, database and user `drupal`, and the password set in step 2.
4. On the Drupal VM, set `web/sites/default/settings.php` under `/srv/drupal` to owner `root:www-data` and mode `0640` after installation.

Before public launch, configure the domain, TLS certificate, trusted host pattern, and HTTPS listener on the proxy, then review a Terraform change to allow inbound HTTPS. Back up PostgreSQL and Drupal's uploaded files before replacing either VM.

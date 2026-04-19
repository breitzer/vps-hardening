# vps-hardening

One-script hardening for a fresh Ubuntu 22.04 / 24.04 or Debian 12 VPS. Covers SSH, firewall, fail2ban, kernel parameters, automatic updates, nginx headers, and swap — in one run.

> **Run on a fresh server before exposing it to the internet.**  
> Make sure your SSH public key is in `~/.ssh/authorized_keys` before running.

## Quick start

```bash
git clone https://github.com/breitzer/vps-hardening.git
cd vps-hardening
sudo bash harden.sh
```

Or one-liner:

```bash
git clone https://github.com/breitzer/vps-hardening.git && sudo bash vps-hardening/harden.sh
```

## What it does

### SSH hardening
- Disables root login (`PermitRootLogin no`)
- Disables password authentication (asks for confirmation — make sure your key is added first)
- Sets `MaxAuthTries 3`, `LoginGraceTime 30`
- Enables only strong ciphers: `chacha20-poly1305`, `aes256-gcm`, `aes128-gcm`
- Strong MACs and key exchange algorithms only
- Backs up original config before making changes

### UFW Firewall
- Default deny all incoming
- Allow SSH (configurable port), HTTP (80), HTTPS (443)
- Enables UFW

### fail2ban
- SSH jail: 3 retries, 2h ban
- **Recidive jail**: repeat offenders banned for **1 week**
- nginx jails (if nginx present): http-auth, botsearch, bad-request

### System / Kernel (sysctl)
- SYN flood protection (`tcp_syncookies`)
- IP spoofing protection (`rp_filter`)
- Disable ICMP redirects and source routing
- ASLR enabled (`randomize_va_space=2`)
- Restrict `ptrace` and `dmesg`
- Protect symlinks and hardlinks
- Harden file permissions (`/etc/shadow`, `/etc/crontab`, etc.)

### Automatic security updates
- Installs `unattended-upgrades`
- Auto-applies security patches daily

### nginx security headers
- `X-Frame-Options: SAMEORIGIN`
- `X-Content-Type-Options: nosniff`
- `Strict-Transport-Security` (HSTS)
- `Content-Security-Policy`
- `Referrer-Policy`
- `Permissions-Policy`
- `server_tokens off`
- Creates `/etc/nginx/snippets/security-headers.conf`

### Swap
- Creates 2G swapfile if none exists
- Sets `swappiness=10` (optimal for servers)

## Options

```bash
sudo bash harden.sh [options]

  --dry-run          Show what would be done without making changes
  --skip-ssh         Skip SSH hardening
  --skip-firewall    Skip UFW setup
  --skip-fail2ban    Skip fail2ban
  --skip-system      Skip sysctl/kernel hardening
  --skip-swap        Skip swap setup
  --nginx            Harden nginx (auto-detected if installed)
  --ssh-port PORT    SSH port to allow in firewall (default: 22)
  --no-pwdisable     Keep password authentication enabled
```

## Example output

```
════════════════════════════════════════════
  VPS Hardening Script
════════════════════════════════════════════
  OS      : ubuntu 22.04
  SSH Port: 22
  nginx   : true
  Dry run : false

[INFO] Configuring swap...
[OK]   Swap created: 2G at /swapfile, swappiness=10
[INFO] Applying system hardening...
[OK]   Kernel parameters applied (sysctl)
[OK]   Automatic security updates enabled
[OK]   Disabled: avahi-daemon
[OK]   File permissions hardened
[INFO] Configuring firewall (ufw)...
[OK]   UFW enabled — allowed ports: 22 (SSH), 80 (HTTP), 443 (HTTPS)
[INFO] Installing and configuring fail2ban...
[OK]   fail2ban configured and started
[OK]     sshd jail: maxretry=3, bantime=2h
[OK]     recidive jail: repeat offenders banned for 1 week
[INFO] Hardening SSH...
[OK]   Backed up sshd_config → /etc/ssh/sshd_config.bak.20240418120000
[OK]   SSH hardened and restarted
[INFO] Applying nginx security hardening...
[OK]   nginx security headers configured

════════════════════════════════════════════
  Hardening complete in 34s
════════════════════════════════════════════

  What was applied:
  ✓ Swap (2G, swappiness=10)
  ✓ Kernel parameters (sysctl)
  ✓ Automatic security updates
  ✓ UFW firewall (allow SSH:22, 80, 443)
  ✓ fail2ban (SSH + recidive jails)
  ✓ SSH hardening
  ✓ nginx security headers

  Next steps:
  1. Verify SSH still works in a new terminal before closing this one
  2. Check UFW status: ufw status
  3. Check fail2ban:   fail2ban-client status
  4. Full log:         cat /var/log/vps-hardening.log
  5. Add to nginx server blocks: include snippets/security-headers.conf;
```

## After hardening — checklist

- [ ] Open a **new SSH terminal** and verify you can still connect
- [ ] Run `ufw status` — check ports are correct
- [ ] Run `fail2ban-client status` — check jails are active
- [ ] Run `swapon --show` — verify swap is active
- [ ] Add `include snippets/security-headers.conf;` to nginx server blocks
- [ ] Reboot and verify everything comes back up

## Requirements

- Ubuntu 22.04 / 24.04 or Debian 12
- Root access
- SSH public key already in `~/.ssh/authorized_keys`

## License

MIT

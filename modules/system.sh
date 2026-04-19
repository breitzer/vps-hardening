#!/usr/bin/env bash
# System-level hardening module

harden_system() {
    log_info "Applying system hardening..."

    if [[ "$DRY_RUN" == "true" ]]; then
        log_dry "Would configure sysctl kernel parameters"
        log_dry "Would set up unattended security updates"
        log_dry "Would disable unused services (avahi, cups, bluetooth)"
        log_dry "Would harden file permissions on /etc/passwd, /etc/shadow"
        return 0
    fi

    # ── Kernel hardening via sysctl ──────────────────────────────────────────
    cat > /etc/sysctl.d/99-hardening.conf << 'EOF'
# IP Spoofing protection
net.ipv4.conf.all.rp_filter = 1
net.ipv4.conf.default.rp_filter = 1

# SYN flood protection
net.ipv4.tcp_syncookies = 1
net.ipv4.tcp_max_syn_backlog = 2048
net.ipv4.tcp_synack_retries = 2

# Disable ICMP redirects
net.ipv4.conf.all.send_redirects = 0
net.ipv4.conf.all.accept_redirects = 0
net.ipv4.conf.default.accept_redirects = 0
net.ipv6.conf.all.accept_redirects = 0
net.ipv6.conf.default.accept_redirects = 0

# Disable source routing
net.ipv4.conf.all.accept_source_route = 0
net.ipv4.conf.default.accept_source_route = 0
net.ipv6.conf.all.accept_source_route = 0

# Ignore ICMP broadcast requests
net.ipv4.icmp_echo_ignore_broadcasts = 1

# Ignore bogus ICMP error responses
net.ipv4.icmp_ignore_bogus_error_responses = 1

# Log martians
net.ipv4.conf.all.log_martians = 1

# ASLR
kernel.randomize_va_space = 2

# Restrict core dumps
fs.suid_dumpable = 0
kernel.core_uses_pid = 1

# Protect symlinks and hardlinks
fs.protected_symlinks = 1
fs.protected_hardlinks = 1

# Restrict dmesg
kernel.dmesg_restrict = 1

# Restrict ptrace
kernel.yama.ptrace_scope = 1

# Disable magic sysrq
kernel.sysrq = 0

# IPv6 — disable if not needed (comment out to keep IPv6)
# net.ipv6.conf.all.disable_ipv6 = 1
EOF

    sysctl -p /etc/sysctl.d/99-hardening.conf &>/dev/null
    log_ok "Kernel parameters applied (sysctl)"

    # ── Unattended security upgrades ─────────────────────────────────────────
    apt-get install -y -q unattended-upgrades apt-listchanges
    cat > /etc/apt/apt.conf.d/50unattended-upgrades << 'EOF'
Unattended-Upgrade::Allowed-Origins {
    "${distro_id}:${distro_codename}-security";
    "${distro_id}ESMApps:${distro_codename}-apps-security";
    "${distro_id}ESM:${distro_codename}-infra-security";
};
Unattended-Upgrade::AutoFixInterruptedDpkg "true";
Unattended-Upgrade::MinimalSteps "true";
Unattended-Upgrade::Remove-Unused-Dependencies "true";
Unattended-Upgrade::Automatic-Reboot "false";
Unattended-Upgrade::Mail "root";
EOF

    cat > /etc/apt/apt.conf.d/20auto-upgrades << 'EOF'
APT::Periodic::Update-Package-Lists "1";
APT::Periodic::Download-Upgradeable-Packages "1";
APT::Periodic::AutocleanInterval "7";
APT::Periodic::Unattended-Upgrade "1";
EOF

    systemctl enable unattended-upgrades &>/dev/null
    log_ok "Automatic security updates enabled"

    # ── Disable unused services ───────────────────────────────────────────────
    local services=("avahi-daemon" "cups" "cups-browsed" "bluetooth" "hciuart")
    for svc in "${services[@]}"; do
        if systemctl is-active --quiet "$svc" 2>/dev/null; then
            systemctl stop "$svc"
            systemctl disable "$svc" &>/dev/null
            log_ok "Disabled: $svc"
        fi
    done

    # ── File permissions ──────────────────────────────────────────────────────
    chmod 644 /etc/passwd
    chmod 640 /etc/shadow
    chmod 644 /etc/group
    chmod 640 /etc/gshadow
    chmod 600 /etc/crontab
    chmod 700 /etc/cron.d /etc/cron.daily /etc/cron.hourly /etc/cron.weekly /etc/cron.monthly 2>/dev/null
    log_ok "File permissions hardened"

    # ── Disable USB storage (optional) ────────────────────────────────────────
    if [[ ! -f /etc/modprobe.d/usb-storage.conf ]]; then
        echo "install usb-storage /bin/false" > /etc/modprobe.d/usb-storage.conf
        log_ok "USB storage disabled"
    fi

    log_ok "System hardening complete"
}

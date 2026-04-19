#!/usr/bin/env bash
# System hardening module — sourced by harden.sh

SYSCTL_CONF="/etc/sysctl.d/99-vps-hardening.conf"

info "Applying kernel hardening parameters..."

SYSCTL_CONTENT=$(cat <<'EOF'
# /etc/sysctl.d/99-vps-hardening.conf — applied by vps-hardening

# SYN flood protection
net.ipv4.tcp_syncookies = 1

# ICMP broadcast and bogus error responses
net.ipv4.icmp_echo_ignore_broadcasts = 1
net.ipv4.icmp_ignore_bogus_error_responses = 1

# Reverse path filtering (anti-spoofing)
net.ipv4.conf.all.rp_filter = 1
net.ipv4.conf.default.rp_filter = 1

# Disable source routing
net.ipv4.conf.all.accept_source_route = 0
net.ipv4.conf.default.accept_source_route = 0
net.ipv6.conf.all.accept_source_route = 0

# Disable ICMP redirects
net.ipv4.conf.all.accept_redirects = 0
net.ipv4.conf.default.accept_redirects = 0
net.ipv6.conf.all.accept_redirects = 0
net.ipv6.conf.default.accept_redirects = 0
net.ipv4.conf.all.send_redirects = 0
net.ipv4.conf.default.send_redirects = 0

# Log martian packets
net.ipv4.conf.all.log_martians = 1

# TIME_WAIT DoS protection
net.ipv4.tcp_max_tw_buckets = 2000000

# Idle connection cleanup
net.ipv4.tcp_keepalive_time = 300
net.ipv4.tcp_keepalive_probes = 5
net.ipv4.tcp_keepalive_intvl = 15
net.ipv4.tcp_fin_timeout = 15

# ASLR — full randomization
kernel.randomize_va_space = 2

# Restrict /proc kernel pointers to root
kernel.kptr_restrict = 2

# Restrict dmesg to root
kernel.dmesg_restrict = 1

# Disable SysRq
kernel.sysrq = 0

# Restrict ptrace (prevents process injection attacks)
kernel.yama.ptrace_scope = 1

# Filesystem hardening
fs.protected_hardlinks = 1
fs.protected_symlinks = 1

# No core dumps from SUID programs
fs.suid_dumpable = 0

# Ephemeral port range
net.ipv4.ip_local_port_range = 1024 65535
EOF
)

if [[ "${DRY_RUN}" == "true" ]]; then
    dry_run_notice "Would write ${SYSCTL_CONF} and apply sysctl --system"
else
    echo "${SYSCTL_CONTENT}" > "${SYSCTL_CONF}"
    chmod 644 "${SYSCTL_CONF}"
    sysctl --system > /dev/null 2>&1
    ok "Kernel parameters applied from ${SYSCTL_CONF}"
fi

# Disable unused services
info "Disabling unused services..."
for svc in avahi-daemon cups bluetooth; do
    if systemctl list-unit-files --quiet "${svc}.service" 2>/dev/null | grep -q "${svc}"; then
        if [[ "${DRY_RUN}" == "true" ]]; then
            dry_run_notice "Would disable: ${svc}"
        else
            systemctl stop "${svc}" 2>/dev/null || true
            systemctl disable "${svc}" 2>/dev/null || true
            ok "Disabled: ${svc}"
        fi
    fi
done

# Unattended upgrades
info "Configuring automatic security updates..."
if ! dpkg -l unattended-upgrades &>/dev/null 2>&1; then
    run_cmd apt-get install -y -q unattended-upgrades apt-listchanges
fi
if [[ "${DRY_RUN}" != "true" ]]; then
    cat > /etc/apt/apt.conf.d/20auto-upgrades <<'EOF'
APT::Periodic::Update-Package-Lists "1";
APT::Periodic::Unattended-Upgrade "1";
APT::Periodic::AutocleanInterval "7";
EOF
    ok "Automatic security updates enabled (daily)"
fi

# File permissions
info "Hardening sensitive file permissions..."
declare -A FILE_PERMS=(
    ["/etc/passwd"]="644" ["/etc/shadow"]="640" ["/etc/group"]="644"
    ["/etc/gshadow"]="640" ["/etc/crontab"]="600" ["/etc/cron.d"]="700"
    ["/etc/cron.daily"]="700" ["/etc/cron.weekly"]="700"
    ["/etc/cron.monthly"]="700" ["/etc/sudoers"]="440"
)
for file in "${!FILE_PERMS[@]}"; do
    perm="${FILE_PERMS[$file]}"
    if [[ -e "${file}" ]]; then
        if [[ "${DRY_RUN}" == "true" ]]; then
            dry_run_notice "chmod ${perm} ${file}"
        else
            chmod "${perm}" "${file}" 2>/dev/null && ok "chmod ${perm} ${file}" || warn "Could not chmod ${perm} ${file}"
        fi
    fi
done
[[ "${DRY_RUN}" != "true" ]] && getent group shadow &>/dev/null && chown root:shadow /etc/shadow /etc/gshadow 2>/dev/null || true

# Disable core dumps
if [[ "${DRY_RUN}" == "true" ]]; then
    dry_run_notice "Would disable core dumps via limits.d"
else
    cat > /etc/security/limits.d/99-vps-hardening.conf <<'EOF'
* soft core 0
* hard core 0
EOF
    ok "Core dumps disabled"
fi

# Secure shared memory
if ! grep -q "/run/shm" /etc/fstab 2>/dev/null; then
    if [[ "${DRY_RUN}" == "true" ]]; then
        dry_run_notice "Would add noexec,nosuid,nodev mount for /run/shm"
    else
        echo "tmpfs /run/shm tmpfs defaults,noexec,nosuid,nodev 0 0" >> /etc/fstab
        ok "Shared memory (/run/shm) secured with noexec,nosuid,nodev"
    fi
fi

run_cmd apt-get update -qq
ok "System hardening complete"

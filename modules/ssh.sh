#!/usr/bin/env bash
# SSH hardening module — sourced by harden.sh

SSHD_CONFIG="/etc/ssh/sshd_config"
SSHD_BACKUP="${SSHD_CONFIG}.bak.$(date +%Y%m%d%H%M%S)"

sshd_set() {
    local key="$1" value="$2"
    if [[ "${DRY_RUN}" == "true" ]]; then
        dry_run_notice "sshd_config: ${key} ${value}"; return
    fi
    if grep -qE "^#?[[:space:]]*${key}[[:space:]]" "${SSHD_CONFIG}"; then
        sed -i -E "s|^#?[[:space:]]*${key}[[:space:]].*|${key} ${value}|" "${SSHD_CONFIG}"
    else
        echo "${key} ${value}" >> "${SSHD_CONFIG}"
    fi
}

# Backup
if [[ "${DRY_RUN}" == "true" ]]; then
    dry_run_notice "Would back up ${SSHD_CONFIG}"
else
    cp "${SSHD_CONFIG}" "${SSHD_BACKUP}"
    ok "Backed up sshd_config → ${SSHD_BACKUP}"
fi

# SSH port
echo ""
info "Current SSH port: ${SSH_PORT}"
echo -ne "${CYAN}[INPUT]${RESET}  Enter SSH port [default: 22]: "
read -r input_port
if [[ -z "${input_port}" ]]; then
    SSH_PORT=22; info "Keeping port 22"
elif [[ "${input_port}" =~ ^[0-9]+$ ]] && (( input_port >= 1 && input_port <= 65535 )); then
    SSH_PORT="${input_port}"; ok "SSH port set to ${SSH_PORT}"
else
    warn "Invalid port — keeping 22"; SSH_PORT=22
fi
export SSH_PORT
sshd_set "Port" "${SSH_PORT}"

# Password auth
echo ""
warn "IMPORTANT: Make sure your SSH public key is in ~/.ssh/authorized_keys before disabling password auth!"
echo -ne "${YELLOW}[INPUT]${RESET}  Disable password authentication? (requires SSH key) [y/N]: "
read -r answer
case "${answer,,}" in
    y|yes)
        sshd_set "PasswordAuthentication" "no"
        sshd_set "ChallengeResponseAuthentication" "no"
        sshd_set "KbdInteractiveAuthentication" "no"
        ok "Password authentication disabled"
        ;;
    *)
        warn "Password auth left enabled — disable once SSH key is confirmed working"
        ;;
esac

# Core settings
sshd_set "PermitRootLogin"        "no"
sshd_set "X11Forwarding"          "no"
sshd_set "LoginGraceTime"         "30"
sshd_set "MaxAuthTries"           "3"
sshd_set "MaxSessions"            "5"
sshd_set "PermitEmptyPasswords"   "no"
sshd_set "IgnoreRhosts"           "yes"
sshd_set "HostbasedAuthentication" "no"
sshd_set "AllowAgentForwarding"   "no"
sshd_set "AllowTcpForwarding"     "no"
sshd_set "GatewayPorts"           "no"
sshd_set "ClientAliveInterval"    "300"
sshd_set "ClientAliveCountMax"    "2"
sshd_set "LogLevel"               "VERBOSE"
ok "Core SSH settings applied (no root, no X11, idle timeout 10m)"

# Strong crypto only
sshd_set "HostKeyAlgorithms" "ssh-ed25519,ssh-ed25519-cert-v01@openssh.com,rsa-sha2-512,rsa-sha2-256"
sshd_set "Ciphers"           "chacha20-poly1305@openssh.com,aes256-gcm@openssh.com,aes128-gcm@openssh.com,aes256-ctr,aes192-ctr,aes128-ctr"
sshd_set "MACs"              "hmac-sha2-512-etm@openssh.com,hmac-sha2-256-etm@openssh.com,umac-128-etm@openssh.com"
sshd_set "KexAlgorithms"     "curve25519-sha256,curve25519-sha256@libssh.org,diffie-hellman-group18-sha512,diffie-hellman-group16-sha512"
ok "Strong ciphers, MACs, and KEX algorithms enforced"

# Validate and restart
if [[ "${DRY_RUN}" == "true" ]]; then
    dry_run_notice "Would run: sshd -t && systemctl restart sshd"
else
    if sshd -t; then
        systemctl restart sshd
        ok "sshd restarted on port ${SSH_PORT}"
    else
        error "sshd config test FAILED — restoring backup"
        cp "${SSHD_BACKUP}" "${SSHD_CONFIG}"
        die "Restored original config. Fix errors and re-run."
    fi
fi

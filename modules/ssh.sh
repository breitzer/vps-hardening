#!/usr/bin/env bash
# SSH hardening module

harden_ssh() {
    log_info "Hardening SSH..."

    local sshd_config="/etc/ssh/sshd_config"
    local backup="/etc/ssh/sshd_config.bak.$(date +%Y%m%d%H%M%S)"

    if [[ "$DRY_RUN" == "true" ]]; then
        log_dry "Would harden SSH config at $sshd_config"
        log_dry "Would disable root login, password auth, X11 forwarding"
        return 0
    fi

    cp "$sshd_config" "$backup"
    log_ok "Backed up sshd_config → $backup"

    # Warn about password auth
    if [[ "$SKIP_PWAUTH" != "true" ]]; then
        echo ""
        log_warn "About to disable SSH password authentication."
        log_warn "Make sure your SSH public key is already in ~/.ssh/authorized_keys!"
        read -r -p "  Do you have an SSH key set up? [y/N] " yn
        if [[ ! "$yn" =~ ^[Yy]$ ]]; then
            log_warn "Skipping password authentication change — add your key first."
            SKIP_PWAUTH=true
        fi
    fi

    # Apply settings
    declare -A settings=(
        ["PermitRootLogin"]="no"
        ["X11Forwarding"]="no"
        ["LoginGraceTime"]="30"
        ["MaxAuthTries"]="3"
        ["MaxSessions"]="5"
        ["PermitEmptyPasswords"]="no"
        ["ClientAliveInterval"]="300"
        ["ClientAliveCountMax"]="2"
        ["AllowAgentForwarding"]="no"
        ["AllowTcpForwarding"]="no"
        ["TCPKeepAlive"]="yes"
        ["UseDNS"]="no"
        ["Banner"]="none"
    )

    if [[ "$SKIP_PWAUTH" != "true" ]]; then
        settings["PasswordAuthentication"]="no"
        settings["ChallengeResponseAuthentication"]="no"
        settings["KbdInteractiveAuthentication"]="no"
    fi

    for key in "${!settings[@]}"; do
        val="${settings[$key]}"
        if grep -qE "^#?${key}" "$sshd_config"; then
            sed -i "s|^#*\s*${key}.*|${key} ${val}|" "$sshd_config"
        else
            echo "${key} ${val}" >> "$sshd_config"
        fi
    done

    # Strong ciphers only
    if ! grep -q "^Ciphers" "$sshd_config"; then
        cat >> "$sshd_config" << 'EOF'

# Strong crypto only
Ciphers chacha20-poly1305@openssh.com,aes256-gcm@openssh.com,aes128-gcm@openssh.com
MACs hmac-sha2-512-etm@openssh.com,hmac-sha2-256-etm@openssh.com
KexAlgorithms curve25519-sha256,curve25519-sha256@libssh.org,diffie-hellman-group16-sha512,diffie-hellman-group18-sha512
EOF
    fi

    # Validate config
    if sshd -t 2>/dev/null; then
        systemctl restart sshd
        log_ok "SSH hardened and restarted"
    else
        log_warn "SSH config validation failed — restoring backup"
        cp "$backup" "$sshd_config"
    fi
}

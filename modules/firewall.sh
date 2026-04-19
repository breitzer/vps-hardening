#!/usr/bin/env bash
# UFW firewall module

harden_firewall() {
    log_info "Configuring firewall (ufw)..."

    if [[ "$DRY_RUN" == "true" ]]; then
        log_dry "Would install ufw if missing"
        log_dry "Would set default deny incoming, allow outgoing"
        log_dry "Would allow ports: ${SSH_PORT}, 80, 443"
        return 0
    fi

    if ! command -v ufw &>/dev/null; then
        apt-get install -y -q ufw
    fi

    # Disable first to reset rules cleanly
    ufw --force disable &>/dev/null

    ufw default deny incoming
    ufw default allow outgoing

    # SSH — use configured port
    ufw allow "${SSH_PORT}/tcp" comment "SSH"

    # Web traffic
    ufw allow 80/tcp  comment "HTTP"
    ufw allow 443/tcp comment "HTTPS"

    # Enable
    ufw --force enable
    log_ok "UFW enabled — allowed ports: ${SSH_PORT} (SSH), 80 (HTTP), 443 (HTTPS)"
    ufw status numbered | grep -v "^$" | head -20
}

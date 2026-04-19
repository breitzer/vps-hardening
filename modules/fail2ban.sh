#!/usr/bin/env bash
# fail2ban module

harden_fail2ban() {
    log_info "Installing and configuring fail2ban..."

    if [[ "$DRY_RUN" == "true" ]]; then
        log_dry "Would install fail2ban"
        log_dry "Would configure sshd jail (maxretry=3, bantime=1h)"
        log_dry "Would configure recidive jail (repeat offenders: bantime=1week)"
        [[ "$NGINX_DETECTED" == "true" ]] && log_dry "Would configure nginx-http-auth jail"
        return 0
    fi

    if ! command -v fail2ban-server &>/dev/null; then
        apt-get install -y -q fail2ban
    fi

    cat > /etc/fail2ban/jail.local << EOF
[DEFAULT]
bantime  = 1h
findtime = 10m
maxretry = 3
backend  = systemd

# Ignore private networks
ignoreip = 127.0.0.1/8 ::1 10.0.0.0/8 172.16.0.0/12 192.168.0.0/16

[sshd]
enabled  = true
port     = ${SSH_PORT}
maxretry = 3
bantime  = 2h
findtime = 10m

[recidive]
enabled  = true
logpath  = /var/log/fail2ban.log
banaction = %(banaction_allports)s
bantime  = 1w
findtime = 1d
maxretry = 3
EOF

    # nginx jails if nginx is installed
    if [[ "$NGINX_DETECTED" == "true" ]]; then
        cat >> /etc/fail2ban/jail.local << 'EOF'

[nginx-http-auth]
enabled  = true
maxretry = 5
bantime  = 30m

[nginx-botsearch]
enabled  = true
maxretry = 2
bantime  = 1h
port     = http,https
logpath  = %(nginx_error_log)s

[nginx-bad-request]
enabled  = true
maxretry = 10
bantime  = 1h
port     = http,https
EOF
    fi

    systemctl enable fail2ban
    systemctl restart fail2ban
    log_ok "fail2ban configured and started"
    log_ok "  sshd jail: maxretry=3, bantime=2h"
    log_ok "  recidive jail: repeat offenders banned for 1 week"
    [[ "$NGINX_DETECTED" == "true" ]] && log_ok "  nginx jails enabled"
}

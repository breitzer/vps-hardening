#!/usr/bin/env bash
# nginx hardening module — sourced by harden.sh

SECURITY_SNIPPET="/etc/nginx/snippets/security-headers.conf"
NGINX_CONF_D="/etc/nginx/conf.d/vps-hardening.conf"

if ! command -v nginx &>/dev/null; then
    if [[ "${RUN_NGINX}" == "true" ]]; then
        run_cmd apt-get install -y -q nginx; ok "nginx installed"
    else
        warn "nginx not found — skipping"; return
    fi
fi

[[ "${DRY_RUN}" != "true" ]] && mkdir -p /etc/nginx/snippets

# Security headers snippet
info "Writing security headers snippet..."
SNIPPET=$(cat <<'EOF'
# /etc/nginx/snippets/security-headers.conf
# Add to server {} blocks: include snippets/security-headers.conf;

add_header X-Frame-Options              "SAMEORIGIN"                              always;
add_header X-Content-Type-Options       "nosniff"                                 always;
add_header X-XSS-Protection             "1; mode=block"                           always;
add_header Referrer-Policy              "strict-origin-when-cross-origin"         always;
add_header Permissions-Policy           "camera=(), microphone=(), geolocation=()" always;
# Uncomment HSTS only after confirming HTTPS works:
# add_header Strict-Transport-Security  "max-age=31536000; includeSubDomains; preload" always;
EOF
)

if [[ "${DRY_RUN}" == "true" ]]; then
    dry_run_notice "Would write ${SECURITY_SNIPPET}"
else
    echo "${SNIPPET}" > "${SECURITY_SNIPPET}"
    chmod 644 "${SECURITY_SNIPPET}"
    ok "Security headers snippet: ${SECURITY_SNIPPET}"
fi

# Global nginx hardening
info "Writing global nginx config..."
GLOBAL=$(cat <<'EOF'
# /etc/nginx/conf.d/vps-hardening.conf
server_tokens off;
client_max_body_size    16m;
client_body_timeout     12s;
client_header_timeout   12s;
keepalive_timeout       15s;
send_timeout            10s;
client_body_buffer_size   16k;
client_header_buffer_size  1k;
large_client_header_buffers 4 8k;
EOF
)

if [[ "${DRY_RUN}" == "true" ]]; then
    dry_run_notice "Would write ${NGINX_CONF_D}"
else
    echo "${GLOBAL}" > "${NGINX_CONF_D}"
    chmod 644 "${NGINX_CONF_D}"

    if nginx -t 2>/dev/null; then
        systemctl reload nginx
        ok "nginx reloaded with hardened configuration"
    else
        error "nginx config test failed — removing hardening files"
        rm -f "${SECURITY_SNIPPET}" "${NGINX_CONF_D}"
        warn "nginx is unchanged — fix config and re-run with --nginx"
        return
    fi
fi

echo ""
info "nginx next steps:"
echo "  1. Add to each server {} block: include snippets/security-headers.conf;"
echo "  2. After confirming HTTPS works, uncomment HSTS in ${SECURITY_SNIPPET}"

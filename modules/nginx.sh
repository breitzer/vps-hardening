#!/usr/bin/env bash
# nginx security headers module

harden_nginx() {
    log_info "Applying nginx security hardening..."

    if [[ "$DRY_RUN" == "true" ]]; then
        log_dry "Would add security headers snippet to /etc/nginx/snippets/security-headers.conf"
        log_dry "Would disable server_tokens"
        return 0
    fi

    if ! command -v nginx &>/dev/null; then
        log_warn "nginx not found — skipping nginx hardening"
        return 0
    fi

    mkdir -p /etc/nginx/snippets

    cat > /etc/nginx/snippets/security-headers.conf << 'EOF'
# Security headers — include this in your server {} blocks:
# include snippets/security-headers.conf;

server_tokens off;

add_header X-Frame-Options              "SAMEORIGIN"                            always;
add_header X-Content-Type-Options       "nosniff"                               always;
add_header X-XSS-Protection             "1; mode=block"                         always;
add_header Referrer-Policy              "strict-origin-when-cross-origin"       always;
add_header Permissions-Policy          "geolocation=(), microphone=(), camera=()" always;
add_header Strict-Transport-Security    "max-age=31536000; includeSubDomains; preload" always;
add_header Content-Security-Policy     "default-src 'self'; script-src 'self' 'unsafe-inline'; style-src 'self' 'unsafe-inline';" always;

# Hide nginx version in error pages
more_clear_headers Server;
EOF

    # Patch nginx.conf: set server_tokens off globally
    if grep -q "server_tokens" /etc/nginx/nginx.conf; then
        sed -i 's/server_tokens.*/server_tokens off;/' /etc/nginx/nginx.conf
    else
        sed -i '/http {/a\\tserver_tokens off;' /etc/nginx/nginx.conf
    fi

    # Add client body limits
    if ! grep -q "client_max_body_size" /etc/nginx/nginx.conf; then
        sed -i '/http {/a\\tclient_max_body_size 10m;\n\tclient_body_timeout 12;\n\tclient_header_timeout 12;\n\tkeepalive_timeout 15;\n\tsend_timeout 10;' /etc/nginx/nginx.conf
    fi

    if nginx -t 2>/dev/null; then
        systemctl reload nginx
        log_ok "nginx security headers configured"
        log_ok "  Snippet: /etc/nginx/snippets/security-headers.conf"
        log_ok "  Add to server blocks: include snippets/security-headers.conf;"
    else
        log_warn "nginx config test failed — check /etc/nginx/nginx.conf manually"
    fi
}

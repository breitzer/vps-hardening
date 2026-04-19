#!/usr/bin/env bash
# =============================================================================
# vps-hardening — harden.sh
# One-script VPS hardening for Ubuntu 22.04/24.04 and Debian 12
# Author: breitzer | https://github.com/breitzer/vps-hardening
# =============================================================================

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LOG_FILE="/var/log/vps-hardening.log"
MODULES_DIR="${SCRIPT_DIR}/modules"

RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'
CYAN='\033[0;36m'; BOLD='\033[1m'; RESET='\033[0m'

SKIP_SSH=false; SKIP_FIREWALL=false; SKIP_FAIL2BAN=false
RUN_NGINX=false; DRY_RUN=false
export SSH_PORT=22; export NGINX_PRESENT=false; export DRY_RUN

log()   { local ts; ts="$(date '+%Y-%m-%d %H:%M:%S')"; echo "${ts} [$1] ${*:2}" >> "${LOG_FILE}"; }
info()  { echo -e "${CYAN}[INFO]${RESET}  $*"; log "INFO"  "$*"; }
ok()    { echo -e "${GREEN}[OK]${RESET}    $*"; log "OK"    "$*"; }
warn()  { echo -e "${YELLOW}[WARN]${RESET}  $*"; log "WARN"  "$*"; }
error() { echo -e "${RED}[ERROR]${RESET} $*" >&2; log "ERROR" "$*"; }
die()   { error "$*"; exit 1; }
dry_run_notice() { echo -e "${YELLOW}[DRY-RUN]${RESET} $*"; log "DRY-RUN" "$*"; }

run_cmd() {
    if [[ "${DRY_RUN}" == "true" ]]; then
        dry_run_notice "Would run: $*"
    else
        "$@"
    fi
}

usage() {
    cat <<EOF
${BOLD}vps-hardening${RESET} — harden a fresh Ubuntu 22.04/24.04 or Debian 12 VPS

${BOLD}USAGE${RESET}
    sudo bash harden.sh [OPTIONS]

${BOLD}OPTIONS${RESET}
    --skip-ssh          Skip SSH hardening module
    --skip-firewall     Skip UFW firewall module
    --skip-fail2ban     Skip fail2ban module
    --nginx             Force-run nginx hardening (auto-detected if nginx present)
    --dry-run           Show what would be done without making any changes
    -h, --help          Show this help message

${BOLD}EXAMPLES${RESET}
    sudo bash harden.sh
    sudo bash harden.sh --dry-run
    sudo bash harden.sh --skip-ssh --nginx
EOF
}

parse_args() {
    while [[ $# -gt 0 ]]; do
        case "$1" in
            --skip-ssh)       SKIP_SSH=true ;;
            --skip-firewall)  SKIP_FIREWALL=true ;;
            --skip-fail2ban)  SKIP_FAIL2BAN=true ;;
            --nginx)          RUN_NGINX=true ;;
            --dry-run)        DRY_RUN=true ;;
            -h|--help)        usage; exit 0 ;;
            *)                die "Unknown option: $1. Use --help for usage." ;;
        esac
        shift
    done
    export DRY_RUN SKIP_SSH SKIP_FIREWALL SKIP_FAIL2BAN RUN_NGINX
}

check_root() {
    [[ "${EUID}" -ne 0 ]] && die "Run as root: sudo bash harden.sh"
    ok "Running as root"
}

detect_os() {
    [[ ! -f /etc/os-release ]] && die "Cannot detect OS: /etc/os-release not found"
    # shellcheck source=/dev/null
    source /etc/os-release
    OS_ID="${ID:-unknown}"; OS_VERSION_ID="${VERSION_ID:-unknown}"; OS_PRETTY="${PRETTY_NAME:-${ID} ${VERSION_ID}}"
    case "${OS_ID}" in
        ubuntu) ok "Detected OS: ${OS_PRETTY}" ;;
        debian) ok "Detected OS: ${OS_PRETTY}" ;;
        *) die "Unsupported OS: ${OS_PRETTY}. Supported: Ubuntu 22.04/24.04, Debian 12." ;;
    esac
    export OS_ID OS_VERSION_ID OS_PRETTY
}

setup_logging() {
    touch "${LOG_FILE}" 2>/dev/null || { LOG_FILE="/tmp/vps-hardening.log"; touch "${LOG_FILE}"; }
    chmod 600 "${LOG_FILE}"
    log "INFO" "============================================================"
    log "INFO" "vps-hardening started on $(hostname) (${OS_PRETTY})"
    log "INFO" "============================================================"
}

detect_nginx() {
    if command -v nginx &>/dev/null; then
        NGINX_PRESENT=true; ok "Nginx detected: $(nginx -v 2>&1)"
    else
        NGINX_PRESENT=false; info "Nginx not detected"
    fi
    export NGINX_PRESENT
}

run_module() {
    local name="$1"
    local module_file="${MODULES_DIR}/${name}.sh"
    [[ ! -f "${module_file}" ]] && { warn "Module not found: ${module_file} — skipping"; return; }
    echo ""
    echo -e "${BOLD}${CYAN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${RESET}"
    echo -e "${BOLD}  Module: ${name}${RESET}"
    echo -e "${BOLD}${CYAN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${RESET}"
    # shellcheck source=/dev/null
    source "${module_file}"
}

print_summary() {
    echo ""
    echo -e "${BOLD}${GREEN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${RESET}"
    echo -e "${BOLD}${GREEN}  Hardening Complete${RESET}"
    echo -e "${BOLD}${GREEN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${RESET}"
    echo ""
    echo -e "  Log file : ${LOG_FILE}"
    echo -e "  SSH port : ${SSH_PORT}"
    echo ""
    echo -e "${YELLOW}  Next steps:${RESET}"
    echo -e "  1. Open a NEW terminal and verify SSH login on port ${SSH_PORT} (keep this session open!)"
    echo -e "  2. Run: ufw status && fail2ban-client status"
    echo -e "  3. Review: cat ${LOG_FILE}"
    echo -e "  4. Reboot to apply all kernel parameter changes"
    [[ "${NGINX_PRESENT}" == "true" ]] && \
    echo -e "  5. Add to nginx server blocks: include snippets/security-headers.conf;"
    echo ""
    [[ "${DRY_RUN}" == "true" ]] && echo -e "${YELLOW}  [DRY-RUN] No changes were made.${RESET}\n"
    log "INFO" "Hardening complete. SSH_PORT=${SSH_PORT}"
}

main() {
    parse_args "$@"
    echo ""
    echo -e "${BOLD}${CYAN}╔════════════════════════════════════════════════════╗${RESET}"
    echo -e "${BOLD}${CYAN}║           vps-hardening  by breitzer              ║${RESET}"
    echo -e "${BOLD}${CYAN}╚════════════════════════════════════════════════════╝${RESET}"
    echo ""
    [[ "${DRY_RUN}" == "true" ]] && echo -e "${YELLOW}  DRY-RUN MODE — no changes will be made${RESET}\n"

    check_root
    detect_os
    setup_logging
    detect_nginx

    run_module "system"
    run_module "swap"

    [[ "${SKIP_SSH}"      == "true" ]] && warn "Skipping SSH module (--skip-ssh)"      || run_module "ssh"
    [[ "${SKIP_FIREWALL}" == "true" ]] && warn "Skipping firewall (--skip-firewall)"   || run_module "firewall"
    [[ "${SKIP_FAIL2BAN}" == "true" ]] && warn "Skipping fail2ban (--skip-fail2ban)"  || run_module "fail2ban"

    if [[ "${NGINX_PRESENT}" == "true" || "${RUN_NGINX}" == "true" ]]; then
        run_module "nginx"
    else
        info "Skipping nginx module (use --nginx to force)"
    fi

    print_summary
}

main "$@"

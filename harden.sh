#!/usr/bin/env bash
# =============================================================================
# vps-hardening — one-script VPS security hardening
# Supports Ubuntu 22.04 / 24.04 and Debian 12
#
# Author  : breitzer
# GitHub  : https://github.com/breitzer/vps-hardening
# =============================================================================
set -euo pipefail

# ── Colors ────────────────────────────────────────────────────────────────────
RED='\033[1;31m'; YELLOW='\033[0;33m'; GREEN='\033[0;32m'
CYAN='\033[0;36m'; GRAY='\033[0;90m'; BOLD='\033[1m'; RESET='\033[0m'

LOG_FILE="/var/log/vps-hardening.log"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# ── Defaults ──────────────────────────────────────────────────────────────────
DRY_RUN=false
SKIP_SSH=false
SKIP_FIREWALL=false
SKIP_FAIL2BAN=false
SKIP_SYSTEM=false
SKIP_SWAP=false
WITH_NGINX=false
SKIP_PWAUTH=false
SSH_PORT=22
NGINX_DETECTED=false

# ── Logging ───────────────────────────────────────────────────────────────────
log_ok()   { echo -e "${GREEN}[OK]${RESET}   $*" | tee -a "$LOG_FILE"; }
log_info() { echo -e "${CYAN}[INFO]${RESET} $*" | tee -a "$LOG_FILE"; }
log_warn() { echo -e "${YELLOW}[WARN]${RESET} $*" | tee -a "$LOG_FILE"; }
log_err()  { echo -e "${RED}[ERR]${RESET}  $*" | tee -a "$LOG_FILE" >&2; }
log_dry()  { echo -e "${GRAY}[DRY]${RESET}  $*"; }

# ── Parse arguments ───────────────────────────────────────────────────────────
usage() {
    cat << EOF
${BOLD}vps-hardening${RESET} — production VPS security hardening

${BOLD}Usage:${RESET}
  sudo bash harden.sh [options]

${BOLD}Options:${RESET}
  --dry-run          Show what would be done without making changes
  --skip-ssh         Skip SSH hardening
  --skip-firewall    Skip UFW firewall setup
  --skip-fail2ban    Skip fail2ban installation
  --skip-system      Skip kernel/sysctl/system hardening
  --skip-swap        Skip swap setup
  --nginx            Also harden nginx (auto-detected if installed)
  --ssh-port PORT    SSH port to allow in firewall (default: 22)
  --no-pwdisable     Skip disabling password authentication
  --help             Show this help

${BOLD}Examples:${RESET}
  sudo bash harden.sh
  sudo bash harden.sh --dry-run
  sudo bash harden.sh --skip-swap --nginx
  sudo bash harden.sh --ssh-port 2222
EOF
    exit 0
}

while [[ $# -gt 0 ]]; do
    case $1 in
        --dry-run)       DRY_RUN=true       ;;
        --skip-ssh)      SKIP_SSH=true      ;;
        --skip-firewall) SKIP_FIREWALL=true ;;
        --skip-fail2ban) SKIP_FAIL2BAN=true ;;
        --skip-system)   SKIP_SYSTEM=true   ;;
        --skip-swap)     SKIP_SWAP=true     ;;
        --nginx)         WITH_NGINX=true    ;;
        --no-pwdisable)  SKIP_PWAUTH=true   ;;
        --ssh-port)      SSH_PORT="$2"; shift ;;
        --help|-h)       usage ;;
        *) log_err "Unknown option: $1"; usage ;;
    esac
    shift
done

# ── Checks ────────────────────────────────────────────────────────────────────
[[ "$EUID" -ne 0 ]] && { log_err "Run as root: sudo bash harden.sh"; exit 1; }

# Detect OS
if [[ -f /etc/os-release ]]; then
    source /etc/os-release
    OS_ID="$ID"
    OS_VERSION="$VERSION_ID"
else
    log_err "Cannot detect OS. Only Ubuntu/Debian supported."
    exit 1
fi

if [[ ! "$OS_ID" =~ ^(ubuntu|debian)$ ]]; then
    log_err "Unsupported OS: $OS_ID. Only Ubuntu and Debian are supported."
    exit 1
fi

# Detect nginx
command -v nginx &>/dev/null && NGINX_DETECTED=true
[[ "$WITH_NGINX" == "true" ]] && NGINX_DETECTED=true

# ── Load modules ──────────────────────────────────────────────────────────────
for module in ssh firewall fail2ban system nginx swap; do
    # shellcheck source=/dev/null
    source "${SCRIPT_DIR}/modules/${module}.sh"
done

# ── Banner ────────────────────────────────────────────────────────────────────
mkdir -p "$(dirname "$LOG_FILE")"
touch "$LOG_FILE"

echo ""
echo -e "${BOLD}════════════════════════════════════════════${RESET}"
echo -e "${BOLD}  VPS Hardening Script${RESET}"
echo -e "${BOLD}════════════════════════════════════════════${RESET}"
echo -e "  OS      : ${OS_ID} ${OS_VERSION}"
echo -e "  SSH Port: ${SSH_PORT}"
echo -e "  nginx   : ${NGINX_DETECTED}"
echo -e "  Dry run : ${DRY_RUN}"
echo -e "  Log     : ${LOG_FILE}"
echo ""

if [[ "$DRY_RUN" == "true" ]]; then
    echo -e "${YELLOW}  DRY RUN MODE — no changes will be made${RESET}"
    echo ""
fi

START=$(date +%s)

# ── Run modules ───────────────────────────────────────────────────────────────
[[ "$SKIP_SWAP"     != "true" ]] && setup_swap
[[ "$SKIP_SYSTEM"   != "true" ]] && harden_system
[[ "$SKIP_FIREWALL" != "true" ]] && harden_firewall
[[ "$SKIP_FAIL2BAN" != "true" ]] && harden_fail2ban
[[ "$SKIP_SSH"      != "true" ]] && harden_ssh
[[ "$NGINX_DETECTED" == "true" ]] && harden_nginx

# ── Summary ───────────────────────────────────────────────────────────────────
END=$(date +%s)
ELAPSED=$((END - START))

echo ""
echo -e "${BOLD}════════════════════════════════════════════${RESET}"
echo -e "${GREEN}${BOLD}  Hardening complete in ${ELAPSED}s${RESET}"
echo -e "${BOLD}════════════════════════════════════════════${RESET}"
echo ""
echo -e "${BOLD}  What was applied:${RESET}"
[[ "$SKIP_SWAP"     != "true" ]] && echo -e "  ${GREEN}✓${RESET} Swap (2G, swappiness=10)"
[[ "$SKIP_SYSTEM"   != "true" ]] && echo -e "  ${GREEN}✓${RESET} Kernel parameters (sysctl)"
[[ "$SKIP_SYSTEM"   != "true" ]] && echo -e "  ${GREEN}✓${RESET} Automatic security updates"
[[ "$SKIP_FIREWALL" != "true" ]] && echo -e "  ${GREEN}✓${RESET} UFW firewall (allow SSH:${SSH_PORT}, 80, 443)"
[[ "$SKIP_FAIL2BAN" != "true" ]] && echo -e "  ${GREEN}✓${RESET} fail2ban (SSH + recidive jails)"
[[ "$SKIP_SSH"      != "true" ]] && echo -e "  ${GREEN}✓${RESET} SSH hardening"
[[ "$NGINX_DETECTED" == "true" ]] && echo -e "  ${GREEN}✓${RESET} nginx security headers"
echo ""
echo -e "${BOLD}  Next steps:${RESET}"
echo -e "  1. Verify SSH still works in a new terminal before closing this one"
echo -e "  2. Check UFW status: ${CYAN}ufw status${RESET}"
echo -e "  3. Check fail2ban:   ${CYAN}fail2ban-client status${RESET}"
echo -e "  4. Full log:         ${CYAN}cat ${LOG_FILE}${RESET}"
[[ "$NGINX_DETECTED" == "true" ]] && \
echo -e "  5. Add to nginx server blocks: ${CYAN}include snippets/security-headers.conf;${RESET}"
echo ""

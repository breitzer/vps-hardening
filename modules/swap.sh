#!/usr/bin/env bash
# Swap setup module — sourced by harden.sh

SWAPFILE="/swapfile"
SWAP_SIZE="2G"

# Skip if swap already exists
if swapon --show | grep -q .; then
    ok "Swap already configured — skipping"
    swapon --show; return
fi

# Skip on OpenVZ (swapfiles not supported)
if [[ -f /proc/user_beancounters ]]; then
    warn "OpenVZ container detected — swap files not supported, skipping"
    return
fi

# Check disk space (need at least 2.5G)
AVAILABLE_KB=$(df / --output=avail | tail -1)
if (( AVAILABLE_KB < 2621440 )); then
    warn "Less than 2.5G free on / — skipping swap creation"
    return
fi

info "Creating ${SWAP_SIZE} swap file at ${SWAPFILE}..."

if [[ "${DRY_RUN}" == "true" ]]; then
    dry_run_notice "Would create ${SWAP_SIZE} swapfile, set swappiness=10"
    return
fi

# Create with fallocate (fast) or dd (fallback)
if fallocate -l "${SWAP_SIZE}" "${SWAPFILE}" 2>/dev/null; then
    ok "Swap file created with fallocate"
elif dd if=/dev/zero of="${SWAPFILE}" bs=1M count=2048 status=none; then
    ok "Swap file created with dd"
else
    error "Failed to create swap file"; return
fi

chmod 600 "${SWAPFILE}"
mkswap "${SWAPFILE}" &>/dev/null
swapon "${SWAPFILE}"
ok "Swap enabled"

grep -q "${SWAPFILE}" /etc/fstab || echo "${SWAPFILE} none swap sw 0 0" >> /etc/fstab
ok "Swap added to /etc/fstab"

# Swappiness and cache pressure
grep -q "^vm.swappiness" /etc/sysctl.conf \
    && sed -i "s|^vm.swappiness.*|vm.swappiness=10|" /etc/sysctl.conf \
    || echo "vm.swappiness=10" >> /etc/sysctl.conf
sysctl -w vm.swappiness=10 > /dev/null

grep -q "^vm.vfs_cache_pressure" /etc/sysctl.conf \
    && sed -i "s|^vm.vfs_cache_pressure.*|vm.vfs_cache_pressure=50|" /etc/sysctl.conf \
    || echo "vm.vfs_cache_pressure=50" >> /etc/sysctl.conf
sysctl -w vm.vfs_cache_pressure=50 > /dev/null

ok "Swap: ${SWAP_SIZE}, swappiness=10, vfs_cache_pressure=50"
free -h

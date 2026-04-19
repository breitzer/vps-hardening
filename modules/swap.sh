#!/usr/bin/env bash
# Swap setup module

setup_swap() {
    log_info "Configuring swap..."

    if [[ "$DRY_RUN" == "true" ]]; then
        log_dry "Would create 2G swapfile at /swapfile if none exists"
        log_dry "Would set swappiness=10"
        return 0
    fi

    # Skip if swap already exists
    if swapon --show | grep -q .; then
        log_ok "Swap already configured — skipping"
        swapon --show
        return 0
    fi

    local swapfile="/swapfile"
    local size="2G"

    log_info "Creating ${size} swapfile at ${swapfile}..."
    fallocate -l "$size" "$swapfile" 2>/dev/null || dd if=/dev/zero of="$swapfile" bs=1M count=2048 status=none
    chmod 600 "$swapfile"
    mkswap "$swapfile" &>/dev/null
    swapon "$swapfile"

    # Persist across reboots
    if ! grep -q "$swapfile" /etc/fstab; then
        echo "${swapfile} none swap sw 0 0" >> /etc/fstab
    fi

    # Reduce swappiness (better for servers)
    if grep -q "vm.swappiness" /etc/sysctl.conf; then
        sed -i 's/vm.swappiness.*/vm.swappiness=10/' /etc/sysctl.conf
    else
        echo "vm.swappiness=10" >> /etc/sysctl.conf
    fi
    sysctl vm.swappiness=10 &>/dev/null

    log_ok "Swap created: ${size} at ${swapfile}, swappiness=10"
}

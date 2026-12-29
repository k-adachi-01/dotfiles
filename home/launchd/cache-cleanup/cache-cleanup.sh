#!/bin/bash
set -euo pipefail

PATH="/run/current-system/sw/bin:/nix/var/nix/profiles/default/bin:/opt/homebrew/bin:/usr/bin:/bin:/usr/sbin:/sbin"

log() {
  printf '[%s] %s\n' "$(date '+%Y-%m-%d %H:%M:%S')" "$*"
}

main() {
  log "Starting weekly cache cleanup"

  # User-level Nix profile generations older than 14 days
  # (system generations are pruned by the root nix-gc daemon).
  if command -v nix-collect-garbage >/dev/null 2>&1; then
    log "Pruning user Nix generations (>14d)"
    nix-collect-garbage --delete-older-than 14d || true
  fi

  # Prune unreferenced uv cache entries; skip if uv is actively running.
  if command -v uv >/dev/null 2>&1; then
    if pgrep -x uv >/dev/null 2>&1; then
      log "Skipping uv cache prune (uv process is running)"
    else
      log "Pruning uv cache"
      uv cache prune --force || true
    fi
  fi

  # Prune unreferenced pnpm store packages.
  if command -v pnpm >/dev/null 2>&1; then
    log "Pruning pnpm store"
    pnpm store prune || true
  fi

  # Remove outdated Homebrew downloads and stale lockfiles.
  if command -v brew >/dev/null 2>&1; then
    log "Cleaning Homebrew cache"
    brew cleanup -s || true
  fi

  # Remove app auto-updater leftover caches older than 1 day.
  local caches_dir="${HOME}/Library/Caches"
  if [[ -d "$caches_dir" ]]; then
    log "Removing stale app updater caches"
    find "$caches_dir" -maxdepth 1 -mindepth 1 \
      \( -name '*.ShipIt' -o -name '*-updater' \) \
      -mtime +1 \
      -exec rm -rf {} + 2>/dev/null || true
  fi

  log "Finished weekly cache cleanup"
}

main "$@"

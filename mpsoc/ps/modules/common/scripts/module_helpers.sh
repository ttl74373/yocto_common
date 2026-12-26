# Shared host helpers for PS modules.

mpsoc_module_ssh_run() {
  local module_name="${1:?module name required}"
  local label="${2:-${module_name}}"
  shift 2 || true
  mpsoc_select_target "${1:-}" || return 1
  mpsoc_require_cmd ssh || return 1
  local target="${MPSOC_TARGET}"
  shift || true
  local remote_cmd="${module_name}"
  local arg quoted
  for arg in "$@"; do
    printf -v quoted '%q' "${arg}"
    remote_cmd="${remote_cmd} ${quoted}"
  done
  local board_addr
  board_addr=$(mpsoc_board_addr)
  mpsoc_log ">>> Running ${label} on ${MPSOC_BOARD_USER}@${board_addr}..."
  mpsoc_log "    Remote command: ${remote_cmd}"
  ssh "${MPSOC_BOARD_USER}@${board_addr}" "${remote_cmd}"
}

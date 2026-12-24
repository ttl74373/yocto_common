mpsoc_webserver_url() {
  printf 'http://%s:%s/\n' "${MPSOC_BOARD_IP}" "${MPSOC_WEBSERVER_PORT:-8080}"
}

mpsoc_webserver_run() {
  mpsoc_select_target "${1:-}" || return 1
  local url
  url=$(mpsoc_webserver_url)
  local restart=0 open_browser=0
  shift || true
  while [ "$#" -gt 0 ]; do
    case "$1" in
      --restart) restart=1 ;;
      --open) open_browser=1 ;;
      -h|--help)
        cat <<'EOF'
Usage: mpsoc_webserver [target] [--restart] [--open]

Print the example_vhdl_module register GUI URL for the board.
  --restart   Restart mpsoc-webserver.service on the board over SSH first
  --open      Open the URL with xdg-open on the host
EOF
        return 0
        ;;
      *)
        mpsoc_err "Unknown option: $1"
        return 2
        ;;
    esac
    shift
  done

  if [ "${restart}" = "1" ]; then
    mpsoc_webserver_restart_run "${MPSOC_TARGET}" || return 1
  fi

  mpsoc_log ">>> example_vhdl_module webserver: ${url}"
  mpsoc_log "    On the board: /usr/bin/mpsoc-webserver --port ${MPSOC_WEBSERVER_PORT:-8080}"
  mpsoc_log "    Service:      systemctl status mpsoc-webserver"
  if [ "${open_browser}" = "1" ]; then
    if command -v xdg-open >/dev/null 2>&1; then
      xdg-open "${url}" >/dev/null 2>&1 || true
    else
      mpsoc_warn "xdg-open not found; open ${url} in a browser manually."
    fi
  fi
}

mpsoc_webserver_restart_run() {
  mpsoc_select_target "${1:-}" || return 1
  mpsoc_require_cmd ssh || return 1
  mpsoc_log ">>> Restarting mpsoc-webserver on ${MPSOC_BOARD_USER}@${MPSOC_BOARD_IP}..."
  ssh "${MPSOC_BOARD_USER}@${MPSOC_BOARD_IP}" \
    "systemctl restart mpsoc-webserver && systemctl --no-pager --lines=1 status mpsoc-webserver"
}

mpsoc_webserver_test_run() {
  mpsoc_select_target "${1:-}" || return 1
  mpsoc_require_cmd ssh || return 1
  local remote_cmd
  remote_cmd="test-example-vhdl-module --base ${MPSOC_AXI_LITE_BASE} --count ${MPSOC_AXI_LITE_REG_COUNT:-8}"
  mpsoc_log ">>> Testing example_vhdl_module registers on ${MPSOC_BOARD_USER}@${MPSOC_BOARD_IP}..."
  mpsoc_log "    Remote command: ${remote_cmd}"
  ssh "${MPSOC_BOARD_USER}@${MPSOC_BOARD_IP}" "${remote_cmd}"
}

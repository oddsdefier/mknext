#!/usr/bin/env bash

run_add() {
  local backend=${1:-}
  if [[ -z "$backend" ]]; then
    log_error 'add requires a backend name (supported: supabase, firebase, convex, neon-drizzle)'
    return 2
  fi
  case "$backend" in
    --help|-h)
      print_help
      return 0
      ;;
  esac
  shift
  MKNEXT_ADD_DRY_RUN=0
  MKNEXT_ADD_YES=0
  MKNEXT_ADD_AGENT=none
  MKNEXT_ADD_SET_AGENT=0
  while (($# > 0)); do
    case "$1" in
      --agent)
        (($# >= 2)) || { log_error '--agent needs a value'; return 2; }
        mknext_is_valid_agent "$2" || {
          log_error "unsupported agent: $2 (supported: claude, codex, agy, none)"
          return 2
        }
        MKNEXT_ADD_AGENT=$2
        MKNEXT_ADD_SET_AGENT=1
        shift 2
        ;;
      --dry-run) MKNEXT_ADD_DRY_RUN=1; shift ;;
      --yes|-y) MKNEXT_ADD_YES=1; shift ;;
      --no-color) MKNEXT_NO_COLOR=1; shift ;;
      --quiet) MKNEXT_QUIET=1; shift ;;
      --help|-h) print_help; return 0 ;;
      *) log_error "unknown option: $1"; return 2 ;;
    esac
  done
  if [[ "$backend" != none ]] && mknext_is_valid_backend "$backend"; then
    run_add_backend "$backend"
  else
    log_error "unknown backend: $backend (supported: supabase, firebase, convex, neon-drizzle)"
    return 2
  fi
}

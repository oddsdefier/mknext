#!/usr/bin/env bash

run_add() {
  local addon=${1:-}
  if [[ -z "$addon" ]]; then
    log_error 'add requires an addon name (supported: supabase)'
    return 2
  fi
  shift
  MKNEXT_ADD_DRY_RUN=0
  while (($# > 0)); do
    case "$1" in
      --dry-run) MKNEXT_ADD_DRY_RUN=1; shift ;;
      --no-color) MKNEXT_NO_COLOR=1; shift ;;
      --quiet) MKNEXT_QUIET=1; shift ;;
      --help|-h) print_help; return 0 ;;
      *) log_error "unknown option: $1"; return 2 ;;
    esac
  done
  case "$addon" in
    supabase) run_add_supabase ;;
    *)
      log_error "unknown addon: $addon (supported: supabase)"
      return 2
      ;;
  esac
}

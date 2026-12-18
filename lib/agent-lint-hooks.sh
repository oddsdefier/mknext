#!/usr/bin/env bash

install_agent_lint_hooks() {
  local target_dir=${1:-"$PWD"}
  local script_dest="$target_dir/scripts/lint-hook.mjs"

  if [[ -L "$target_dir/scripts" || -L "$script_dest" ]]; then
    log_error 'Skipped scripts/lint-hook.mjs: path cannot be a symbolic link'
  else
    mkdir -p "$target_dir/scripts"
    cp "$ROOT_DIR/templates/scripts/lint-hook.mjs" "$script_dest"
  fi

  local pi_dest="$target_dir/.pi/extensions/mknext-lint.js"
  if [[ -L "$target_dir/.pi" || -L "$target_dir/.pi/extensions" || -L "$pi_dest" ]]; then
    log_error 'Skipped .pi/extensions/mknext-lint.js: path cannot be a symbolic link'
  else
    mkdir -p "$target_dir/.pi/extensions"
    cp "$ROOT_DIR/templates/.pi/extensions/mknext-lint.js" "$pi_dest"
  fi

  node "$ROOT_DIR/lib/merge-agent-lint-hooks.mjs" --apply "$target_dir"
}

verify_agent_lint_hooks() {
  local target_dir=${1:-"$PWD"}
  node "$ROOT_DIR/lib/merge-agent-lint-hooks.mjs" --verify "$target_dir" >/dev/null
}

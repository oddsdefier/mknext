#!/usr/bin/env bash

MKNEXT_ADD_DRY_RUN=0
MKNEXT_ADD_BACKUP_DIR=''

add_assert_local_path() {
  local base_dir=$1
  local relative_path=$2
  local current=$base_dir
  local part
  local -a parts
  IFS='/' read -r -a parts <<<"$relative_path"
  for part in "${parts[@]}"; do
    [[ -n "$part" && "$part" != '.' ]] || continue
    [[ "$part" != '..' ]] || {
      log_error "addon path leaves project: $relative_path"
      return 1
    }
    current="$current/$part"
    [[ ! -L "$current" ]] || {
      log_error "addon refuses symbolic link: $relative_path"
      return 1
    }
  done
}

add_backup_file() {
  local base_dir=$1
  local file=$2
  add_assert_local_path "$base_dir" "$file"
  add_assert_local_path "$base_dir" .mknext-sync-backups
  if [[ -z "$MKNEXT_ADD_BACKUP_DIR" ]]; then
    mkdir -p "$base_dir/.mknext-sync-backups"
    MKNEXT_ADD_BACKUP_DIR=$(mktemp -d "$base_dir/.mknext-sync-backups/add-XXXXXX")
    : >"$MKNEXT_ADD_BACKUP_DIR/.files"
  fi
  if grep -Fxq -- "$file" "$MKNEXT_ADD_BACKUP_DIR/.files"; then
    return 0
  fi
  if [[ -e "$base_dir/$file" ]]; then
    mkdir -p "$MKNEXT_ADD_BACKUP_DIR/$(dirname "$file")"
    cp -R "$base_dir/$file" "$MKNEXT_ADD_BACKUP_DIR/$file"
  fi
  printf '%s\n' "$file" >>"$MKNEXT_ADD_BACKUP_DIR/.files"
}

add_restore() {
  local status=$1
  local base_dir=$2
  local file
  if ((status == 0)) || [[ -z "$MKNEXT_ADD_BACKUP_DIR" ]]; then
    return "$status"
  fi
  while IFS= read -r file; do
    add_assert_local_path "$base_dir" "$file" || return 1
    rm -rf "${base_dir:?}/${file:?}"
    if [[ -e "$MKNEXT_ADD_BACKUP_DIR/$file" ]]; then
      mkdir -p "$(dirname "$base_dir/$file")"
      cp -R "$MKNEXT_ADD_BACKUP_DIR/$file" "$base_dir/$file"
    fi
  done <"$MKNEXT_ADD_BACKUP_DIR/.files"
  log_error "add failed; restored project files from $MKNEXT_ADD_BACKUP_DIR"
  log_error 'Reinstall original dependencies if the installation changed them.'
  return "$status"
}

copy_supabase_addon_templates() {
  local target_dir=$1
  local dry_run=$2
  local track_backup=$3
  local src_root="$ROOT_DIR/templates/addons/supabase"
  local rel

  local -a managed_files=(
    '.github/workflows/supabase.yml'
  )
  local -a starter_files=(
    'lib/env.client.ts'
    'lib/env.server.ts'
    'lib/supabase/client.ts'
    'lib/supabase/server.ts'
    'lib/supabase/admin.ts'
    'proxy.ts'
    'supabase/migrations/00000000000000_prelude.sql'
    'scripts/ci/check-privileged-reachability.test.ts'
  )

  for rel in "${managed_files[@]}"; do
    add_assert_local_path "$target_dir" "$rel"
    if ((dry_run == 1)); then
      log_info "DRY RUN add supabase: $rel"
      continue
    fi
    if ((track_backup == 1)); then
      add_backup_file "$target_dir" "$rel"
    fi
    mkdir -p "$(dirname "$target_dir/$rel")"
    cp "$src_root/$rel" "$target_dir/$rel"
  done

  add_assert_local_path "$target_dir" docs/SUPABASE-SECURITY.md
  if ((dry_run == 1)); then
    log_info 'DRY RUN add supabase: docs/SUPABASE-SECURITY.md'
  else
    if ((track_backup == 1)); then
      add_backup_file "$target_dir" docs/SUPABASE-SECURITY.md
    fi
    mkdir -p "$target_dir/docs"
    cp "$ROOT_DIR/templates/docs/SUPABASE-SECURITY.md" "$target_dir/docs/SUPABASE-SECURITY.md"
  fi

  for rel in "${starter_files[@]}"; do
    add_assert_local_path "$target_dir" "$rel"
    if [[ -e "$target_dir/$rel" ]]; then
      continue
    fi
    if ((dry_run == 1)); then
      log_info "DRY RUN add supabase: $rel"
      continue
    fi
    if ((track_backup == 1)); then
      add_backup_file "$target_dir" "$rel"
    fi
    mkdir -p "$(dirname "$target_dir/$rel")"
    cp "$src_root/$rel" "$target_dir/$rel"
  done
}

run_add_supabase() (
  local target_dir=$PWD
  MKNEXT_ADD_BACKUP_DIR=''
  trap 'add_restore $? "$target_dir"' EXIT
  add_supabase_apply "$target_dir"
)

add_supabase_apply() {
  local target_dir=$1

  [[ -f "$target_dir/.mknext" ]] || {
    log_error '.mknext project marker is missing'
    return 1
  }
  [[ -f "$target_dir/package.json" ]] || {
    log_error 'package.json is missing'
    return 1
  }

  load_config

  if [[ -t 1 && "${MKNEXT_QUIET:-0}" -eq 0 ]]; then
    ui_banner
    log_step 'Adding Supabase starter, security checks, and DB CI workflow...'
  fi

  add_assert_local_path "$target_dir" package.json
  node --input-type=module - "$target_dir/package.json" <<'NODE'
import { readFile } from 'node:fs/promises';
const data = JSON.parse(await readFile(process.argv[2], 'utf8'));
if (data.packageManager && !data.packageManager.startsWith('pnpm@')) {
  throw new Error('add supabase supports pnpm projects');
}
NODE

  if ((MKNEXT_ADD_DRY_RUN == 1)); then
    copy_supabase_addon_templates "$target_dir" 1 0
    log_info 'DRY RUN add supabase: update package.json, knip.json, .env.example, and .mknext'
    log_info 'Dry run complete: no project files modified.'
    return 0
  fi

  local file
  for file in package.json pnpm-lock.yaml knip.json .env.example .mknext; do
    add_backup_file "$target_dir" "$file"
  done

  local workspace_file="$ROOT_DIR/templates/pnpm-workspace.yaml"
  if [[ -f "$target_dir/pnpm-workspace.yaml" ]]; then
    workspace_file="$target_dir/pnpm-workspace.yaml"
  fi
  load_resolved_versions \
    --workspace "$workspace_file" \
    --existing-package "$target_dir/package.json" \
    SERVER_ONLY_VERSION \
    "${MKNEXT_SUPABASE_VERSION_VARS[@]}"

  copy_supabase_addon_templates "$target_dir" 0 1
  node "$ROOT_DIR/lib/add-supabase.mjs" "$target_dir" "$ROOT_DIR"

  mknext_register_addon supabase
  mknext_write_marker_file "$target_dir/.mknext"

  (
    cd "$target_dir" || exit 1
    pnpm install --no-frozen-lockfile --no-prod
  )

  if [[ -x "$target_dir/node_modules/.bin/oxfmt" ]]; then
    local -a format_files=()
    while IFS= read -r file; do
      case "$file" in
        pnpm-lock.yaml|.env.example|.mknext|*.sql) continue ;;
        *.ts|*.js|*.mjs|*.json|*.md|*.yml|*.yaml)
          [[ ! -f "$target_dir/$file" ]] || format_files+=("$file")
          ;;
      esac
    done <"$MKNEXT_ADD_BACKUP_DIR/.files"
    if ((${#format_files[@]} > 0)); then
      (
        cd "$target_dir" || exit 1
        "$target_dir/node_modules/.bin/oxfmt" --write "${format_files[@]}" >/dev/null
      ) || {
        log_error 'project formatter failed while adding supabase'
        return 1
      }
    fi
  fi

  log_success 'Added Supabase starter, security checks, and CI workflow.'
  log_info 'Next: cp .env.example .env.local && pnpm exec supabase start'
}

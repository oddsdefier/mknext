#!/usr/bin/env bash

MKNEXT_SYNC_DRY_RUN=0
MKNEXT_SYNC_BACKUP_DIR=''
MKNEXT_SYNC_BACKED_UP=$'\n'

sync_assert_local_path() {
  local relative_path=$1
  local current=$PWD
  local part
  local -a parts
  IFS='/' read -r -a parts <<<"$relative_path"
  for part in "${parts[@]}"; do
    [[ -n "$part" && "$part" != '.' ]] || continue
    [[ "$part" != '..' ]] || {
      log_error "sync path leaves project: $relative_path"
      return 1
    }
    current="$current/$part"
    [[ ! -L "$current" ]] || {
      log_error "sync refuses symbolic link: $relative_path"
      return 1
    }
  done
}

sync_backup_file() {
  local file=$1 parent_dir
  if [[ "$MKNEXT_SYNC_BACKED_UP" == *$'\n'"$file"$'\n'* ]]; then
    return 0
  fi
  sync_assert_local_path "$file"
  if [[ -z "$MKNEXT_SYNC_BACKUP_DIR" ]]; then
    sync_assert_local_path .mknext-sync-backups
    [[ -d "$PWD/.mknext-sync-backups" ]] || mkdir -p "$PWD/.mknext-sync-backups"
    MKNEXT_SYNC_BACKUP_DIR=$(mktemp -d "$PWD/.mknext-sync-backups/sync-XXXXXX")
    : >"$MKNEXT_SYNC_BACKUP_DIR/.files"
  fi
  if [[ -e "$file" ]]; then
    if [[ "$file" == */* ]]; then
      parent_dir="$MKNEXT_SYNC_BACKUP_DIR/${file%/*}"
    else
      parent_dir="$MKNEXT_SYNC_BACKUP_DIR"
    fi
    [[ -d "$parent_dir" ]] || mkdir -p "$parent_dir"
    cp -R "$file" "$MKNEXT_SYNC_BACKUP_DIR/$file"
  fi
  MKNEXT_SYNC_BACKED_UP+="${file}"$'\n'
  printf '%s\n' "$file" >>"$MKNEXT_SYNC_BACKUP_DIR/.files"
}

sync_restore() {
  local status=$1 file
  if ((status == 0)) || [[ -z "$MKNEXT_SYNC_BACKUP_DIR" ]]; then return "$status"; fi
  while IFS= read -r file; do
    sync_assert_local_path "$file" || return 1
    rm -rf "${PWD:?}/${file:?}"
    if [[ -e "$MKNEXT_SYNC_BACKUP_DIR/$file" ]]; then
      mkdir -p "$(dirname "$PWD/$file")"
      cp -R "$MKNEXT_SYNC_BACKUP_DIR/$file" "$PWD/$file"
    fi
  done <"$MKNEXT_SYNC_BACKUP_DIR/.files"
  log_error "sync failed; restored project files from $MKNEXT_SYNC_BACKUP_DIR"
  log_error 'Reinstall original dependencies if the installation changed them.'
  return "$status"
}

run_sync() (
  MKNEXT_SYNC_BACKUP_DIR=''
  MKNEXT_SYNC_BACKED_UP=$'\n'
  trap 'sync_restore $?' EXIT
  sync_apply
)

sync_copy_template() {
  local relative_path=$1
  local destination="$PWD/$relative_path"
  local dest_dir=${destination%/*}

  if ((MKNEXT_SYNC_DRY_RUN == 1)); then
    sync_assert_local_path "$relative_path"
    log_info "DRY RUN sync: $relative_path"
    return 0
  fi

  sync_backup_file "$relative_path"
  [[ -d "$dest_dir" ]] || mkdir -p "$dest_dir"
  cp "$ROOT_DIR/templates/$relative_path" "$destination"
}

sync_copy_template_if_missing() {
  local relative_path=$1
  local destination="$PWD/$relative_path"
  local dest_dir=${destination%/*}

  sync_assert_local_path "$relative_path"
  if [[ -e "$destination" ]]; then
    return 0
  fi
  if ((MKNEXT_SYNC_DRY_RUN == 1)); then
    log_info "DRY RUN sync (add if missing): $relative_path"
    return 0
  fi

  sync_backup_file "$relative_path"
  [[ -d "$dest_dir" ]] || mkdir -p "$dest_dir"
  cp "$ROOT_DIR/templates/$relative_path" "$destination"
}

sync_prepare_knip_config() {
  local destination="$PWD/knip.json"
  sync_assert_local_path knip.json
  if [[ ! -f "$destination" ]]; then
    sync_copy_template knip.json
    return 0
  fi
  if ((MKNEXT_SYNC_DRY_RUN == 1)); then
    log_info 'DRY RUN sync: merge managed defaults into knip.json'
    return 0
  fi
  sync_backup_file knip.json
}

sync_write_marker() {
  if ((MKNEXT_SYNC_DRY_RUN == 1)); then
    log_info 'DRY RUN sync: .mknext'
    return 0
  fi
  sync_backup_file .mknext
  mknext_write_marker_file "$PWD/.mknext"
}

sync_vercel_config() {
  sync_copy_template vercel.json
  if ((MKNEXT_SYNC_DRY_RUN == 1)); then
    log_info "DRY RUN sync: set Vercel region to $MKNEXT_CONFIG_REGION"
    return 0
  fi
  sed -i.bak "s/__MKNEXT_REGION__/$MKNEXT_CONFIG_REGION/" "$PWD/vercel.json"
  rm -f "$PWD/vercel.json.bak"
}

sync_apply() {
  [[ -f .mknext ]] || {
    log_error '.mknext project marker is missing'
    return 1
  }
  [[ -f package.json ]] || {
    log_error 'package.json is missing'
    return 1
  }

  load_config

  if [[ -t 1 && "${MKNEXT_QUIET:-0}" -eq 0 ]]; then
    ui_banner
    log_step 'Synchronizing project files with mknext templates...'
  fi
  if ((MKNEXT_SYNC_DRY_RUN == 0)); then
    sync_assert_local_path package.json
    local file class_files
    class_files=$(node --input-type=module - "$PWD/package.json" "$ROOT_DIR/lib/class-utilities.mjs" <<'NODE'
import { readFile } from 'node:fs/promises';
import { pathToFileURL } from 'node:url';
const data = JSON.parse(await readFile(process.argv[2], 'utf8'));
if (data.packageManager && !data.packageManager.startsWith('pnpm@')) {
  throw new Error('sync supports pnpm projects; use migrate for npm lint tools');
}
const { classUtilityFiles } = await import(pathToFileURL(process.argv[3]));
process.stdout.write(classUtilityFiles.join('\n'));
NODE
    )
    for file in package.json pnpm-lock.yaml .mknext; do
      sync_backup_file "$file"
    done
    while IFS= read -r file; do
      sync_backup_file "$file"
    done <<<"$class_files"
  fi

  sync_copy_template oxlint.config.ts
  sync_copy_template oxlint.audit.config.ts
  sync_copy_template .oxfmtrc.json
  sync_copy_template_if_missing vitest.config.ts
  sync_copy_template_if_missing vitest.setup.ts
  sync_copy_template_if_missing vitest.server-only.ts
  sync_copy_template doctor.config.ts
  sync_prepare_knip_config
  sync_copy_template oxlint.complexity.config.ts

  if [[ -d "$ROOT_DIR/templates/tools/oxlint/anti-slop" ]]; then
    if ((MKNEXT_SYNC_DRY_RUN == 0)); then
      sync_assert_local_path tools/oxlint/anti-slop
      sync_backup_file tools/oxlint/anti-slop
      if [[ -d "$PWD/tools/oxlint/anti-slop" ]]; then
        rm -rf "$PWD/tools/oxlint/anti-slop"
      fi
      mkdir -p "$PWD/tools/oxlint"
      cp -R "$ROOT_DIR/templates/tools/oxlint/anti-slop" "$PWD/tools/oxlint/"
    else
      log_info 'DRY RUN sync: tools/oxlint/anti-slop'
    fi
  fi

  sync_copy_template scripts/git-hooks/config.sh
  sync_copy_template scripts/git-hooks/lib.sh
  sync_copy_template scripts/git-hooks/commit-msg.sh
  sync_copy_template scripts/git-hooks/pre-push.sh
  if ((MKNEXT_SYNC_DRY_RUN == 0)); then
    chmod +x "$PWD/scripts/git-hooks/commit-msg.sh" "$PWD/scripts/git-hooks/pre-push.sh" 2>/dev/null || true
  fi

  sync_copy_template .husky/pre-commit
  sync_copy_template .husky/commit-msg
  sync_copy_template .husky/pre-push
  if ((MKNEXT_SYNC_DRY_RUN == 0)); then
    chmod +x "$PWD/.husky/pre-commit" "$PWD/.husky/commit-msg" "$PWD/.husky/pre-push" 2>/dev/null || true
  fi

  sync_copy_template .github/pull_request_template.md
  sync_copy_template .github/workflows/ci.yml
  sync_copy_template .github/workflows/pr-governance.yml
  sync_copy_template .github/workflows/strip-ai-pr-body.yml
  sync_copy_template .gitleaks.toml
  sync_copy_template docs/SECURITY.md
  sync_copy_template docs/mknext.md
  sync_copy_template scripts/configure-main-protection.sh
  if ((MKNEXT_SYNC_DRY_RUN == 0)); then
    chmod +x "$PWD/scripts/configure-main-protection.sh" 2>/dev/null || true
  fi

  if claude_guard_requested "$PWD"; then
    if ((MKNEXT_SYNC_DRY_RUN == 0)); then
      if claude_guard_paths_writable "$PWD"; then
        sync_backup_file .claude/settings.local.json
        sync_backup_file .claude/hooks
      fi
      install_claude_guard "$PWD"
    else
      log_info 'DRY RUN sync: .claude hooks and settings.local.json'
    fi
  fi

  if has_codex_dir "$PWD"; then
    if ((MKNEXT_SYNC_DRY_RUN == 0)); then
      sync_backup_file .codex/hooks
      sync_backup_file .codex/hooks.json
      sync_backup_file .codex/config.toml
      install_codex_guard "$PWD"
    else
      log_info 'DRY RUN sync: .codex hooks and hooks.json'
    fi
  fi

  if ((MKNEXT_SYNC_DRY_RUN == 0)); then
    local hook_file hook_dir
    for hook_file in scripts/lint-hook.mjs .claude/settings.json .codex/hooks.json .agents/hooks.json; do
      hook_dir=${hook_file%%/*}
      if [[ ! -L "$PWD/$hook_dir" && ! -L "$PWD/$hook_file" ]]; then
        if [[ ! -e "$PWD/$hook_dir" ]]; then
          sync_backup_file "$hook_dir"
        else
          sync_backup_file "$hook_file"
        fi
      fi
    done
    if [[ ! -L "$PWD/.pi" && ! -L "$PWD/.pi/extensions" && ! -L "$PWD/.pi/extensions/mknext-lint.js" ]]; then
      if [[ ! -e "$PWD/.pi" ]]; then
        sync_backup_file .pi
      elif [[ ! -e "$PWD/.pi/extensions" ]]; then
        sync_backup_file .pi/extensions
      else
        sync_backup_file .pi/extensions/mknext-lint.js
      fi
    fi
    if [[ -e "$PWD/.claude/settings.local.json" && ! -L "$PWD/.claude" && ! -L "$PWD/.claude/settings.local.json" ]]; then
      sync_backup_file .claude/settings.local.json
    fi
    if [[ ! -L "$PWD/.agents" && ! -L "$PWD/.agents/skills" && ! -L "$PWD/.agents/skills/mknext" && ! -L "$PWD/.agents/skills/mknext/SKILL.md" ]]; then
      if [[ ! -e "$PWD/.agents" ]]; then
        sync_backup_file .agents
      elif [[ ! -e "$PWD/.agents/skills" ]]; then
        sync_backup_file .agents/skills
      elif [[ ! -e "$PWD/.agents/skills/mknext" ]]; then
        sync_backup_file .agents/skills/mknext
      fi
    fi
    install_agent_lint_hooks "$PWD"
  else
    log_info 'DRY RUN sync: scripts/lint-hook.mjs and agent lint hooks'
  fi
  sync_copy_template .agents/skills/mknext/SKILL.md
  if [[ "$MKNEXT_CONFIG_BACKEND" != none ]]; then
    if ((MKNEXT_SYNC_DRY_RUN == 0)); then
      local backend_skill_rel
      backend_skill_rel=$(mknext_backend_skill_rel "$MKNEXT_CONFIG_BACKEND")
      if [[ ! -L "$PWD/.agents" && ! -L "$PWD/.agents/skills" && ! -L "$PWD/$backend_skill_rel" ]]; then
        if [[ ! -e "$PWD/.agents" ]]; then
          sync_backup_file .agents
        elif [[ ! -e "$PWD/.agents/skills" ]]; then
          sync_backup_file .agents/skills
        else
          sync_backup_file "$backend_skill_rel"
        fi
      fi
      mknext_install_backend_skill "$PWD" "$MKNEXT_CONFIG_BACKEND" 0
    else
      mknext_install_backend_skill "$PWD" "$MKNEXT_CONFIG_BACKEND" 1
    fi
  fi

  sync_vercel_config
  if ((MKNEXT_SYNC_DRY_RUN == 0)); then
    local install_plan="$MKNEXT_SYNC_BACKUP_DIR/.install-plan"
    local plan_key plan_val plan_prod='' plan_dev=''
    local -a prod_add=() dev_add=()
    node "$ROOT_DIR/lib/update-package.mjs" "$PWD" --sync \
      --knip-template "$ROOT_DIR/templates/knip.json" \
      --install-plan "$install_plan"
    if [[ -f "$install_plan" ]]; then
      while IFS='=' read -r plan_key plan_val; do
        case "$plan_key" in
          prod) plan_prod=$plan_val ;;
          dev) plan_dev=$plan_val ;;
        esac
      done <"$install_plan"
    fi
    if [[ -n "$plan_prod" ]]; then
      read -r -a prod_add <<<"$plan_prod"
      mknext_pnpm_add "$PWD" --save-exact "${prod_add[@]}"
    fi
    if [[ -n "$plan_dev" ]]; then
      read -r -a dev_add <<<"$plan_dev"
      mknext_pnpm_add "$PWD" --save-dev --save-exact "${dev_add[@]}"
      case " $plan_dev " in
        *' knip '*) update_knip_schema "$PWD/knip.json" ;;
      esac
    fi
    if [[ -z "$plan_prod" && -z "$plan_dev" ]]; then
      pnpm install --no-frozen-lockfile --no-prod
    fi
    if [[ -x "$PWD/node_modules/.bin/oxfmt" ]]; then
      local -a format_files=()
      while IFS= read -r file; do
        case "$file" in
          lib/utils.*|src/lib/utils.*|pnpm-lock.yaml) continue ;;
          *.ts|*.js|*.mjs|*.json|*.md|*.yml|*.yaml|*.toml|tools/oxlint/anti-slop)
            [[ ! -e "$file" ]] || format_files+=("$file")
            ;;
        esac
      done <"$MKNEXT_SYNC_BACKUP_DIR/.files"
      for file in scripts/lint-hook.mjs .pi/extensions/mknext-lint.js; do
        [[ ! -f "$file" ]] || format_files+=("$file")
      done
      "$PWD/node_modules/.bin/oxfmt" --write "${format_files[@]}" >/dev/null || {
        log_error 'project formatter failed during sync'
        return 1
      }
    fi
    sync_write_marker
    log_success 'Updated project files from mknext templates.'
  else
    log_info 'DRY RUN sync: update package config and format files'
    sync_write_marker
    log_info 'Dry run complete: no project files modified.'
  fi
}

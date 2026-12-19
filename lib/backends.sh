#!/usr/bin/env bash

MKNEXT_ADD_DRY_RUN=0
MKNEXT_ADD_YES=0
MKNEXT_ADD_AGENT=none
MKNEXT_ADD_SET_AGENT=0
MKNEXT_ADD_BACKUP_DIR=''

mknext_is_valid_backend() {
  case "${1:-}" in
    none|supabase|firebase|convex|neon-drizzle) return 0 ;;
    *) return 1 ;;
  esac
}

mknext_is_valid_agent() {
  case "${1:-}" in
    none|claude|codex|agy) return 0 ;;
    *) return 1 ;;
  esac
}

mknext_backend_label() {
  case "${1:-}" in
    supabase) printf 'Supabase' ;;
    firebase) printf 'Firebase' ;;
    convex) printf 'Convex' ;;
    neon-drizzle) printf 'Neon + Drizzle' ;;
    *) printf 'None' ;;
  esac
}

mknext_backend_skill_rel() {
  printf '.agents/skills/setup-%s' "$1"
}

mknext_backend_setup_prompt() {
  local backend=$1
  local label skill_file
  label=$(mknext_backend_label "$backend")
  skill_file="$(mknext_backend_skill_rel "$backend")/SKILL.md"
  printf 'Read and follow %s to set up %s in this Next.js project, then verify with pnpm typecheck, pnpm lint, pnpm test:run, and mknext audit.' \
    "$skill_file" "$label"
}

mknext_agent_command_hint() {
  local agent=$1
  local backend=$2
  local prompt
  prompt=$(mknext_backend_setup_prompt "$backend")
  case "$agent" in
    claude) printf 'claude "%s"' "$prompt" ;;
    codex) printf 'codex "%s"' "$prompt" ;;
    agy) printf 'agy -i "%s"' "$prompt" ;;
    *) return 1 ;;
  esac
}

mknext_assert_backend_local_path() {
  local base_dir=$1
  local relative_path=$2
  local current=$base_dir
  local part
  local -a parts
  IFS='/' read -r -a parts <<<"$relative_path"
  for part in "${parts[@]}"; do
    [[ -n "$part" && "$part" != '.' ]] || continue
    [[ "$part" != '..' ]] || {
      log_error "backend skill path leaves project: $relative_path"
      return 1
    }
    current="$current/$part"
    [[ ! -L "$current" ]] || {
      log_error "backend skill refuses symbolic link: $relative_path"
      return 1
    }
  done
}

mknext_install_backend_skill() {
  local target_dir=$1
  local backend=$2
  local dry_run=${3:-0}
  local skill_rel src_dir file rel dest_dir

  if [[ -z "$backend" || "$backend" == none ]]; then
    return 0
  fi
  if ! mknext_is_valid_backend "$backend"; then
    log_error "unsupported backend: $backend"
    return 1
  fi

  skill_rel=$(mknext_backend_skill_rel "$backend")
  src_dir="$ROOT_DIR/templates/backends/$backend"

  for file in SKILL.md REFERENCE.md; do
    rel="$skill_rel/$file"
    mknext_assert_backend_local_path "$target_dir" "$rel"
    if ((dry_run == 1)); then
      log_info "DRY RUN backend ($backend): $rel"
      continue
    fi
    dest_dir="$target_dir/$skill_rel"
    [[ -d "$dest_dir" ]] || mkdir -p "$dest_dir"
    cp "$src_dir/$file" "$target_dir/$rel"
  done
}

mknext_prompt_backend_choice() {
  local var_name=$1
  local choice='' selected=''

  init_colors
  printf '\n%sOptional backend (free tier, agent-guided setup):%s\n' "$C_BOLD" "$C_RESET"
  printf '  %s1)%s None %s(default)%s\n' "$C_CYAN" "$C_RESET" "$C_DIM" "$C_RESET"
  printf '  %s2)%s Supabase %s(Postgres, Auth, Storage)%s\n' "$C_CYAN" "$C_RESET" "$C_DIM" "$C_RESET"
  printf '  %s3)%s Firebase %s(Firestore, Auth, Storage)%s\n' "$C_CYAN" "$C_RESET" "$C_DIM" "$C_RESET"
  printf '  %s4)%s Convex %s(Realtime TypeScript DB, Auth)%s\n' "$C_CYAN" "$C_RESET" "$C_DIM" "$C_RESET"
  printf '  %s5)%s Neon + Drizzle %s(Serverless Postgres + ORM)%s\n' "$C_CYAN" "$C_RESET" "$C_DIM" "$C_RESET"

  while true; do
    ui_prompt 'Choose a backend [1-5]' '1' choice || return 1
    case "$choice" in
      1|none|None|NONE) selected=none ;;
      2|supabase|Supabase) selected=supabase ;;
      3|firebase|Firebase) selected=firebase ;;
      4|convex|Convex) selected=convex ;;
      5|neon-drizzle|neon|drizzle) selected=neon-drizzle ;;
      *)
        log_warn 'Enter 1-5 or a backend name (none, supabase, firebase, convex, neon-drizzle).'
        continue
        ;;
    esac
    printf -v "$var_name" '%s' "$selected"
    return 0
  done
}

mknext_prompt_agent_choice() {
  local var_name=$1
  local choice='' selected='' default_choice='4'
  local claude_status='not on PATH' codex_status='not on PATH' agy_status='not on PATH'

  if command -v claude >/dev/null 2>&1; then
    claude_status='installed'
    default_choice='1'
  fi
  if command -v codex >/dev/null 2>&1; then
    codex_status='installed'
    [[ "$default_choice" == 4 ]] && default_choice='2'
  fi
  if command -v agy >/dev/null 2>&1; then
    agy_status='installed'
    [[ "$default_choice" == 4 ]] && default_choice='3'
  fi

  init_colors
  printf '\n%sLaunch an agent to run the backend setup skill?%s\n' "$C_BOLD" "$C_RESET"
  printf '  %s1)%s Claude Code %s(%s)%s\n' "$C_CYAN" "$C_RESET" "$C_DIM" "$claude_status" "$C_RESET"
  printf '  %s2)%s Codex %s(%s)%s\n' "$C_CYAN" "$C_RESET" "$C_DIM" "$codex_status" "$C_RESET"
  printf '  %s3)%s Antigravity (agy) %s(%s)%s\n' "$C_CYAN" "$C_RESET" "$C_DIM" "$agy_status" "$C_RESET"
  printf '  %s4)%s None %s(run manually later)%s\n' "$C_CYAN" "$C_RESET" "$C_DIM" "$C_RESET"

  while true; do
    ui_prompt 'Choose an agent [1-4]' "$default_choice" choice || return 1
    case "$choice" in
      1|claude|Claude) selected=claude ;;
      2|codex|Codex) selected=codex ;;
      3|agy|antigravity) selected=agy ;;
      4|none|None|NONE) selected=none ;;
      *)
        log_warn 'Enter 1-4 or an agent name (claude, codex, agy, none).'
        continue
        ;;
    esac
    printf -v "$var_name" '%s' "$selected"
    return 0
  done
}

mknext_handoff_backend_agent() {
  local target_dir=$1
  local backend=$2
  local agent=${3:-none}
  local label skill_file prompt

  if [[ -z "$backend" || "$backend" == none ]]; then
    return 0
  fi

  label=$(mknext_backend_label "$backend")
  skill_file="$(mknext_backend_skill_rel "$backend")/SKILL.md"
  prompt=$(mknext_backend_setup_prompt "$backend")

  log_info "Backend setup skill ($label): $skill_file"

  if [[ -z "$agent" || "$agent" == none ]]; then
    local candidate shown=0
    log_info 'Run with your preferred agent inside the project directory:'
    for candidate in claude codex agy; do
      if command -v "$candidate" >/dev/null 2>&1; then
        log_info "  $(mknext_agent_command_hint "$candidate" "$backend")"
        shown=1
      fi
    done
    if ((shown == 0)); then
      log_info "  $(mknext_agent_command_hint claude "$backend")"
      log_info "  $(mknext_agent_command_hint codex "$backend")"
      log_info "  $(mknext_agent_command_hint agy "$backend")"
    fi
    return 0
  fi

  if ! command -v "$agent" >/dev/null 2>&1; then
    log_warn "$agent is not on PATH; run this inside $target_dir once installed:"
    log_info "  $(mknext_agent_command_hint "$agent" "$backend")"
    return 0
  fi

  log_step "Launching $agent to set up $label..."
  (
    cd "$target_dir" || exit 1
    case "$agent" in
      claude) claude "$prompt" ;;
      codex) codex "$prompt" ;;
      agy) agy -i "$prompt" ;;
      *) exit 2 ;;
    esac
  )
}

add_backend_backup_file() {
  local base_dir=$1
  local file=$2
  local parent_dir
  mknext_assert_backend_local_path "$base_dir" "$file"
  if [[ -z "$MKNEXT_ADD_BACKUP_DIR" ]]; then
    mknext_assert_backend_local_path "$base_dir" .mknext-sync-backups
    [[ -d "$base_dir/.mknext-sync-backups" ]] || mkdir -p "$base_dir/.mknext-sync-backups"
    MKNEXT_ADD_BACKUP_DIR=$(mktemp -d "$base_dir/.mknext-sync-backups/add-XXXXXX")
    : >"$MKNEXT_ADD_BACKUP_DIR/.files"
  fi
  if grep -Fxq -- "$file" "$MKNEXT_ADD_BACKUP_DIR/.files"; then
    return 0
  fi
  if [[ -e "$base_dir/$file" ]]; then
    if [[ "$file" == */* ]]; then
      parent_dir="$MKNEXT_ADD_BACKUP_DIR/${file%/*}"
    else
      parent_dir="$MKNEXT_ADD_BACKUP_DIR"
    fi
    [[ -d "$parent_dir" ]] || mkdir -p "$parent_dir"
    cp -R "$base_dir/$file" "$MKNEXT_ADD_BACKUP_DIR/$file"
  fi
  printf '%s\n' "$file" >>"$MKNEXT_ADD_BACKUP_DIR/.files"
}

add_backend_restore() {
  local status=$1
  local base_dir=$2
  local file parent_dir
  if ((status == 0)) || [[ -z "$MKNEXT_ADD_BACKUP_DIR" ]]; then
    return "$status"
  fi
  while IFS= read -r file; do
    mknext_assert_backend_local_path "$base_dir" "$file" || return 1
    rm -rf "${base_dir:?}/${file:?}"
    if [[ -e "$MKNEXT_ADD_BACKUP_DIR/$file" ]]; then
      if [[ "$file" == */* ]]; then
        parent_dir="$base_dir/${file%/*}"
      else
        parent_dir="$base_dir"
      fi
      [[ -d "$parent_dir" ]] || mkdir -p "$parent_dir"
      cp -R "$MKNEXT_ADD_BACKUP_DIR/$file" "$base_dir/$file"
    fi
  done <"$MKNEXT_ADD_BACKUP_DIR/.files"
  log_error "add failed; restored project files from $MKNEXT_ADD_BACKUP_DIR"
  return "$status"
}

run_add_backend() (
  local backend=$1
  local target_dir=$PWD
  MKNEXT_ADD_BACKUP_DIR=''
  trap 'add_backend_restore $? "$target_dir"' EXIT
  add_backend_apply "$backend" "$target_dir"
)

add_backend_apply() {
  local backend=$1
  local target_dir=$2
  local label skill_rel

  [[ -f "$target_dir/.mknext" ]] || {
    log_error '.mknext project marker is missing'
    return 1
  }
  [[ -f "$target_dir/package.json" ]] || {
    log_error 'package.json is missing'
    return 1
  }

  load_config
  label=$(mknext_backend_label "$backend")
  skill_rel=$(mknext_backend_skill_rel "$backend")

  if [[ -t 1 && "${MKNEXT_QUIET:-0}" -eq 0 ]]; then
    ui_banner
    log_step "Adding $label agent setup skill..."
  fi

  if ((MKNEXT_ADD_DRY_RUN == 1)); then
    mknext_install_backend_skill "$target_dir" "$backend" 1
    log_info "DRY RUN backend ($backend): update .mknext (backend=$backend)"
    log_info 'Dry run complete: no project files modified.'
    return 0
  fi

  local backup_target=$skill_rel
  if [[ ! -e "$target_dir/.agents" ]]; then
    backup_target='.agents'
  elif [[ ! -e "$target_dir/.agents/skills" ]]; then
    backup_target='.agents/skills'
  fi
  add_backend_backup_file "$target_dir" .mknext
  add_backend_backup_file "$target_dir" "$backup_target"

  mknext_install_backend_skill "$target_dir" "$backend" 0
  MKNEXT_CONFIG_BACKEND=$backend
  mknext_write_marker_file "$target_dir/.mknext"

  local chosen_agent=$MKNEXT_ADD_AGENT
  if ((MKNEXT_ADD_SET_AGENT == 0)); then
    chosen_agent=${MKNEXT_CONFIG_AGENT:-none}
    if [[ -t 0 && -t 1 && "$MKNEXT_ADD_YES" -eq 0 && "$chosen_agent" == none ]]; then
      mknext_prompt_agent_choice chosen_agent
    fi
  fi

  log_success "Installed $label setup skill at $skill_rel/SKILL.md."
  trap - EXIT
  mknext_handoff_backend_agent "$target_dir" "$backend" "$chosen_agent"
}

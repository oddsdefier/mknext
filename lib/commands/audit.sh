#!/usr/bin/env bash

MKNEXT_AUDIT_SETUP_SAFE=0

check_secret_scanning() {
  if command -v gitleaks >/dev/null 2>&1; then
    if git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
      gitleaks git --redact . >/dev/null 2>&1
    else
      gitleaks dir . >/dev/null 2>&1
    fi
  else
    return 2
  fi
}

check_dependency_cves() {
  if command -v pnpm >/dev/null 2>&1; then
    pnpm audit >/dev/null 2>&1
  else
    return 2
  fi
}

check_env_hygiene() {
  if command -v git >/dev/null 2>&1 && git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
    local file basename
    while IFS= read -r -d '' file; do
      case "$file" in
        supabase/signing_keys.json|*/supabase/signing_keys.json|supabase/.temp/*|*/supabase/.temp/*|.convex/*|*/.convex/*)
          return 1
          ;;
      esac
      basename=${file##*/}
      case "$basename" in
        .env.example|.env.*.example) ;;
        .env|.env.*|*firebase-adminsdk*.json|serviceAccountKey.json|service-account*.json) return 1 ;;
      esac
    done < <(git ls-files -z 2>/dev/null)
  fi
  return 0
}

_audit_has_pattern_excluding_public_firebase_key() {
  local pattern=$1
  local matched
  shift
  matched=$(grep -h -E "$pattern" -- "$@" 2>/dev/null || true)
  [[ -n "$matched" ]] || return 1
  # NEXT_PUBLIC_FIREBASE_API_KEY is a public Firebase web app identifier (not a secret).
  if [[ "$matched" != *NEXT_PUBLIC_FIREBASE_API_KEY* ]]; then
    return 0
  fi
  grep -q -E "$pattern" <<<"${matched//NEXT_PUBLIC_FIREBASE_API_KEY/}"
}

_audit_check_src_batch() {
  local next_public_secret=$1
  local client_secret_pattern=$2
  local matched_file
  local -a client_batch=()
  shift 2

  if _audit_has_pattern_excluding_public_firebase_key "$next_public_secret" "$@"; then
    return 1
  fi
  while IFS= read -r matched_file; do
    [[ -n "$matched_file" ]] && client_batch+=("$matched_file")
  done < <(grep -l -E "['\"]use client['\"]" -- "$@" 2>/dev/null || true)
  if ((${#client_batch[@]} > 0)) &&
    _audit_has_pattern_excluding_public_firebase_key "$client_secret_pattern" "${client_batch[@]}"; then
    return 1
  fi
  return 0
}

check_client_secret_leaks() {
  local file
  local secret_name='[A-Za-z0-9_]*(SECRET|PASSWORD|PRIVATE_KEY|TOKEN|API_KEY|DATABASE_URL|DIRECT_URL|POSTGRES_|SERVICE_ROLE|SERVICE_KEY|ADMIN_KEY|DEPLOY_KEY|CLIENT_EMAIL)[A-Za-z0-9_]*'
  local process_env='process[[:space:]]*\.[[:space:]]*env'
  local env_secret="(${process_env}[[:space:]]*\\.[[:space:]]*$secret_name|${process_env}[[:space:]]*\\[[[:space:]]*['\"]${secret_name}['\"][[:space:]]*\\])"
  local dynamic_env="${process_env}[[:space:]]*\\[[[:space:]]*[^'\"]"
  local next_public_secret='NEXT_PUBLIC_[A-Za-z0-9_]*(SECRET|PASSWORD|PRIVATE_KEY|DATABASE_URL|POSTGRES_|TOKEN|API_KEY|SERVICE_ROLE|ADMIN_KEY|DEPLOY_KEY|CLIENT_EMAIL)'
  local client_hardcoded_secret='sb_secret_[A-Za-z0-9_-]{8,}|sbp_[a-f0-9]{20,}|auth\.admin\.|-----BEGIN [A-Z ]*PRIVATE KEY-----|firebase-admin/|@neondatabase/serverless|drizzle-orm/|convex/nextjs'
  local client_secret_pattern="${client_hardcoded_secret}|${env_secret}|${dynamic_env}|\\{[^}]*${secret_name}[^}]*\\}[[:space:]]*=[[:space:]]*${process_env}"
  local static_secret_pattern="(sb_secret_[A-Za-z0-9_-]{8,}|sbp_[a-f0-9]{20,}|sk_live_[A-Za-z0-9]{16,}|ghp_[A-Za-z0-9]{30,}|github_pat_[A-Za-z0-9_]{30,}|AKIA[0-9A-Z]{16}|-----BEGIN [A-Z ]*PRIVATE KEY-----|postgres(ql)?://[^/[:space:]:@'\''\"]+:[^/[:space:]@'\''\"]+@|SUPABASE_SECRET_KEY|SUPABASE_SERVICE_ROLE_KEY|SUPABASE_SERVICE_KEY|SUPABASE_ADMIN_KEY|SUPABASE_ACCESS_TOKEN|FIREBASE_PRIVATE_KEY|FIREBASE_CLIENT_EMAIL|CONVEX_DEPLOY_KEY|NEON_API_KEY|DATABASE_URL|DIRECT_URL|POSTGRES_URL|POSTGRES_PRISMA_URL|createAdminClient|auth\\.admin\\.|eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9\\.eyJ[^\"'\''[:space:]]*(c2VydmljZV9yb2xl|NlcnZpY2Vfcm9sZ|zZXJ2aWNlX3JvbG)|${next_public_secret})"
  local -a src_batch=()
  local -a newline_files=()
  local -a env_batch=()

  while IFS= read -r -d '' file; do
    if [[ "$file" == *$'\n'* ]]; then
      newline_files+=("$file")
      continue
    fi
    src_batch+=("$file")
    if ((${#src_batch[@]} >= 250)); then
      _audit_check_src_batch "$next_public_secret" "$client_secret_pattern" "${src_batch[@]}" || return 1
      src_batch=()
    fi
  done < <(find . \
    \( -path './node_modules' -o -path './.next' -o -path './.git' -o -path './.mknext-sync-backups' -o -path './.mknext-migrate-backups' -o -path './tools/oxlint/anti-slop' \) -prune \
    -o -type f \( -name '*.tsx' -o -name '*.jsx' -o -name '*.ts' -o -name '*.js' -o -name '*.mjs' -o -name '*.cjs' \) -print0 2>/dev/null)

  if ((${#src_batch[@]} > 0)); then
    _audit_check_src_batch "$next_public_secret" "$client_secret_pattern" "${src_batch[@]}" || return 1
  fi

  if ((${#newline_files[@]} > 0)); then
    for file in "${newline_files[@]}"; do
      if _audit_has_pattern_excluding_public_firebase_key "$next_public_secret" "$file"; then return 1; fi
      if grep -q -E "['\"]use client['\"]" -- "$file" 2>/dev/null; then
        if _audit_has_pattern_excluding_public_firebase_key "$client_secret_pattern" "$file"; then return 1; fi
      fi
    done
  fi

  while IFS= read -r -d '' file; do
    env_batch+=("$file")
    if ((${#env_batch[@]} >= 250)); then
      if _audit_has_pattern_excluding_public_firebase_key "$next_public_secret" "${env_batch[@]}"; then return 1; fi
      env_batch=()
    fi
  done < <(find . \
    \( -path './node_modules' -o -path './.git' -o -path './.next' -o -path './.mknext-sync-backups' -o -path './.mknext-migrate-backups' \) -prune \
    -o -type f -name '.env*' -not -name '.env.example' -not -name '.env.*.example' -print0 2>/dev/null)

  if ((${#env_batch[@]} > 0)); then
    if _audit_has_pattern_excluding_public_firebase_key "$next_public_secret" "${env_batch[@]}"; then return 1; fi
  fi

  if [[ -d .next/static ]]; then
    local static_matched
    static_matched=$(grep -r -h -E "$static_secret_pattern" .next/static 2>/dev/null || true)
    if [[ -n "$static_matched" ]]; then
      if [[ "$static_matched" != *NEXT_PUBLIC_FIREBASE_API_KEY* ]]; then
        return 1
      fi
      if grep -q -E "$static_secret_pattern" <<<"${static_matched//NEXT_PUBLIC_FIREBASE_API_KEY/}"; then
        return 1
      fi
    fi
  fi
  return 0
}

check_workflow_permissions() {
  [[ -d .github/workflows ]] || return 0
  local wf
  for wf in .github/workflows/*.yml .github/workflows/*.yaml; do
    [[ -f "$wf" ]] || continue
    awk '
      /^[[:space:]]*#/ { next }
      /^[[:space:]]*$/ { next }
      /^permissions:[[:space:]]*$/ { found=1; block=1; next }
      /^permissions:[[:space:]]+/ {
        found=1; value=$0; sub(/^permissions:[[:space:]]*/, "", value)
        if (value ~ /^[{][[:space:]]*[}][[:space:]]*(#.*)?$/) {
          top_empty=1
        } else if (value !~ /^[{][[:space:]]*contents:[[:space:]]*(read|none)[[:space:]]*[}][[:space:]]*(#.*)?$/) {
          bad=1
        }
        next
      }
      $0 ~ /permissions:[[:space:]]*/ && $0 !~ /^permissions:/ {
        if (!top_empty) {
          bad=1
          next
        }
        if ($0 ~ /^[[:space:]]+permissions:[[:space:]]*$/) {
          match($0, /^[[:space:]]+/)
          job_perm_indent=RLENGTH
          job_block=1
          next
        }
        value=$0; sub(/.*permissions:[[:space:]]*/, "", value)
        if (value !~ /^[{][[:space:]]*[a-z-]+:[[:space:]]*(read|none)([[:space:]]*,[[:space:]]*[a-z-]+:[[:space:]]*(read|none))*[[:space:]]*[}][[:space:]]*(#.*)?$/) {
          bad=1
        }
        next
      }
      block && /^[^[:space:]]/ { block=0 }
      block {
        if ($0 !~ /^[[:space:]]+(contents|pull-requests):[[:space:]]*(read|none|write)[[:space:]]*(#.*)?$/) bad=1
        next
      }
      job_block {
        match($0, /^[[:space:]]*/)
        if (RLENGTH <= job_perm_indent) {
          job_block=0
        } else {
          if ($0 !~ /^[[:space:]]+[a-z-]+:[[:space:]]*(read|none)[[:space:]]*(#.*)?$/) bad=1
          next
        }
      }
      END { if (!found || bad) exit 1 }
    ' "$wf" || return 1
  done
}

check_supply_chain_delay() {
  [[ -f pnpm-workspace.yaml ]] || return 1
  awk '
    /^minimumReleaseAge:[[:space:]]*[0-9]+([[:space:]]*#.*)?$/ {
      val=$0
      sub(/^minimumReleaseAge:[[:space:]]*/, "", val)
      sub(/[[:space:]]*#.*$/, "", val)
      if ((val + 0) >= 4320) ok=1
    }
    END { exit(ok ? 0 : 1) }
  ' pnpm-workspace.yaml || return 1
  grep -q -E '^minimumReleaseAgeStrict:[[:space:]]*true([[:space:]]*#.*)?$' pnpm-workspace.yaml || return 1
}

check_trust_policy() {
  [[ -f pnpm-workspace.yaml ]] || return 1
  grep -q -E '^trustPolicy:[[:space:]]*no-downgrade([[:space:]]*#.*)?$' pnpm-workspace.yaml || return 1
  grep -q -E '^trustPolicyIgnoreAfter:[[:space:]]*43200([[:space:]]*#.*)?$' pnpm-workspace.yaml || return 1
}

detect_shell_rc() {
  if [[ "${SHELL:-}" =~ zsh$ && -f "$HOME/.zshrc" ]]; then
    echo "$HOME/.zshrc"
  elif [[ "${SHELL:-}" =~ bash$ && -f "$HOME/.bashrc" ]]; then
    echo "$HOME/.bashrc"
  elif [[ -f "$HOME/.zshrc" ]]; then
    echo "$HOME/.zshrc"
  elif [[ -f "$HOME/.bashrc" ]]; then
    echo "$HOME/.bashrc"
  else
    echo "$HOME/.bashrc"
  fi
}

check_safe_install_wrapper() {
  local rc marker='mknext safe npm/pnpm protection'
  for rc in "$HOME/.bashrc" "$HOME/.zshrc" "$HOME/.bash_profile" "$HOME/.profile"; do
    if [[ -f "$rc" ]] && grep -q "$marker" "$rc" 2>/dev/null &&
      grep -q -E "alias npm='(sfw npm|npx --yes @socketsecurity/cli(@[^ ]+)? npm)'" "$rc" 2>/dev/null &&
      grep -q -E "alias pnpm='(sfw pnpm|npx --yes @socketsecurity/cli(@[^ ]+)? pnpm)'" "$rc" 2>/dev/null; then
      return 0
    fi
  done
  return 1
}

setup_safe_install_wrapper() {
  local target_rc
  target_rc=$(detect_shell_rc)
  [[ -f "$target_rc" ]] || touch "$target_rc"

  if grep -q 'mknext safe npm/pnpm protection' "$target_rc" 2>/dev/null; then
    log_info "Safe npm/pnpm wrapper already exists in $target_rc"
    return 0
  fi
  if [[ ! -f "${target_rc}.mknext.bak" ]]; then
    cp "$target_rc" "${target_rc}.mknext.bak"
  fi

  cat >>"$target_rc" <<RC

# >>> mknext safe npm/pnpm protection (Socket.dev sfw) >>>
# Intercept and scan packages before installation to prevent malware
if command -v sfw >/dev/null 2>&1; then
  alias npm='sfw npm'
  alias pnpm='sfw pnpm'
else
  alias npm='npx --yes @socketsecurity/cli npm'
  alias pnpm='npx --yes @socketsecurity/cli pnpm'
fi
# <<< mknext safe npm/pnpm protection <<<
RC

  log_success "Created backup: ${target_rc}.mknext.bak"
  log_success "Added Safe npm/pnpm wrapper (sfw / Socket.dev) to $target_rc"
  log_info "To activate immediately, run: source $target_rc"
}

run_audit() {
  local failed=0
  local checks=()
  local problems=()

  [[ -f .mknext ]] || {
    log_error '.mknext project marker is missing'
    return 1
  }

  load_config

  if [[ -t 1 && "${MKNEXT_QUIET:-0}" -eq 0 ]]; then
    ui_banner
    log_step 'Checking project security...'
    printf '\n'
  fi

  if ((MKNEXT_AUDIT_SETUP_SAFE == 1)); then
    setup_safe_install_wrapper
    if claude_guard_requested; then
      install_claude_guard
    fi
    if has_codex_dir; then
      install_codex_guard
    fi
    install_agent_lint_hooks
    return 0
  fi

  if check_secret_scanning; then
    checks+=('Secret Scanning: No credentials or secrets detected (Gitleaks)')
  else
    local st=$?
    if ((st == 2)); then
      problems+=('Secret Scanning: Gitleaks is required but missing from PATH')
      failed=1
    else
      problems+=('Secret Scanning: Credentials or secrets detected in Git history')
      failed=1
    fi
  fi

  if check_dependency_cves; then
    checks+=('Dependency Audit: 0 vulnerabilities reported by pnpm audit')
  else
    local st=$?
    if ((st == 2)); then
      problems+=('Dependency Audit: pnpm is required but missing from PATH')
      failed=1
    else
      problems+=('Dependency Audit: Known vulnerabilities detected in dependency graph')
      failed=1
    fi
  fi

  if check_env_hygiene; then
    checks+=('Environment Hygiene: No sensitive .env files tracked in Git')
  else
    problems+=('Environment Hygiene: One or more .env files are tracked by Git (untracked required)')
    failed=1
  fi

  if check_client_secret_leaks; then
    checks+=('Client Isolation: No server secrets exposed in "use client" components')
  else
    problems+=('Client Isolation: Server secret variable referenced in client component')
    failed=1
  fi

  if check_workflow_permissions; then
    checks+=('CI Security: GitHub Actions workflows enforce least-privilege permissions')
  else
    problems+=('CI Security: GitHub Actions workflow missing contents: read permissions')
    failed=1
  fi

  if check_supply_chain_delay; then
    checks+=('Supply Chain: 3-day minimum release age delay active (pnpm-workspace.yaml)')
  else
    problems+=('Supply Chain: release-age settings are invalid in pnpm-workspace.yaml')
    failed=1
  fi

  if check_trust_policy; then
    checks+=('Supply Chain: Publisher trust downgrades rejected (pnpm-workspace.yaml)')
  else
    problems+=('Supply Chain: publisher trust settings are invalid in pnpm-workspace.yaml')
    failed=1
  fi

  local suggestions=()

  if check_safe_install_wrapper; then
    checks+=('Shell Protection: Safe npm/pnpm wrapper configured in shell startup')
  else
    suggestions+=('Supply Chain Firewall: Safe wrapper for "pnpm install" is not active')
    suggestions+=('  Run: mknext audit --setup-safe-install')
    suggestions+=('  (Scans packages before npm or pnpm installs them)')
  fi

  if verify_agent_lint_hooks; then
    checks+=('Agent Lint Hooks: Write-level lint hooks active (.claude, .codex, .agents, .pi)')
  else
    problems+=('Agent Lint Hooks: Missing write-level lint hooks (run "mknext sync" or "mknext audit --setup-safe-install")')
    failed=1
  fi

  if claude_guard_requested; then
    if ! claude_guard_dependencies_available; then
      suggestions+=('Claude Environment Guard: Install jq and realpath, plus bwrap and socat on Linux, then run "mknext sync"')
    elif verify_claude_guard; then
      checks+=('Claude Environment Guard: Production env read hooks active (.claude)')
    else
      problems+=('Claude Environment Guard: .claude directory exists but production env protection is not configured (run "mknext sync" or "mknext audit --setup-safe-install")')
      failed=1
    fi
  fi

  if has_codex_dir; then
    if verify_codex_guard; then
      checks+=('Codex Environment Guard: Production env read hooks active (.codex)')
      checks+=('Codex Environment Guard: Approve the hooks once in an interactive Codex session')
    else
      problems+=('Codex Environment Guard: .codex directory exists but production env protection is not configured (run "mknext sync" or "mknext audit --setup-safe-install")')
      failed=1
    fi
  fi

  if [[ -t 1 && "${MKNEXT_QUIET:-0}" -eq 0 ]]; then
    printf '%sSecurity checks:%s\n' "$C_BOLD" "$C_RESET"
    for check in "${checks[@]}"; do
      printf '  %s %s\n' "$ICON_SUCCESS" "$check"
    done
    if ((${#problems[@]} > 0)); then
      printf '\n%sSecurity issues:%s\n' "$C_BOLD" "$C_RESET"
      for prob in "${problems[@]}"; do
        printf '  %s %s%s%s\n' "$ICON_FAIL" "$C_RED" "$prob" "$C_RESET"
      done
    fi
    if ((${#suggestions[@]} > 0)); then
      printf '\n%sSuggested fixes:%s\n' "$C_BOLD$C_CYAN" "$C_RESET"
      for sugg in "${suggestions[@]}"; do
        printf '  %s %s%s%s\n' "$ICON_INFO" "$C_CYAN" "$sugg" "$C_RESET"
      done
    fi
    printf '\n'
    if ((failed == 0)); then
      log_success 'Security checks passed.'
    else
      log_error 'Security checks failed. Fix the issues above.'
    fi
    printf '\n'
  elif ((MKNEXT_QUIET == 0)); then
    for check in "${checks[@]}"; do
      printf 'PASS: %s\n' "$check"
    done
    for prob in "${problems[@]}"; do
      printf 'FAIL: %s\n' "$prob" >&2
    done
    for sugg in "${suggestions[@]}"; do
      printf 'INFO: %s\n' "$sugg"
    done
  elif ((failed != 0)); then
    for prob in "${problems[@]}"; do
      log_error "$prob"
    done
  fi

  ((failed == 0))
}

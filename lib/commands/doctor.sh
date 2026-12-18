#!/usr/bin/env bash

MKNEXT_DOCTOR_UPDATE=0

run_doctor() {
  local status=healthy
  local checks=()
  local problems=()

  if ! command -v node >/dev/null 2>&1; then
    printf 'problem: node is not on PATH\n'
    status=unhealthy
    problems+=('node is not on PATH')
  else
    local node_version
    node_version=$(node --version 2>/dev/null || true)
    if ! node -e '
      const match = /^v?(\d+)\.(\d+)\.(\d+)$/.exec((process.argv[2] ?? "").trim());
      if (!match) process.exit(1);
      const cur = match.slice(1).map(Number);
      const min = process.argv[1].split(".").map(Number);
      const gte = (a, b) => (a[0] !== b[0] ? a[0] > b[0] : a[1] !== b[1] ? a[1] > b[1] : a[2] >= b[2]);
      const ok = cur[0] >= 25 || (cur[0] === 24 && gte(cur, [24, 15, 0])) || (cur[0] === min[0] && gte(cur, min));
      process.exit(ok ? 0 : 1);
    ' "$NODE_MIN_VERSION" "$node_version"; then
      printf 'problem: Node.js ^%s or >=24.15.0 is required\n' "$NODE_MIN_VERSION"
      status=unhealthy
      problems+=("Node.js ^$NODE_MIN_VERSION or >=24.15.0 is required")
    else
      checks+=("Node.js $node_version")
    fi
  fi

  if ! command -v pnpm >/dev/null 2>&1; then
    printf 'problem: pnpm is not on PATH\n'
    status=unhealthy
    problems+=('pnpm is not on PATH')
  else
    checks+=("pnpm $(pnpm --version 2>/dev/null || echo 'installed')")
  fi

  if ! command -v gitleaks >/dev/null 2>&1; then
    printf 'problem: gitleaks is not on PATH\n'
    status=unhealthy
    problems+=('gitleaks is not on PATH')
  else
    checks+=('Gitleaks installed')
  fi

  if [[ ! -f .mknext ]]; then
    printf 'problem: .mknext project marker is missing\n'
    status=unhealthy
    problems+=('.mknext project marker is missing')
  else
    checks+=('Project marker (.mknext)')
  fi

  if ! validate_config; then
    printf 'problem: config has an invalid value\n'
    status=unhealthy
    problems+=('config has an invalid value')
  else
    checks+=('Configuration valid')
  fi

  if [[ "$status" == healthy && "$MKNEXT_DOCTOR_UPDATE" -eq 1 ]]; then
    if pnpm update --latest --save-exact --config.minimum-release-age-strict=true; then
      if [[ -f "$PWD/package.json" && -f "$PWD/knip.json" ]]; then
        local updated_knip
        updated_knip=$(node --input-type=module - "$PWD/package.json" <<'NODE'
import { readFile } from 'node:fs/promises';
const data = JSON.parse(await readFile(process.argv[2], 'utf8'));
const raw = data.devDependencies?.knip ?? data.dependencies?.knip ?? '';
const clean = typeof raw === 'string' ? raw.replace(/^[~^]/, '') : '';
if (/^\d+\.\d+\.\d+$/.test(clean)) process.stdout.write(clean);
NODE
        )
        if [[ -n "$updated_knip" ]]; then
          update_knip_schema "$PWD/knip.json" "$updated_knip"
        fi
      fi
      printf 'dependencies: updated\n'
      checks+=('Direct dependencies updated')
    else
      printf 'problem: dependency update failed\n'
      status=unhealthy
      problems+=('dependency update failed')
    fi
  elif [[ "$status" == healthy ]]; then
    printf 'dependencies: unchanged\n'
    checks+=('Direct dependencies unchanged')
  fi

  if [[ -t 1 && "${MKNEXT_QUIET:-0}" -eq 0 ]]; then
    init_colors
    printf '\n%s▲ mknext doctor%s\n\n' "$C_BOLD$C_CYAN" "$C_RESET"
    if ((${#checks[@]} > 0)); then
      printf '%sPassed checks:%s\n' "$C_BOLD" "$C_RESET"
      for check in "${checks[@]}"; do
        printf '  %s %s\n' "$ICON_SUCCESS" "$check"
      done
    fi
    if ((${#problems[@]} > 0)); then
      printf '\n%sDetected issues:%s\n' "$C_BOLD" "$C_RESET"
      for prob in "${problems[@]}"; do
        printf '  %s %s%s%s\n' "$ICON_FAIL" "$C_RED" "$prob" "$C_RESET"
      done
    fi
    printf '\n'
  fi

  printf 'version: %s\n' "$(<"$ROOT_DIR/VERSION")"
  printf 'install: %s\n' "$ROOT_DIR"
  printf 'mode: %s\n' "$MKNEXT_CONFIG_MODE"
  printf 'ci: %s\n' "$MKNEXT_CONFIG_CI"
  printf 'preset: %s\n' "$MKNEXT_CONFIG_PRESET"
  printf 'region: %s\n' "$MKNEXT_CONFIG_REGION"
  printf 'status: %s\n' "$status"

  [[ "$status" == healthy ]]
}

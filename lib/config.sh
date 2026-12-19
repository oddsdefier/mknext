#!/usr/bin/env bash

MKNEXT_SOURCE_REPOSITORY=${MKNEXT_SOURCE_REPOSITORY:-https://github.com/oddsdefier/mknext.git}
export NODE_MIN_VERSION=22.22.2

MKNEXT_CONFIG_CI=local
MKNEXT_CONFIG_MODE=autonomous
MKNEXT_CONFIG_PRESET=b67ek3WsVs
MKNEXT_CONFIG_REGION=sin1
MKNEXT_CONFIG_BACKEND=none
MKNEXT_CONFIG_AGENT=none
MKNEXT_CONFIG_ADDONS=''

load_config_file() {
  local file=$1
  local key
  local value

  [[ -f "$file" ]] || return 0

  while IFS='=' read -r key value; do
    case "$key" in
      ci) MKNEXT_CONFIG_CI=$value ;;
      mode) MKNEXT_CONFIG_MODE=$value ;;
      preset) MKNEXT_CONFIG_PRESET=$value ;;
      region) MKNEXT_CONFIG_REGION=$value ;;
      backend) MKNEXT_CONFIG_BACKEND=$value ;;
      agent) MKNEXT_CONFIG_AGENT=$value ;;
      addons) MKNEXT_CONFIG_ADDONS=$value ;;
      ''|'#'*) ;;
    esac
  done <"$file"
  if [[ "$MKNEXT_CONFIG_BACKEND" == none && ",${MKNEXT_CONFIG_ADDONS}," == *,supabase,* ]]; then
    MKNEXT_CONFIG_BACKEND=supabase
  fi
}

load_config() {
  load_config_file "$HOME/.config/mknext/config"
  load_config_file "$PWD/.mknext"
}

validate_config() {
  case "$MKNEXT_CONFIG_MODE" in
    autonomous|guided) ;;
    *) return 1 ;;
  esac

  case "$MKNEXT_CONFIG_CI" in
    local|github) ;;
    *) return 1 ;;
  esac
  [[ "$MKNEXT_CONFIG_PRESET" =~ ^[A-Za-z0-9]+$ ]] || return 1
  [[ "$MKNEXT_CONFIG_REGION" =~ ^[a-z]{3}[0-9]+$ ]] || return 1
  mknext_is_valid_backend "$MKNEXT_CONFIG_BACKEND" || return 1
  mknext_is_valid_agent "$MKNEXT_CONFIG_AGENT" || return 1
  if [[ -n "$MKNEXT_CONFIG_ADDONS" ]]; then
    [[ "$MKNEXT_CONFIG_ADDONS" =~ ^[a-z0-9-]+(,[a-z0-9-]+)*$ ]] || return 1
  fi
}

mknext_write_marker_file() {
  local target_file=$1
  local tmp_file="${target_file}.tmp.$$"
  {
    printf 'ci=%s\nmode=%s\npreset=%s\nregion=%s\n' \
      "$MKNEXT_CONFIG_CI" \
      "$MKNEXT_CONFIG_MODE" \
      "$MKNEXT_CONFIG_PRESET" \
      "$MKNEXT_CONFIG_REGION"
    if [[ -n "${MKNEXT_CONFIG_BACKEND:-}" && "$MKNEXT_CONFIG_BACKEND" != none ]]; then
      printf 'backend=%s\n' "$MKNEXT_CONFIG_BACKEND"
    fi
  } >"$tmp_file"
  mv "$tmp_file" "$target_file"
}

mknext_detect_pnpm_version() {
  local version=''
  command -v pnpm >/dev/null 2>&1 || return 1
  version=$(pnpm --version 2>/dev/null | tail -n 1 | tr -d '\r')
  [[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+ ]] || return 1
  printf '%s' "$version"
}

mknext_pnpm_add() {
  local dir=$1
  shift
  (
    cd "$dir" || exit 1
    if [[ "${NODE_ENV:-}" == production ]]; then
      NODE_ENV='' pnpm add "$@"
    else
      pnpm add "$@"
    fi
  )
}

mknext_run_shadcn_dlx() {
  local dir=$1
  shift
  (
    cd "$dir" || exit 1
    PNPM_CONFIG_MINIMUM_RELEASE_AGE=4320 \
      PNPM_CONFIG_MINIMUM_RELEASE_AGE_STRICT=true \
      PNPM_CONFIG_TRUST_POLICY=no-downgrade \
      PNPM_CONFIG_TRUST_POLICY_IGNORE_AFTER=43200 \
      pnpm dlx shadcn@latest "$@"
  )
}

update_knip_schema() {
  local file=$1
  local version=${2:-}
  [[ -f "$file" ]] || return 0
  if [[ -n "$version" ]] &&
    [[ "$(<"$file")" == *"\"\$schema\": \"https://unpkg.com/knip@${version}/schema.json\""* ]]; then
    return 0
  fi
  node --input-type=module - "$file" "$version" <<'NODE'
import { existsSync } from 'node:fs';
import { readFile, writeFile } from 'node:fs/promises';
import path from 'node:path';

const [file, explicitVersion] = process.argv.slice(2);
let version = explicitVersion;
if (!version) {
  const pkgPath = path.join(path.dirname(file), 'package.json');
  if (existsSync(pkgPath)) {
    const pkg = JSON.parse(await readFile(pkgPath, 'utf8'));
    const raw = pkg.devDependencies?.knip ?? pkg.dependencies?.knip ?? '';
    const clean = typeof raw === 'string' ? raw.replace(/^[~^]/, '') : '';
    if (/^\d+\.\d+\.\d+$/.test(clean)) version = clean;
  }
}
if (!version) process.exit(0);
const data = JSON.parse(await readFile(file, 'utf8'));
const nextSchema = `https://unpkg.com/knip@${version}/schema.json`;
if (
  typeof data.$schema === 'string' &&
  data.$schema.startsWith('https://unpkg.com/knip@') &&
  data.$schema !== nextSchema
) {
  data.$schema = nextSchema;
  await writeFile(file, `${JSON.stringify(data, null, 2)}\n`);
}
NODE
}

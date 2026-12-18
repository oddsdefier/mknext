#!/usr/bin/env bash

MKNEXT_CONFIG_CI=local
MKNEXT_CONFIG_MODE=autonomous
MKNEXT_CONFIG_PRESET=b67ek3WsVs
MKNEXT_CONFIG_REGION=sin1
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
      addons) MKNEXT_CONFIG_ADDONS=$value ;;
      ''|'#'*) ;;
    esac
  done <"$file"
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
  if [[ -n "$MKNEXT_CONFIG_ADDONS" ]]; then
    [[ "$MKNEXT_CONFIG_ADDONS" =~ ^[a-z0-9-]+(,[a-z0-9-]+)*$ ]] || return 1
  fi
}

mknext_has_addon() {
  local addon=$1
  [[ -n "${MKNEXT_CONFIG_ADDONS:-}" && ",${MKNEXT_CONFIG_ADDONS}," == *",$addon,"* ]]
}

mknext_register_addon() {
  local addon=$1
  if mknext_has_addon "$addon"; then
    return 0
  fi
  if [[ -n "${MKNEXT_CONFIG_ADDONS:-}" ]]; then
    MKNEXT_CONFIG_ADDONS="${MKNEXT_CONFIG_ADDONS},${addon}"
  else
    MKNEXT_CONFIG_ADDONS=$addon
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
    if [[ -n "${MKNEXT_CONFIG_ADDONS:-}" ]]; then
      printf 'addons=%s\n' "$MKNEXT_CONFIG_ADDONS"
    fi
  } >"$tmp_file"
  mv "$tmp_file" "$target_file"
}

MKNEXT_SYNC_VERSION_VARS=(
  CHANGESETS_VERSION
  CLOUDFLARE_OXLINT_CONFIG_VERSION
  CNFAST_VERSION
  CVA_VERSION
  HUSKY_VERSION
  JSDOM_VERSION
  KNIP_VERSION
  LANDMINES_VERSION
  LINT_STAGED_VERSION
  NEXT_VERSION
  OXFMT_VERSION
  OXlint_PLUGINS_VERSION
  OXlint_TSGOLINT_VERSION
  OXlint_VERSION
  REACT_COMPILER_VERSION
  REACT_DOCTOR_VERSION
  REACT_DOM_VERSION
  REACT_GRAB_VERSION
  REACT_VERSION
  SERVER_ONLY_VERSION
  TAILWIND_POSTCSS_VERSION
  TAILWIND_VERSION
  TESTING_LIBRARY_DOM_VERSION
  TESTING_LIBRARY_JEST_DOM_VERSION
  TESTING_LIBRARY_REACT_VERSION
  TESTING_LIBRARY_USER_EVENT_VERSION
  TYPESCRIPT_VERSION
  TYPES_NODE_VERSION
  TYPES_REACT_DOM_VERSION
  TYPES_REACT_VERSION
  ULTRACITE_VERSION
  VITEST_COVERAGE_V8_VERSION
  VITEST_VERSION
  VITE_REACT_VERSION
)

MKNEXT_CREATE_VERSION_VARS=(SHADCN_VERSION "${MKNEXT_SYNC_VERSION_VARS[@]}")

MKNEXT_SUPABASE_VERSION_VARS=(
  SUPABASE_CLI_VERSION
  SUPABASE_JS_VERSION
  SUPABASE_SSR_VERSION
  ZOD_VERSION
)

load_resolved_versions() {
  local _rv_output _rv_line _rv_key _rv_val _rv_count=0
  local _rv_pattern="^export ([A-Za-z_][A-Za-z0-9_]*)='([0-9]+\.[0-9]+\.[0-9]+)'$"

  _rv_output=$(node "$ROOT_DIR/lib/resolve-safe-versions.mjs" --format shell "$@") || return 1
  while IFS= read -r _rv_line; do
    [[ -n "$_rv_line" ]] || continue
    if [[ "$_rv_line" =~ $_rv_pattern ]]; then
      _rv_key=${BASH_REMATCH[1]}
      _rv_val=${BASH_REMATCH[2]}
      printf -v "$_rv_key" '%s' "$_rv_val"
      export "${_rv_key?}"
      _rv_count=$((_rv_count + 1))
    else
      log_error "invalid resolved version output: $_rv_line"
      return 1
    fi
  done <<<"$_rv_output"
  if ((_rv_count == 0)); then
    log_error 'resolver produced no version exports'
    return 1
  fi
}

update_knip_schema() {
  local file=$1
  local version=${2:-$KNIP_VERSION}
  [[ -f "$file" && -n "$version" ]] || return 0
  node --input-type=module - "$file" "$version" <<'NODE'
import { readFile, writeFile } from 'node:fs/promises';
const [file, version] = process.argv.slice(2);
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

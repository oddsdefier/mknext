#!/usr/bin/env bash

set -o errexit
set -o nounset
set -o pipefail

command -v gh >/dev/null 2>&1 || {
  printf 'error: gh is not on PATH\n' >&2
  exit 1
}

repository=''
extra_checks=()

while (($# > 0)); do
  case "$1" in
    --check)
      (($# >= 2)) || {
        printf 'error: --check requires a status check context name\n' >&2
        exit 2
      }
      extra_checks+=("$2")
      shift 2
      ;;
    --help|-h)
      printf 'Usage: %s [OWNER/REPOSITORY] [--check <context> ...]\n' "$0"
      exit 0
      ;;
    -*)
      printf 'error: unknown option: %s\n' "$1" >&2
      exit 2
      ;;
    *)
      if [[ -n "$repository" ]]; then
        printf 'error: unexpected argument: %s\n' "$1" >&2
        exit 2
      fi
      repository=$1
      shift
      ;;
  esac
done

if [[ -z "$repository" ]]; then
  repository=$(gh repo view --json nameWithOwner --jq .nameWithOwner)
fi

if [[ ! "$repository" =~ ^[^/]+/[^/]+$ ]]; then
  printf 'error: use OWNER/REPOSITORY\n' >&2
  exit 1
fi

checks_json='[{ "context": "security" }, { "context": "quality" }'
if ((${#extra_checks[@]} > 0)); then
  for check in "${extra_checks[@]}"; do
    [[ "$check" =~ ^[A-Za-z0-9._:/\ -]+$ ]] || {
      printf 'error: invalid check context: %s\n' "$check" >&2
      exit 2
    }
    checks_json+=", { \"context\": \"$check\" }"
  done
fi
checks_json+=']'

gh api \
  --method PUT \
  -H 'Accept: application/vnd.github+json' \
  -H 'X-GitHub-Api-Version: 2022-11-28' \
  "repos/$repository/branches/main/protection" \
  --input - <<JSON
{
  "required_status_checks": {
    "strict": true,
    "checks": $checks_json
  },
  "enforce_admins": true,
  "required_pull_request_reviews": {
    "dismiss_stale_reviews": true,
    "require_code_owner_reviews": false,
    "required_approving_review_count": 1
  },
  "restrictions": null,
  "required_linear_history": true,
  "allow_force_pushes": false,
  "allow_deletions": false,
  "required_conversation_resolution": true
}
JSON

printf 'Protected main in %s\n' "$repository"

#!/usr/bin/env bash
# docling — convert documents (docx, pptx, pdf, html, …) to Markdown via docling-serve
set -euo pipefail

resolve_script_dir() {
  local source="${BASH_SOURCE[0]:-$0}"
  while [[ -L "$source" ]]; do
    local dir
    dir="$(cd "$(dirname "$source")" && pwd)"
    source="$(readlink "$source")"
    [[ "$source" == /* ]] || source="$dir/$source"
  done
  cd "$(dirname "$source")" && pwd
}

_BIN="$(resolve_script_dir)"
# shellcheck source=.cli-common.sh
source "$_BIN/.cli-common.sh"

DOCLING_URL=${DOCLING_URL:-https://docling.soilytix.com}

usage() {
  say "Usage: docling [-t md|json|html|text] [-o OUT] FILE…"
  say ""
  say "  Writes <stem>.<ext> next to each input. No FILE opens a picker."
  say ""
  say "  -t, --to FORMAT   md (default), json, html, text"
  say "  -o, --out PATH    output file, or - for stdout (single input only)"
  say "  -f, --force       overwrite an existing output"
  say ""
  say "  Auth: IAP only admits service accounts programmatically, so the token is"
  say "  minted by impersonating DOCLING_SA for audience DOCLING_IAP_CLIENT_ID"
  say "  (env or ~/.config/shell/secrets.zsh). DOCLING_URL overrides the host."
}

to=md out="" force=false files=()
while [[ $# -gt 0 ]]; do
  case "$1" in
    -t|--to) to=${2:?}; shift 2 ;;
    -o|--out) out=${2:?}; shift 2 ;;
    -f|--force) force=true; shift ;;
    -h|--help) usage; exit 0 ;;
    -*) usage; die "unknown option: $1" ;;
    *) files+=("$1"); shift ;;
  esac
done

case "$to" in
  md) ext=md key=md_content ;;
  json) ext=json key=json_content ;;
  html) ext=html key=html_content ;;
  text) ext=txt key=text_content ;;
  *) die "unknown format: $to" ;;
esac

require_cmd curl
require_cmd jq
require_cmd gcloud

if [[ ${#files[@]} -eq 0 ]]; then
  [[ -t 0 && -t 2 ]] || { usage; die "no input file"; }
  picked=$(cli_gum file --file) || exit 1
  files=("$picked")
fi
[[ -z "$out" || ${#files[@]} -eq 1 ]] || die "-o takes a single input"

sa=$(require_secret DOCLING_SA "service account with iap.httpsResourceAccessor on the docling backend")
aud=$(require_secret DOCLING_IAP_CLIENT_ID "OAuth client id of the gateway's IAP")

# The token goes to curl through a header file, never argv.
hdr=$(mktemp)
trap 'rm -f "$hdr" "${body:-}"' EXIT
chmod 600 "$hdr"
token=$(gcloud auth print-identity-token --impersonate-service-account="$sa" \
  --audiences="$aud" --include-email 2>/dev/null) || die "could not mint an ID token as $sa"
printf 'Authorization: Bearer %s\n' "$token" >"$hdr"

body=$(mktemp)
for f in "${files[@]}"; do
  [[ -r "$f" ]] || { warn "not readable: $f"; continue; }
  dest=${out:-"${f%.*}.$ext"}
  if [[ "$dest" != - && -e "$dest" && "$force" != true ]]; then
    skip "$dest exists (-f to overwrite)"
    continue
  fi

  curl_args=(-sS -o "$body" -w '%{http_code}' -H @"$hdr"
    -F "files=@$f" -F "to_formats=$to" "$DOCLING_URL/v1/convert/file")
  if cli_can_gum; then
    code=$(cli_gum spin --show-stdout --title "Converting $(basename "$f")" -- curl "${curl_args[@]}") || code=000
  else
    code=$(curl "${curl_args[@]}") || code=000
  fi

  if [[ "$code" != 200 ]]; then
    warn "$f: HTTP $code $(jq -r '.detail // empty' "$body" 2>/dev/null | head -c 300)"
    continue
  fi
  status=$(jq -r '.status' "$body")
  [[ "$status" == success ]] || warn "$f: $status $(jq -c '.errors' "$body")"

  if [[ "$dest" == - ]]; then
    jq -r --arg k "$key" '.document[$k] | if type == "string" then . else tojson end' "$body"
  else
    jq -r --arg k "$key" '.document[$k] | if type == "string" then . else tojson end' "$body" >"$dest"
    ok "$dest"
  fi
done

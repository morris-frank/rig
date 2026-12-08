#!/usr/bin/env bash
# Claude Code otelHeadersHelper: print the OTLP auth header as JSON.
# The Grafana Cloud token lives in ~/.config/shell/secrets.zsh, never in
# settings.json (tracked), so it is read here at runtime instead.
set -euo pipefail
var=GRAFANA_OTLP_BASIC_AUTH
value=${!var:-}
if [[ -z "$value" ]]; then
  file=${CLI_SECRETS_FILE:-$HOME/.config/shell/secrets.zsh}
  [[ -r "$file" ]] || { echo "otel-headers: $file not readable" >&2; exit 1; }
  # shellcheck source=/dev/null
  value=$(set +eu; source "$file" >/dev/null 2>&1; printf '%s' "${!var:-}")
fi
[[ -n "$value" ]] || { echo "otel-headers: $var not set" >&2; exit 1; }
jq -cn --arg v "Basic $value" '{Authorization: $v}'

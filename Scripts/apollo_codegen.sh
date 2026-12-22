#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."
: "${GITHUB_TOKEN:?GITHUB_TOKEN required}"

if [[ -z "${APOLLO_BIN:-}" ]]; then
  # The pinned Apollo package includes its matching CLI release.
  swift package resolve --force-resolved-versions
  tools="$(mktemp -d)"
  trap 'rm -f "$tools/apollo-ios-cli"; rmdir "$tools"' EXIT
  tar -xzf .build/checkouts/apollo-ios/CLI/apollo-ios-cli.tar.gz -C "$tools" apollo-ios-cli
  APOLLO_BIN="$tools/apollo-ios-cli"
fi

./Scripts/clean_schema.sh
"$APOLLO_BIN" generate --path apollo-codegen.json

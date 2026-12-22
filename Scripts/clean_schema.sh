#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."
mkdir -p GraphQL
node Scripts/json_to_sdl.js GraphQL/schema.json GraphQL/schema.graphqls --fetch

#!/bin/bash
set -e

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
cd "$SCRIPT_DIR"

nvim --headless -u tests/minimal.vim \
  -c "lua require('plenary.busted')" \
  -c "PlenaryBustedFile tests/review_spec.lua"

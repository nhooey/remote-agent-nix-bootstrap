#!/usr/bin/env bash
set -euo pipefail

tests_dir="$1"
if [ -d "$tests_dir/unit" ]; then
  tests_dir="$tests_dir/unit"
fi
bats --timing "$tests_dir"

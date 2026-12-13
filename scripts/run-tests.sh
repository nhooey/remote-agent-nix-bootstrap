#!/usr/bin/env bash
set -euo pipefail

tests_dir="$1"
bats --timing "$tests_dir"

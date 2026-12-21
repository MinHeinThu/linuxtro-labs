#!/usr/bin/env bash
set -euo pipefail
mkdir -p /var/tmp/lt_smoke_test/workspace
printf 'BROKEN\n' > /var/tmp/lt_smoke_test/workspace/ready.txt

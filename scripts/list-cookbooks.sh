#!/bin/bash
# List the cookbooks that at least one role includes on the given platform.
# Usage: scripts/list-cookbooks.sh <linux|darwin>
set -euo pipefail

cd "$(dirname "$0")/../mitamae/roles"

case "${1:-}" in
linux) roles='pine bamboo plum palm devcontainer' ;;
darwin) roles='belle pc137 hercules' ;;
*)
	echo "Usage: $0 <linux|darwin>" >&2
	exit 1
	;;
esac

for role in $roles; do
	sed -nE "s|^include_recipe '../../cookbooks/([^']+)'.*|\1|p" "$role/default.rb"
done | sort -u

#!/bin/bash
# Provision this host with a single cookbook, then validate it with goss.
# Usage: scripts/verify-cookbook.sh <cookbook>
#
# WARNING: this installs software on the host. Run it in a disposable
# container or CI runner.
set -euo pipefail

cookbook="${1:?Usage: $0 <cookbook>}"

cd "$(dirname "$0")/../mitamae"
mitamae_dir="$PWD"
gossfile="cookbooks/${cookbook}/goss.yaml"

if [ ! -f "cookbooks/${cookbook}/default.rb" ]; then
	echo "Error: cookbook '${cookbook}' not found" >&2
	exit 1
fi

is_container=false
[ "$(uname)" = Linux ] && is_container=true

work_dir="$(mktemp -d)"
trap 'rm -rf "$work_dir"' EXIT

cat >"$work_dir/recipe.rb" <<EOC
node.reverse_merge!(
  is_container: ${is_container},
  editor_features: {
    lsp: true,
    basic_amenities: true,
    lazygit: true,
    prisma_dev: true,
    render_md: true,
    ai: true,
    rich_presence: true
  }
)
include_recipe '${mitamae_dir}/cookbooks/${cookbook}'
EOC

bin/setup
bin/mitamae local lib/custom_resources.rb "$work_dir/recipe.rb"

if [ ! -f "$gossfile" ]; then
	echo "No goss.yaml for ${cookbook}: a successful install is the only check"
	exit 0
fi

# NOTE: goss is installed after the cookbook so that nothing it pulls in can
# satisfy a dependency the cookbook failed to declare.
bin/mitamae local lib/custom_resources.rb cookbooks/goss/default.rb

# The cookbook under test does not set up a login shell, so load the PATH that
# every role gets from the shell-env cookbook.
# shellcheck disable=SC2016
GOSS_USE_ALPHA=1 sh -c '. "$1"; exec goss --gossfile "$2" validate' sh \
	cookbooks/shell-env/files/.shell-env.sh "$gossfile"

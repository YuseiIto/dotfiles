#!/bin/bash
# Verify many cookbooks one at a time, each isolated from the others, and
# report every result instead of stopping at the first failure.
# Usage: scripts/survey-cookbooks.sh <linux|darwin> <output-dir> <cookbook>...
#
# Linux runs each cookbook in a fresh container. macOS has no equivalent, so
# each cookbook gets an empty HOME and the Homebrew packages it added are
# removed afterwards. Software preinstalled on the macOS runner stays visible
# and can still hide an undeclared dependency.
set -euo pipefail

usage="Usage: $0 <linux|darwin> <output-dir> <cookbook>..."
platform="${1:?$usage}"
out_dir="${2:?$usage}"
shift 2

cd "$(dirname "$0")/.."
repo_root="$PWD"
mkdir -p "$out_dir"
out_dir="$(cd "$out_dir" && pwd)"
results="$out_dir/results.tsv"
: >"$results"

image=dotfiles-cookbook-base

build_base_image() {
	local base
	base="$(sed -n 's/^FROM //p' docker/Dockerfile.pine)"
	docker build -q -t "$image" - <<EOC
FROM ${base}
ENV DEBIAN_FRONTEND=noninteractive
RUN apt-get update && apt-get install -y sudo curl ca-certificates tar
RUN echo "ubuntu ALL=(ALL) NOPASSWD:ALL" > /etc/sudoers.d/ubuntu && chmod 0440 /etc/sudoers.d/ubuntu
USER ubuntu
ENV HOME=/home/ubuntu USER=ubuntu LOGNAME=ubuntu LANG=C.UTF-8
EOC
}

verify_linux() {
	# shellcheck disable=SC2016
	docker run --rm -v "$repo_root:/src:ro" "$image" bash -c '
		set -eu
		mkdir "$HOME/dotfiles"
		tar -C /src --exclude=.git --exclude="mitamae/bin/mitamae*" -cf - . | tar -C "$HOME/dotfiles" -xf -
		exec "$HOME/dotfiles/scripts/verify-cookbook.sh" "$1"
	' bash "$1"
}

list_brew_packages() {
	brew list --formula -1 | sed 's/^/formula /'
	brew list --cask -1 | sed 's/^/cask /'
}

verify_darwin() {
	local cookbook="$1" before after home status=0
	before="$(mktemp)"
	after="$(mktemp)"
	home="$(mktemp -d)"
	list_brew_packages | sort >"$before"

	HOME="$home" scripts/verify-cookbook.sh "$cookbook" || status=$?

	list_brew_packages | sort >"$after"
	comm -13 "$before" "$after" | while read -r kind package; do
		brew uninstall --force --ignore-dependencies "--$kind" "$package" </dev/null ||
			echo "::warning::could not remove $kind $package after $cookbook"
	done
	sudo rm -rf "$home"
	rm -f "$before" "$after"
	return "$status"
}

case "$platform" in
linux)
	build_base_image
	;;
darwin)
	# Removing packages is only acceptable on a throwaway runner.
	if [ -z "${GITHUB_ACTIONS:-}" ]; then
		echo "Error: darwin uninstalls Homebrew packages; run it in CI only" >&2
		exit 1
	fi
	export HOMEBREW_NO_AUTO_UPDATE=1
	;;
*)
	echo "$usage" >&2
	exit 1
	;;
esac

failed=0
for cookbook in "$@"; do
	log="$out_dir/$cookbook.log"
	start=$SECONDS
	echo "::group::$cookbook"
	if "verify_$platform" "$cookbook" >"$log" 2>&1; then
		status=pass
	else
		status=FAIL
		failed=$((failed + 1))
		tail -n 40 "$log"
	fi
	echo "::endgroup::"
	printf '%s\t%s\t%s\n' "$cookbook" "$status" "$((SECONDS - start))" | tee -a "$results"
done

if [ -n "${GITHUB_STEP_SUMMARY:-}" ]; then
	{
		echo '| Cookbook | Result | Seconds |'
		echo '| --- | --- | --- |'
		awk -F '\t' '{ printf "| %s | %s | %s |\n", $1, $2, $3 }' "$results"
	} >>"$GITHUB_STEP_SUMMARY"
fi

echo "$failed of $# cookbooks failed"
[ "$failed" -eq 0 ]

# Normalize architecture naming across all roles
node[:os_arch] = case node[:kernel][:machine]
                 when 'aarch64', 'arm64' then 'arm64'
                 when 'x86_64' then 'x86_64'
                 else raise "Unsupported architecture: #{node[:kernel][:machine]}"
                 end

# Abort the run when a cookbook is executed on a platform it does not support.
#
# Cookbooks are only ever included in roles whose platform they target, so
# reaching this means the role/platform combination is misconfigured. Failing
# loudly surfaces the mistake immediately instead of silently skipping the
# installation and leaving a half-provisioned host. Pass `node[:platform]` so
# the message names the offending platform.
define :unsupported_platform! do
  raise "Unsupported platform: #{params[:name]}"
end

# Symlink dotfiles to the user's home directory
# Pass `cookbook_dir: File.dirname(__FILE__)` from the calling cookbook so the files/ path resolves correctly.
define :dotfile, source: nil, cookbook_dir: nil do
  source_file = params[:source] || params[:name]
  dir = params[:cookbook_dir]

  link File.join(ENV['HOME'], params[:name]) do
    to File.join(dir, 'files', source_file)
    force true
  end
end

# Symlink configuration files to the user's .config directory
# Source files are resolved from the repository root's .config/ directory.
define :dotconfig, source: nil do
  source_file = params[:source] || params[:name]
  config_dir = File.join(ENV['HOME'], '.config')

  # Ensure .config directory exists
  directory config_dir

  link File.join(config_dir, params[:name]) do
    to File.expand_path("../../.config/#{source_file}", File.dirname(__FILE__))
    force true
  end
end

# Install a Python tool via uv
#
# `python` pins the interpreter for tools whose dependencies lag behind the
# newest CPython uv would otherwise pick.
define :uv_tool_package, bin_name: nil, python: nil do
  include_recipe File.expand_path('../cookbooks/uv', File.dirname(__FILE__))

  pkg_name = params[:name]
  cmd_name = params[:bin_name] || pkg_name
  python_opt = params[:python] ? " --python #{params[:python]}" : ''

  execute "uv tool install #{pkg_name}" do
    command "uv tool install#{python_opt} #{pkg_name}"
    not_if "command -v #{cmd_name} >/dev/null 2>&1"
  end
end

# Install a Rust binary via cargo
define :cargo_package, bin_name: nil do
  include_recipe File.expand_path('../cookbooks/rust', File.dirname(__FILE__))

  pkg_name = params[:name]
  cmd_name = params[:bin_name] || pkg_name
  home = ENV['HOME']

  execute "cargo install #{pkg_name}" do
    command "bash -c 'source #{home}/.cargo/env && cargo install #{pkg_name}'"
    not_if "test -f #{home}/.cargo/bin/#{cmd_name}"
  end
end

# Install a macOS application via Homebrew Cask.
#
# `source` overrides only what is handed to `brew install`, for casks living in
# a third-party tap: since Homebrew 6.0 an untrusted tap is loaded only when the
# cask is named in full, but the Caskroom -- and so `brew list --cask` and the
# package audit -- knows it by its bare token either way.
define :brew_cask, source: nil do
  cask_name = params[:name]
  execute "install #{cask_name} via homebrew cask" do
    command "brew install --cask #{params[:source] || cask_name}"
    not_if "brew list --cask #{cask_name} >/dev/null 2>&1"
  end
end

# Install a Node.js package globally via npm
define :npm_global_package, version: nil, bin_name: nil do
  include_recipe File.expand_path('../cookbooks/nodenv', File.dirname(__FILE__))

  pkg_name = params[:name]
  version_suffix = params[:version] ? "@#{params[:version]}" : ''

  # Package name and binary name may differ (e.g., opencode-ai -> opencode)
  cmd_name = params[:bin_name] || pkg_name

  execute "npm install -g #{pkg_name}#{version_suffix}" do
    not_if "command -v #{cmd_name} >/dev/null 2>&1"
    notifies :run, "execute[nodenv rehash for #{pkg_name}]"
  end

  # Rehash nodenv shims after installing a new global package (`notifies`)
  execute "nodenv rehash for #{pkg_name}" do
    command "rm -f #{ENV['HOME']}/.nodenv/shims/.nodenv-shim && nodenv rehash"
    action :nothing
  end
end

# Run an upstream installer script (the `curl ... | sh` kind).
#
# Downloads the script before running it: in a pipeline the shell's exit status
# hides a failed curl, so an empty script would count as a successful install.
#
# The whole script is retried, because installers download more files themselves
# and curl's own retries do not cover those. For an installer that can exit 0
# without finishing, `completed_if` is a command that must also succeed. For one
# that cannot resume, `cleanup` removes the partial install after a failed
# attempt.
#
#   installer_script 'Install foo' do
#     url    'https://example.com/install.sh'
#     args   '--yes'
#     not_if 'command -v foo'
#   end
define :installer_script, url: nil, shell: 'sh', args: '', env: '', completed_if: 'true', cleanup: 'true', user: nil, not_if: nil do
  execute params[:name] do
    command <<~EOC
      set -eu
      work_dir="$(mktemp -d)"
      trap 'rm -rf "$work_dir"' EXIT
      curl --proto '=https' --tlsv1.2 --retry 5 --retry-all-errors -fsSL -o "$work_dir/install.sh" '#{params[:url]}'
      attempt=1
      until env #{params[:env]} #{params[:shell]} "$work_dir/install.sh" #{params[:args]} </dev/null && #{params[:completed_if]}; do
        #{params[:cleanup]}
        [ "$attempt" -lt 3 ] || exit 1
        attempt=$((attempt + 1))
        sleep 10
      done
    EOC
    user params[:user] if params[:user]
    not_if params[:not_if] if params[:not_if]
  end
end

# Configure a third-party APT repository on Debian/Ubuntu.
#
# Centralizes the "fetch signing key -> write sources.list -> apt-get update"
# boilerplate that every external-repo cookbook used to hand-roll, where the
# keyring location and arch pinning drifted arbitrarily. The signing key is
# normalized to binary with `gpg --dearmor` (which accepts both ASCII-armored
# and already-binary keys) and stored under /etc/apt/keyrings as `<name>.gpg`.
# Normalizing matters: apt's `signed-by` is extension-sensitive and rejects an
# armored key behind a `.gpg` name (NO_PUBKEY), so always dearmoring is what
# lets a single `.gpg` convention work for every upstream key. The source is
# scoped to that key via `signed-by` and pinned to the host architecture.
#
#   apt_repository 'docker' do
#     key_url "https://download.docker.com/linux/#{node[:platform]}/gpg"
#     repo    "https://download.docker.com/linux/#{node[:platform]} stable"
#   end
#
# `repo` is everything after the `[options]` block of the sources line, so it
# may embed shell (e.g. the distro codename via `$(. /etc/os-release; ...)`).
define :apt_repository, key_url: nil, repo: nil do
  name = params[:name]
  keyring = "/etc/apt/keyrings/#{name}.gpg"
  list = "/etc/apt/sources.list.d/#{name}.list"

  # The command below relies on curl (download), ca-certificates (TLS), and
  # gnupg (`gpg --dearmor`). Install them explicitly so the cookbook works on a
  # minimal base image instead of assuming these tools happen to be present.
  %w[ca-certificates curl gnupg].each do |pkg|
    package pkg do
      user 'root'
    end
  end

  execute "Add #{name} APT repository" do
    command <<~EOC
      install -d -m 0755 /etc/apt/keyrings
      curl -fsSL #{params[:key_url]} | gpg --dearmor --yes -o #{keyring}
      chmod a+r #{keyring}
      echo "deb [arch=$(dpkg --print-architecture) signed-by=#{keyring}] #{params[:repo]}" > #{list}
      apt-get update
    EOC
    user 'root'
    not_if "test -f #{list}"
  end
end

# Release asset digests pinned as `'<tag>@<sha256>'` for Renovate's
# github-release-attachments datasource.
#
# A module rather than a top-level `def`: mitamae evaluates each recipe file in
# its own RecipeContext, so a method defined here would not reach cookbooks.
module ReleasePin
  # Returns the sha256 half of `pin`, or raises naming `label` unless the pin
  # is `'<tag>@<64 lowercase hex>'`.
  #
  # NOTE: Called at evaluation time so a bad pin for the host's arch fails the
  # run before any download, with a message naming the pin. Left to the shell,
  # sha256sum would reject it only as "no properly formatted checksum lines",
  # and macOS's `shasum -a 256 -c` picks the algorithm from the digest length,
  # so a 40-hex value would pass as SHA-1. Lowercase is required because
  # renovate.json's matchString reads only [0-9a-f].
  def self.sha256(pin, label)
    raise "#{label}: pin must be '<tag>@<64 lowercase hex>', got #{pin.inspect}" unless pin.to_s.match?(/\A[^@]+@[0-9a-f]{64}\z/)

    pin.split('@', 2).last
  end

  # `sha256` of whichever pin matches `os_arch` (a normalized node[:os_arch]).
  def self.for_arch(os_arch, label, arm64:, x86_64:)
    sha256(os_arch == 'arm64' ? arm64 : x86_64, "#{label} #{os_arch}")
  end
end

# Install a single executable from a GitHub release into /usr/local/bin.
#
# Collapses the "resolve arch -> build download URL -> curl -> unpack ->
# install -> chmod" boilerplate that every prebuilt-binary cookbook used to
# hand-roll. Crucially it derives the architecture from the already-normalized
# `node[:os_arch]` instead of re-deriving it with a shell `uname -m` case, which
# several cookbooks did and which drifted out of sync with lib's normalization.
#
# Upstreams disagree on how they spell the arch in the asset name (arm64 vs
# aarch64, x86_64 vs amd64 vs x64), so the asset file name per arch is passed
# verbatim via `arm64_name` / `x86_64_name` rather than assembled here. The tag
# is assumed to be `v<version>`, which matches every release this repo pins.
#
# The unpack strategy is inferred from the asset's extension so callers never
# describe how the binary is packed, only its name:
#   - `.tar.gz` / `.tgz` -> extract the `archive_member` binary (defaults to bin)
#   - `.zip`             -> extract the `archive_member` binary (defaults to bin)
#   - `.gz`              -> gunzip a single compressed binary
#   - anything else      -> treat the asset as the raw executable
#
# `arm64_sha256` / `x86_64_sha256` pin each asset as `'<tag>@<sha256>'`; the
# download is rejected unless it matches; `ReleasePin` validates the pin. The
# tag must be the exact release tag, `v` included: Renovate's
# github-release-attachments datasource finds the asset in that release whose
# hash equals the digest, then hashes the new release's asset whose name has
# the old version replaced by the new one. If no asset in the old release
# matches, it silently keeps the old digest while bumping the tag, and the
# install then fails closed; if the new release lacks the renamed asset, it
# skips the update with a warning. renovate.json's matchString reads tag and
# digest from one string literal. Annotate each with a `# renovate:` comment.
#
# Targets Debian/Ubuntu (installs curl via apt, writes as root). macOS variants
# of these tools come from Homebrew, so call this only from the Linux branch.
#
#   # renovate: datasource=github-releases depName=jesseduffield/lazygit extractVersion=^v(?<version>.+)$
#   lazygit_version = '1.2.3'
#
#   github_release_binary 'lazygit' do
#     repo           'jesseduffield/lazygit'
#     version        lazygit_version
#     arm64_name     "lazygit_#{lazygit_version}_Linux_arm64.tar.gz"
#     x86_64_name    "lazygit_#{lazygit_version}_Linux_x86_64.tar.gz"
#     archive_member 'lazygit'
#     # renovate: datasource=github-release-attachments depName=jesseduffield/lazygit
#     arm64_sha256   'v1.2.3@<sha256 of the arm64 asset>'
#     # renovate: datasource=github-release-attachments depName=jesseduffield/lazygit
#     x86_64_sha256  'v1.2.3@<sha256 of the x86_64 asset>'
#     not_if         "lazygit --version 2>/dev/null | grep -q '#{lazygit_version}'"
#   end
define :github_release_binary,
       repo: nil,
       version: nil,
       bin_name: nil,
       arm64_name: nil,
       x86_64_name: nil,
       arm64_sha256: nil,
       x86_64_sha256: nil,
       archive_member: nil,
       not_if: nil do
  bin = params[:bin_name] || params[:name]
  asset = node[:os_arch] == 'arm64' ? params[:arm64_name] : params[:x86_64_name]
  sha256 = ReleasePin.for_arch(node[:os_arch], "github_release_binary[#{bin}]",
                               arm64: params[:arm64_sha256], x86_64: params[:x86_64_sha256])
  url = "https://github.com/#{params[:repo]}/releases/download/v#{params[:version]}/#{asset}"
  dest = "/usr/local/bin/#{bin}"
  # Paths inside the mktemp dir that the command below creates as $work_dir.
  tmp = '$work_dir/asset'
  unpacked = '$work_dir/bin'

  member = params[:archive_member] || bin
  zip = asset.end_with?('.zip')

  # Unpack into the work dir and install from there, so a failed extraction
  # leaves the installed binary intact instead of truncating it. Every branch
  # leaves a file without the exec bit (a redirect or curl's own output), so
  # `install -m 0755` is what makes it executable.
  unpack =
    if asset.end_with?('.tar.gz', '.tgz')
      # -O (and unzip's -p below) streams just the member to stdout, so other
      # files in the archive are never written.
      "tar -xzf \"#{tmp}\" -O #{member} > \"#{unpacked}\""
    elsif zip
      "unzip -p \"#{tmp}\" #{member} > \"#{unpacked}\""
    elsif asset.end_with?('.gz')
      "gunzip -c \"#{tmp}\" > \"#{unpacked}\""
    else
      "mv \"#{tmp}\" \"#{unpacked}\""
    end

  (zip ? %w[curl unzip] : %w[curl]).each do |pkg|
    package pkg do
      user 'root'
    end
  end

  execute "Install #{bin} from GitHub release" do
    # NOTE: runs as root, so stage in a private mktemp dir rather than a fixed
    # /tmp path another local user could pre-create as a symlink.
    # The `test -s` guard exists because `tar -O` exits 0 with no output when
    # the member is a symlink or directory, which would install an empty file.
    command <<~EOC
      set -eu
      work_dir="$(mktemp -d)"
      trap 'rm -rf "$work_dir"' EXIT
      curl -fsSL -o "#{tmp}" "#{url}"
      echo "#{sha256}  #{tmp}" | sha256sum -c -
      #{unpack}
      test -s "#{unpacked}" || {
        echo "#{bin}: '#{member}' unpacked empty from #{asset}" >&2
        exit 1
      }
      install -m 0755 "#{unpacked}" #{dest}
    EOC
    user 'root'
    not_if params[:not_if] if params[:not_if]
  end
end

# Install a system package with platform-specific name overrides
# Automatically handles debian/ubuntu vs darwin platform differences.
# Supports packages with the same name across platforms (e.g., ffmpeg)
# or different names (e.g., sqlite3 on debian, sqlite on darwin).
# Set `darwin_cask true` when the macOS counterpart ships as a Homebrew
# Cask (e.g., kicad, freecad, openscad) instead of a regular formula.
define :cross_platform_package, darwin_name: nil, debian_name: nil, darwin_cask: false do
  pkg = params[:name]
  if %w[ubuntu debian].include?(node[:platform])
    package(params[:debian_name] || pkg) { user 'root' }
  elsif node[:platform] == 'darwin'
    if params[:darwin_cask]
      cask_name = params[:darwin_name] || pkg
      execute "install #{cask_name} via homebrew cask" do
        command "brew install --cask #{cask_name}"
        not_if "brew list --cask #{cask_name} >/dev/null 2>&1"
      end
    else
      package(params[:darwin_name] || pkg)
    end
  else
    unsupported_platform! node[:platform]
  end
end

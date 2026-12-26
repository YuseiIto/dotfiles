# renovate: datasource=github-releases depName=neovim/neovim extractVersion=^v(?<version>.+)$
nvim_version = '0.13.0'

case node[:platform]
when 'darwin'
  package 'neovim'
when 'ubuntu', 'debian'

  # Ensure curl is installed for downloading Neovim tarball
  package 'curl' do
    user 'root'
  end

  nvim_release = "nvim-linux-#{node[:os_arch]}"
  nvim_sha256 = ReleasePin.for_arch(
    node[:os_arch], 'neovim',
    # renovate: datasource=github-release-attachments depName=neovim/neovim
    arm64: 'v0.13.0@2b7008f7f7dbf794b5d9e9a21422d629b4e46df98954b67eca1e0700c21f98b8',
    # renovate: datasource=github-release-attachments depName=neovim/neovim
    x86_64: 'v0.13.0@c5729f72f4e1928b5a986237f6b9e0751471724734389c3d6110dab857a805a0'
  )
  nvim_archive = "#{nvim_release}.tar.gz"
  url = "https://github.com/neovim/neovim/releases/download/v#{nvim_version}/#{nvim_archive}"

  execute 'Install neovim binary' do
    command <<~EOC
      set -eu
      work_dir="$(mktemp -d)"
      trap 'rm -rf "$work_dir"' EXIT
      curl -fsSL -o "$work_dir/#{nvim_archive}" #{url}
      echo "#{nvim_sha256}  $work_dir/#{nvim_archive}" | sha256sum -c -
      tar -C /opt -xzf "$work_dir/#{nvim_archive}"
    EOC
    user 'root'
    not_if "/opt/#{nvim_release}/bin/nvim --version | grep -q 'NVIM v#{nvim_version}'" # Skip if the correct version is already installed
  end

  # Create a symlink to make nvim accessible for all users
  link '/usr/local/bin/nvim' do
    to "/opt/#{nvim_release}/bin/nvim"
    user 'root'
    force true
  end

when 'arch'
  package 'neovim' do
    user 'root'
  end
else
  unsupported_platform! node[:platform]
end

home = ENV['HOME']

# lazy.nvim and its plugins are cloned with git
include_recipe '../git'

# tree-sitter CLI is required for compiling parsers without prebuilt binaries
include_recipe '../../cookbooks/tree-sitter'

# The CLI needs a C compiler, which macOS already has through Homebrew's
# Command Line Tools. Variants without the parsers stay free of the toolchain.
needs_compiler = %w[ubuntu debian].include?(node[:platform]) && node[:editor_features][:basic_amenities]
include_recipe '../build-essential' if needs_compiler

dotconfig 'nvim'

# Roleで定義されたフラグを元に features.lua を生成
template "#{home}/.config/nvim/lua/features.lua" do
  source 'templates/features.lua.erb'
  variables(
    editor_features: node[:editor_features]
  )
end

# Clean up packer.nvim artifacts left from the previous plugin manager
file "#{home}/.config/nvim/plugin/packer_compiled.lua" do
  action :delete
end

execute 'Remove packer.nvim install dir' do
  command "rm -rf #{home}/.local/share/nvim/site/pack/packer"
  only_if "test -d #{home}/.local/share/nvim/site/pack/packer"
end

# NOTE: Written only after a complete install. A plugin directory would also
# exist after a partial one, and the next run would then skip the rest.
nvim_state_dir = "#{home}/.local/state/nvim"
provisioned_stamp = "#{nvim_state_dir}/dotfiles-provisioned"

execute 'Install neovim plugins via lazy.nvim' do
  # `restore` installs the commits in lazy-lock.json. `sync` would take the
  # latest upstream ones, so a plugin release could break provisioning.
  command <<~EOC
    set -eu
    nvim --headless "+Lazy! restore" "+lua require('provision').finish()" +qa
    mkdir -p #{nvim_state_dir}
    touch #{provisioned_stamp}
  EOC
  not_if "test -f #{provisioned_stamp}"
end

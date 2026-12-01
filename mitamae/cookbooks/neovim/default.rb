# renovate: datasource=github-releases depName=neovim/neovim extractVersion=^v(?<version>.+)$
nvim_version = '0.12.7'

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
    arm64: 'v0.12.7@30a7b798b35426f6d3197c6b780f6f3860125c14f8cc12d10df1d43e60aee4eb',
    # renovate: datasource=github-release-attachments depName=neovim/neovim
    x86_64: 'v0.12.7@bb488a65a18b75c4bf35f128ac91b962eab845ba0e89685f33609b70f6090a12'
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

# tree-sitter CLI is required for compiling parsers without prebuilt binaries
include_recipe '../../cookbooks/tree-sitter'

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

execute 'Install neovim plugins via lazy.nvim' do
  command 'nvim --headless "+Lazy! sync" +qa'
  not_if "test -d #{home}/.local/share/nvim/lazy/onedark.nvim"
end

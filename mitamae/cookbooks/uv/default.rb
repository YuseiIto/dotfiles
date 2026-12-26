if node[:platform] == 'darwin'
  package 'uv'
elsif %w[ubuntu debian].include?(node[:platform])
  installer_script 'Install uv' do
    url 'https://astral.sh/uv/install.sh'
    not_if 'command -v uv'
  end
else
  unsupported_platform! node[:platform]
end

# Ensure ~/.local/bin is in PATH for subsequent recipes in this mitamae run
uv_bin_dir = "#{ENV['HOME']}/.local/bin"
ENV['PATH'] = "#{uv_bin_dir}:#{ENV['PATH']}" unless ENV['PATH'].include?(uv_bin_dir)

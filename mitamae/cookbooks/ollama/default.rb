if node[:platform] == 'darwin'
  package 'ollama'
elsif %w[ubuntu debian].include?(node[:platform])
  include_recipe '../zstd' # ollama installer depends on zstd
  installer_script 'Install ollama via official installer' do
    url 'https://ollama.com/install.sh'
    user 'root'
    not_if 'command -v ollama'
  end
else
  unsupported_platform! node[:platform]
end

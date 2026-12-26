if node[:platform] == 'darwin'
  package 'starship'
elsif %w[ubuntu debian].include?(node[:platform])
  installer_script 'Install starship via official installer' do
    url 'https://starship.rs/install.sh'
    args '--yes'
    user 'root'
    not_if 'command -v starship'
  end
else
  unsupported_platform! node[:platform]
end

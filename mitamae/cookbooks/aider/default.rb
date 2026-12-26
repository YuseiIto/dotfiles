if node[:platform] == 'darwin'
  package 'aider'
elsif %w[ubuntu debian].include?(node[:platform])
  installer_script 'Install aider via official installer' do
    url 'https://aider.chat/install.sh'
    not_if 'command -v aider'
  end
else
  unsupported_platform! node[:platform]
end

if node[:platform] == 'darwin'
  package 'arduino-cli'
elsif %w[ubuntu debian].include?(node[:platform])
  installer_script 'Install arduino-cli via official installer' do
    url 'https://raw.githubusercontent.com/arduino/arduino-cli/master/install.sh'
    env 'BINDIR=/usr/local/bin'
    user 'root'
    not_if 'command -v arduino-cli'
  end
else
  unsupported_platform! node[:platform]
end

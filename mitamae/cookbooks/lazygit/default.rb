if node[:platform] == 'darwin'
  package 'lazygit'
elsif %w[ubuntu debian].include?(node[:platform])
  # renovate: datasource=github-releases depName=jesseduffield/lazygit extractVersion=^v(?<version>.+)$
  lazygit_version = '0.69.0'

  github_release_binary 'lazygit' do
    repo 'jesseduffield/lazygit'
    version lazygit_version
    arm64_name "lazygit_#{lazygit_version}_Linux_arm64.tar.gz"
    x86_64_name "lazygit_#{lazygit_version}_Linux_x86_64.tar.gz"
    archive_member 'lazygit'
    # renovate: datasource=github-release-attachments depName=jesseduffield/lazygit
    arm64_sha256 'v0.69.0@ab0770a6fc15f30642f0840b7fa36c50f718b153c4c1d5f81516249b8b3f6f93'
    # renovate: datasource=github-release-attachments depName=jesseduffield/lazygit
    x86_64_sha256 'v0.69.0@d4455e225c3bf0647175fec5469ba0bd0e356f165d6606c0ea7691d7d1f08108'
    not_if "lazygit --version 2>/dev/null | grep -q '#{lazygit_version}'"
  end
else
  unsupported_platform! node[:platform]
end

dotconfig 'lazygit'

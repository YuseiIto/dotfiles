if node[:platform] == 'darwin'
  package 'fastfetch'
elsif %w[ubuntu debian].include?(node[:platform])
  # renovate: datasource=github-releases depName=fastfetch-cli/fastfetch
  fastfetch_version = '2.74.0'

  arch = case node[:os_arch]
         when 'x86_64' then 'amd64'
         when 'arm64' then 'aarch64'
         end

  archive_url = "https://github.com/fastfetch-cli/fastfetch/releases/download/#{fastfetch_version}/fastfetch-linux-#{arch}.deb"
  fastfetch_sha256 = ReleasePin.for_arch(
    node[:os_arch], 'fastfetch',
    # renovate: datasource=github-release-attachments depName=fastfetch-cli/fastfetch
    arm64: '2.74.0@2eb49684c193382e9030b7a4a2aedc2c05e9cc8c6fa2a6aa7b735e527e6ecdf1',
    # renovate: datasource=github-release-attachments depName=fastfetch-cli/fastfetch
    x86_64: '2.74.0@7119da62107dff163d4856ade1a3dc084cc36c183656f6903f4c4560f9421c9a'
  )

  execute 'Install fastfetch' do
    user 'root'
    command <<~EOC
      set -eu
      work_dir="$(mktemp -d)"
      trap 'rm -rf "$work_dir"' EXIT
      curl -fsSL -o "$work_dir/fastfetch.deb" #{archive_url}
      echo "#{fastfetch_sha256}  $work_dir/fastfetch.deb" | sha256sum -c -
      apt-get install -y "$work_dir/fastfetch.deb"
    EOC
    not_if "fastfetch --version 2>/dev/null | grep -q '#{fastfetch_version}'"
  end
else
  unsupported_platform! node[:platform]
end

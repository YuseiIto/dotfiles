# renovate: datasource=github-releases depName=tree-sitter/tree-sitter extractVersion=^v(?<version>.+)$
tree_sitter_version = '0.27.3'

case node[:platform]
when 'darwin'
  package 'tree-sitter-cli'
when 'ubuntu', 'debian'
  github_release_binary 'tree-sitter' do
    repo 'tree-sitter/tree-sitter'
    version tree_sitter_version
    arm64_name 'tree-sitter-linux-arm64.gz'
    x86_64_name 'tree-sitter-linux-x64.gz'
    # renovate: datasource=github-release-attachments depName=tree-sitter/tree-sitter
    arm64_sha256 'v0.27.3@e6f441fac912f570d5acb20102207d72ed7dd45ce4f14db6396e1a72efbbb1e5'
    # renovate: datasource=github-release-attachments depName=tree-sitter/tree-sitter
    x86_64_sha256 'v0.27.3@7e2749220beb2aa6cfdde777b71539bd6dfbbcaf6ad5ecf5c2fe19eeeabb2c6e'
    not_if "tree-sitter --version 2>/dev/null | grep -q '#{tree_sitter_version}'"
  end
else
  unsupported_platform! node[:platform]
end

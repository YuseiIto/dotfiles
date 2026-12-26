home = ENV['HOME']

# Ensure ~/.cargo/bin is in PATH for subsequent recipes in this mitamae run
cargo_bin = "#{home}/.cargo/bin"
ENV['PATH'] = "#{cargo_bin}:#{ENV['PATH']}" unless ENV['PATH'].include?(cargo_bin)

installer_script 'Install Rust via rustup' do
  url 'https://sh.rustup.rs'
  args '-y'
  not_if "test -f #{home}/.cargo/bin/rustc"
end

execute 'Install rust-analyzer via rustup' do
  command "bash -c 'source #{home}/.cargo/env && rustup component add rust-analyzer'"
  not_if "bash -c 'source #{home}/.cargo/env && rustup component list | grep -q \"rust-analyzer.*(installed)\"'"
end

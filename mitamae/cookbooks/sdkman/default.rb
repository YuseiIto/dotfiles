if %w[ubuntu debian].include?(node[:platform])
  home = ENV['HOME']
  sdkman_dir = "#{home}/.sdkman"

  # Dependencies for SDKMAN! and Java-based tools
  package 'zip' do
    user 'root'
  end

  package 'unzip' do
    user 'root'
  end

  # Install SDKMAN!
  installer_script 'Install SDKMAN!' do
    url 'https://get.sdkman.io'
    shell 'bash'
    # NOTE: The installer exits 0 on a corrupt download, and also when it finds
    # a partial install. It writes version_native last. The cleanup cannot hit
    # an existing install, since not_if skips this resource when there is one.
    completed_if "test -s #{sdkman_dir}/var/version_native"
    cleanup "rm -rf #{sdkman_dir}"
    not_if "test -d #{sdkman_dir}"
  end

  # Enable auto-answer so `sdk install` never blocks on prompts
  execute 'Enable sdkman_auto_answer' do
    command "sed -i 's/sdkman_auto_answer=false/sdkman_auto_answer=true/' #{sdkman_dir}/etc/config"
    only_if "grep -q 'sdkman_auto_answer=false' #{sdkman_dir}/etc/config"
  end
else
  unsupported_platform! node[:platform]
end

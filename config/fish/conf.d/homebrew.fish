function use_keg -a name -d "add homebrew keg-only formula to PATH"
  # Using -P will modify $PATH directly and not persist it in the universal $fish_user_paths, which is exactly what we want,
  # since most kegs are keg-only because they would otherwise conflict with an existing command
  fish_add_path -P -p "/opt/homebrew/opt/$name/bin"
end

function ibrew -w '/usr/local/bin/brew'
  arch -x86_64 /usr/local/bin/brew $argv
end

function use_ibrew
  # Using -P will modify $PATH directly and not persist it in the universal $fish_user_paths, which is exactly what we want,
  # since most kegs are keg-only because they would otherwise conflict with an existing command
  fish_add_path -P -p "/usr/local/bin"
end

function use_ikeg -a name -d "add homebrew keg-only formula to PATH"
  # Using -P will modify $PATH directly and not persist it in the universal $fish_user_paths, which is exactly what we want,
  # since most kegs are keg-only because they would otherwise conflict with an existing command
  fish_add_path -P -p "/usr/local/opt/$name/bin"
end

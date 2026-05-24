package main

import "core:fmt"
import "core:os"
import "core:path/filepath"
import "core:strings"

MARKER_START :: "# bifrost shell integration"
MARKER_END :: "# end bifrost shell integration"

BIN_PLACEHOLDER :: "BIFROST_BIN_PATH"

SHELL_FUNCTION_BASH_ZSH :: `
# bifrost shell integration -- do not edit manually
function bifrost() {
  local _b="BIFROST_BIN_PATH"
  if [ "$1" = "add" ] || [ "$1" = "ls" ] || [ "$1" = "config" ] || [ "$1" = "install" ] || [ "$1" = "uninstall" ]; then
    "$_b" "$@"
  else
    local dest
    dest=$("$_b" "$@")
    local code=$?
    if [ $code -eq 0 ] && [ -d "$dest" ]; then
      cd "$dest"
    else
      [ -n "$dest" ] && echo "$dest" >&2
      return $code
    fi
  fi
}
# end bifrost shell integration
`

SHELL_FUNCTION_FISH :: `
# bifrost shell integration -- do not edit manually
function bifrost
    switch $argv[1]
        case add ls config install uninstall
            BIFROST_BIN_PATH $argv
        case '*'
            set -l dest (BIFROST_BIN_PATH $argv)
            if test $status -eq 0; and test -d "$dest"
                cd $dest
            else
                test -n "$dest"; and echo $dest >&2
            end
    end
end
# end bifrost shell integration
`

get_shell_function :: proc(shell: string, bin_path: string) -> string {
	template := shell == "fish" ? SHELL_FUNCTION_FISH : SHELL_FUNCTION_BASH_ZSH
	shell_integration, _ := strings.replace(template, BIN_PLACEHOLDER, bin_path, -1)
	return shell_integration

}

install :: proc() {
	shell_path := os.get_env_alloc("SHELL", context.allocator)
	shell := filepath.base(shell_path)
	home := os.get_env_alloc("HOME", context.allocator)

	rc_file: string
	switch shell {
	case "zsh":
		rc_file = fmt.tprintf("%s/.zshrc", home)
	case "bash":
		rc_file = fmt.tprintf("%s/.bashrc", home)
	case "fish":
		rc_file = fmt.tprintf("%s/.config/fish/config.fish", home)
	case:
		fmt.eprintfln("unsupported shell: %s", shell)
		os.exit(1)
	}

	existing, read_err := os.read_entire_file(rc_file, context.allocator)
	if read_err == os.ERROR_NONE {
		defer delete(existing, context.allocator)
		if strings.contains(string(existing), MARKER_START) {
			fmt.println("shell integration already installed")
			return
		}
	}

	f, open_err := os.open(
		rc_file,
		os.O_WRONLY | os.O_APPEND | os.O_CREATE,
		os.Permissions({.Write_User, .Read_Other, .Execute_Other}),
	)
	if open_err != os.ERROR_NONE {
		fmt.eprintfln("error: could not open %s: %v", rc_file, open_err)
		os.exit(1)
	}
	defer os.close(f)

	bin_path := os.get_absolute_path(os.args[0], context.allocator) or_else os.args[0]
	_, write_err := os.write_string(f, get_shell_function(shell, bin_path))
	if write_err != os.ERROR_NONE {
		fmt.eprintfln("error: could not write to %s: %v", rc_file, write_err)
		os.exit(1)
	}

	fmt.printfln("installed. run: source %s", rc_file)
}

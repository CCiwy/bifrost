package main

import "core:encoding/json"
import "core:fmt"
import "core:os"
import "core:path/filepath"

DEFAULT_CONFIG_PATH :: "/.config/bifrost/bifrost.json"

ERROR_COULD_NOT_READ_CONFIG :: "Could not read config"

Project :: struct {
	name: string,
	path: string,
}

Config :: struct {
	projects: []Project,
}

exit_with_error :: proc(msg: string) {
	fmt.println(msg)
	os.exit(-1)
}

get_config_path :: proc() -> string {
	home := os.get_env_alloc("HOME", context.allocator)
	config_path := fmt.tprintf("%s%s", home, DEFAULT_CONFIG_PATH)
	return config_path
}

read_config :: proc(config_path: string) -> (config: Config, ok: bool = false) {
	data, err := os.read_entire_file(config_path, context.allocator)
	if err == os.General_Error.Not_Exist {
		fmt.eprintfln("config does not exist, creating empty: %s", config_path)
		config_dir := filepath.dir(config_path)
		os.make_directory(config_dir)
		file, ferr := os.create(config_path)
		if ferr != os.ERROR_NONE {
			fmt.eprintfln("error: could not create config: %v", ferr)
			return
		}
		os.close(file)
		return {}, true
	}
	if err != os.ERROR_NONE {
		fmt.eprintfln("error: could not read config: %v", err)
		return
	}
	defer delete(data, context.allocator)

	json.unmarshal(data, &config)

	return config, true
}

add :: proc(config: Config, name: string, dir: string) {
	// TODO(Quesnok): should break if not able to get absolute path of current dir
	// maybe we should just always use get absolute path,
	// for every path supplied,
	// and assume it would never break on cwd
	target_dir := os.get_absolute_path(dir, context.allocator) or_else dir


	// here we should actually check if the name (or the dir)
	// is already set and maybe prompt the user to handle this:
	// 'path already stored under name: <name>, override name?'
	// and 'name already used for 'path', override path?'
	new_project := Project {
		name = name,
		path = target_dir,
	}

	// Create updated config with new project
	// NOTE(Quesnok): if we were able to define config.projects as dynamic, we would not need
	// to re-create the array here. Maybe we could also detect the length needed
	// (per run: n+1, if the run adds to the config)
	projects := make([dynamic]Project, 0, len(config.projects) + 1, context.allocator)
	defer delete(projects)

	for project in config.projects {
		append(&projects, project)
	}
	append(&projects, new_project)

	updated_config := Config {
		projects = projects[:],
	}

	// Marshal to JSON
	json_data, err := json.marshal(updated_config, allocator = context.allocator)
	if err != nil {
		fmt.eprintfln("error: could not marshal config: %v", err)
		return
	}
	defer delete(json_data, context.allocator)

	config_path := get_config_path()
	write_err := os.write_entire_file(config_path, json_data)
	if write_err != os.ERROR_NONE {
		fmt.eprintfln("error: could not write config file: %s", write_err)
		return
	}

	fmt.printfln("Successfully added project '%s'", name)
}

ls :: proc(config: Config) {
	for project in config.projects {
		fmt.printfln("%s\t%s", project.name, project.path)
	}
}

go :: proc(config: Config, name: string) {
	for project in config.projects {
		if project.name == name {
			fmt.println(project.path)
			return
		}
	}
	fmt.eprintfln("%s not in config", name)
	os.exit(1)
}


main :: proc() {
	args := os.args
	//TODO(Quesnok): maybe store commands + helptext in a struct instead of hardcoded strings
	if len(args) < 2 {
		fmt.eprintln("usage: bifrost <projname>")
		fmt.eprintln("       bifrost add <projname> [dir]")
		fmt.eprintln("       bifrost ls")
		fmt.eprintln("       bifrost install")
		os.exit(1)
	}

	config_path := get_config_path()
	config: Config
	ok := false

	switch args[1] {
	case "install":
		install()
	case "config":
		fmt.printfln("Path to config: %s", config_path)
	case "add":
		if len(args) < 3 {
			fmt.eprintln("usage: bifrost add <projname> [dir]")
			os.exit(1)
		}
		name := args[2]
		dir := len(args) >= 4 ? args[3] : "."
		config, ok = read_config(config_path)
		if !ok {
			exit_with_error(ERROR_COULD_NOT_READ_CONFIG)
		}
		add(config, name, dir)
	case "ls":
		config, ok = read_config(config_path)
		if !ok {
			exit_with_error(ERROR_COULD_NOT_READ_CONFIG)
		}
		ls(config)
	case:
		config, ok = read_config(config_path)
		if !ok {
			exit_with_error(ERROR_COULD_NOT_READ_CONFIG)
		}
		go(config, args[1])
	}
}

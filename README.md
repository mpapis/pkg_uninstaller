# OSX Packages Uninstaller

[![CI](https://github.com/mpapis/pkg_uninstaller/actions/workflows/ci.yml/badge.svg)](https://github.com/mpapis/pkg_uninstaller/actions/workflows/ci.yml)

This software is aimed to help manage packages uninstalling in OSX (macOS).
It needs only tools which come with the system: `bash`, `pkgutil` and `installer`.

## Installation

Installation is as simple as:

    [sudo] bash < <(curl -sL https://raw.githubusercontent.com/mpapis/pkg_uninstaller/master/pkg-install)

With `sudo` it is installed in `/opt/pkg_uninstaller`, without it in `$HOME/.pkg_uninstaller`.

Adding to PATH, for system installation (with sudo):

    echo 'PATH=$PATH:/opt/pkg_uninstaller' | sudo tee -a /etc/profile
    source /etc/profile

Adding PATH when installed as user (without sudo):

    echo 'PATH=$PATH:$HOME/.pkg_uninstaller' >> $HOME/.bash_profile
    source $HOME/.bash_profile

Note the single quotes are important in both cases.
If your shell is `zsh` (the macOS default), use `$HOME/.zprofile` instead.

## Installing package file

Install packages with:

    sudo pkg-install <package_file.pkg>

This will create `uninstall_<package_file_pkg>.sh` in current directory.

To uninstall this package just execute `sudo ./uninstall_<package_file_pkg>.sh`.

### Example

    sudo pkg-install XQuartz.pkg
    sudo ./uninstall_XQuartz_pkg.sh

## Uninstalling single packages by name.

List available package names (possibly filtering by [name]):

    pkg-list [name]

Uninstall package:

    sudo pkg-uninstall <name>

## What gets removed

- Only files and links which no other installed package lists.
- Directories only when they are empty, so files you added are kept.
- Nothing behind a symbolic link standing in the place of a directory, including
  the install location: the package stays registered until you remove the link.
- When a file can not be removed, the package stays registered and the problem is
  written to `uninstall_<name>.log` in the current directory.
- When installed packages can not be listed, nothing is removed.

There is no confirmation and no undo.

Every other installed package is listed once per uninstalled package, so even a
small package can take a while when many packages are installed.

## Using internally in package to build uninstaller

- You have to bundle `pkg-wrapper` with your application
and install it to disk before executing the hook below.
`pkg-wrapper` is a link to `pkg-install`, copy it as a regular file.

- In before installing hook call this script:

```
#!/bin/bash

pkg-wrapper before "your package name"
```

- In after installing hook call this script:

```
#!/bin/bash

pkg-wrapper after "your package name" /path/to/uninstaller_name.sh
```

- In uninstall hook call:

```
#!/bin/bash

/path/to/uninstaller_name.sh
rm /path/to/uninstaller_name.sh
```

## Development

Check the scripts with [ShellCheck](https://www.shellcheck.net):

    shellcheck -x -P SCRIPTDIR pkg-install test/*.sh

`test/run.sh` (end-to-end test) and `test/bench.sh` (timing) install and remove
real packages and need passwordless `sudo`, so run them on a throwaway machine.
GitHub Actions runs them on Apple silicon and Intel.

## Authors

Michal Papis, with contributions listed in the [changelog](CHANGELOG.md).

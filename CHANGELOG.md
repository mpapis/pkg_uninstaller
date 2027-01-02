# Changelog

## 0.2.0 - 2027-01-01

### Fixed

- Files are removed by their full path. Paths reported by `pkgutil` were resolved
  against the current directory, so files were left behind (or same-named files in
  the current directory removed) while the package was forgotten.
- A package whose identifier contains the uninstalled one no longer loses shared files.
- The uninstaller is built correctly for package files with quotes or spaces in the name.
- A directory which can not be removed is reported as a failure.
- Nothing is removed through a symbolic link standing in the place of a
  directory of the package, the receipt is kept.
- Failures are reported in the exit status of `pkg-uninstall` and generated uninstallers.
- No uninstaller is created when installed packages can not be listed, instead of
  one removing every package.
- Package identifiers are escaped in generated uninstallers.

### Changed

- Much faster for big packages: other packages are listed once instead of asking
  `pkgutil` about every file ([#1](https://github.com/mpapis/pkg_uninstaller/issues/1)).
  Small packages take longer than before.
- Directories are removed only when empty.
- Only existing files are removed (idea by @ciaranchen).
- The receipt is kept when a file can not be removed, and nothing is removed when
  packages can not be listed.
- The installer suggests updating `PATH` only when needed.
- README formatting.

### Added

- `source` step in the installation instructions (@lemoncc).
- End-to-end tests, benchmark and ShellCheck on GitHub Actions.

## 0.1.1 - 2011-12-18

### Changed

- Better progress output and error log.
- A package installed as root can only be uninstalled as root.
- The uninstaller is named after the package file and uses only its name in messages.

### Fixed

- Installation URL and self installation.
- Building the uninstaller (`awk` call).
- The package is forgotten after removing its files.

## 0.1.0 - 2011-12-18

- Initial release: `pkg-install`, `pkg-list`, `pkg-uninstall`, `pkg-wrapper`.

## Authors and contributors

- Michal Papis (@mpapis): author
- @ciaranchen: check that files exist before removing them
- @lemoncc: installation instructions
- @zhoupengyu823: reported the slowness with big packages (#1)
- @shangjiaxuan: translated and explained the report

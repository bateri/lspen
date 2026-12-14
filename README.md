# lspen

The files of the machine your terminal pane runs on, in the pane: a list, columns, a tree or icons, with
git's word on every name and a preview of the file the cursor is on. It is an app for
[pencere](https://github.com/bateri/pencere): the interface is drawn by the terminal in its own font and
colours, with the keyboard or the mouse, on this computer or on a server over plain `ssh`.

## Install

lspen is one file, with the interface inside it and nothing else to install. One line puts the newest
release in `~/.local/bin`, after checking it against the release's `SHA256SUMS`:

```sh
curl -fsSL https://raw.githubusercontent.com/bateri/lspen/main/install.sh | sh
```

To see the interface you need a terminal that hosts pencere views: [bateri](https://github.com/bateri/bateri), from its 0.36.
In any other terminal lspen says that the terminal shows no views. To browse a server, `ssh` to it
from a bateri pane, run the same line there, and start `lspen`.

It is made for macOS on Apple silicon and for Linux on `arm64` and `x86_64` (`LSPEN_VERSION=0.1.0`
takes a version, `LSPEN_INSTALL=<dir>` another directory). The files are on the
[releases](https://github.com/bateri/lspen/releases) too, with the `SHA256SUMS` that names them and an
`app.json` signed by the maintainer, which a terminal that follows lspen reads; a file a browser
downloads is quarantined by macOS, which `xattr -d com.apple.quarantine <file>` lifts.

The program runs with the rights of whoever starts it, as any program does. Nothing in an app is
sandboxed; the view is.

## Work on it

You need Node 22 for the tests of the installer and the release tools (lspen has no Node in it),
[StyLua](https://github.com/JohnnyMorganz/StyLua) (`cargo install stylua --locked --features luau`), git
and Rust: lspen is built and tested with [pencere](https://github.com/bateri/pencere) at the commit in
`tools/pencere-ref`, which `make` fetches into `~/.cache/pencere-build/<commit>` and builds there the
first time it needs it.

- `src/program/` is the program, which knows the folders (their names, their order, what git says of them,
  what changes) and the files; `src/view/` is the page it shows, which only draws; `src/assets/` the pictures.
  What the page asks of the program, and what the program tells it, is in [docs/calls.md](docs/calls.md).
- `make dev` runs it in this pane, and again when a file under `src/` changes.
- `make check` is the gate: StyLua, the program built into one file (`dist/lspen`), the tests of the
  page and the program (`pencere test`), against the pencere that `tools/pencere-ref` names, and the
  tests of the installer and the release checks.

How a version is released is in [RELEASING.md](RELEASING.md), and what each one changed in
[CHANGELOG.md](CHANGELOG.md).

## License

GPL-3.0-or-later. See [LICENSE](LICENSE).

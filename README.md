# lspen

The files of the machine your terminal pane runs on, in the pane: a list, columns, a tree or icons, with
git's word on every name and a preview of the file the cursor is on. It is an app for
[pencere](https://github.com/bateri/pencere): the interface is drawn by the terminal in its own font and
colours, with the keyboard or the mouse, on this computer or on a server over plain `ssh`.

- `src/program/` is the program, which knows the folders (their names, their order, what git says of them,
  what changes) and the files; `src/view/` is the page it shows, which only draws; `src/assets/` the pictures.
  What the page asks of the program, and what the program tells it, is in [docs/calls.md](docs/calls.md).
- `make dev` runs it in this pane, and again when a file under `src/` changes.
- `make check` is the gate: StyLua, the program built into one file (`dist/lspen`), and the tests of
  the page and the program (`pencere test`), against the pencere that `tools/pencere-ref` names.

The program runs with the rights of whoever starts it, as any program does. Nothing in an app is
sandboxed; the view is.

## License

GPL-3.0-or-later. See [LICENSE](LICENSE).

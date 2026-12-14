# Changelog

Every change a user of lspen would notice, newest first. The format is
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and versions follow
[semantic versioning](https://semver.org/): while lspen is `0.x`, a minor release may change what the
previous one did.

## [Unreleased]

## [0.1.1] - 2026-12-14

### Added

- **Its own mark.** lspen's tab shows a folder with a `›` in it, in place of the plain terminal glyph.

## [0.1.0] - 2026-12-14

### Added

- **A file browser in your terminal pane.** Browse the folders and files of the machine the pane runs on:
  this computer, or a server you reached with `ssh`.
- **One line installs it.** `curl -fsSL https://raw.githubusercontent.com/bateri/lspen/main/install.sh | sh`
  puts lspen in `~/.local/bin`, and `lspen --version` says which version you have.
- **Four views.** List, columns, tree and icons, with small pictures of images and PDFs. lspen opens with
  the view you chose last.
- **Preview.** See the file under the cursor: code in colour, Markdown as it reads, pictures, and PDFs a
  page at a time.
- **Sorting and git.** Click a column heading to sort by name, date, size or kind. Files that git sees as
  changed are marked, and hidden files stay hidden until you ask for them.
- **Places.** Your home folder and its usual folders, the projects you were in lately, and how much room
  the disk has left.
- **Filter.** Start typing in the list, or press `⌘F`, to show only the names that match.
- **Move and copy.** Select files and drag them onto a folder or a place; hold `⌥` to copy. `⌘C`, `⌘X`
  and `⌘V` work too, `⌘Z` undoes, and lspen asks before it replaces a file.
- **Drag files out.** Drop files or folders on Finder, Mail or any other app. Drop them on a terminal pane
  to type their paths there.
- **Drop files in.** Files dragged in from another app are copied into the folder you drop them on.
- **Trash, new folders and renaming.** `⌘⌫` moves files to the trash, `⌥⌘N` makes a folder and `F2`
  renames.
- **Open files.** `Enter` opens a file in textpen, your `$EDITOR` or the app the system picks, and `⌘E`
  edits any file. `⌘J` opens a terminal in the folder.
- **Commands.** `F1` lists what you can do, `⌘?` shows the keys, and a right-click on a name opens its
  commands.
- **Narrow panes.** In a small pane lspen puts the preview away first, then the places, so the files keep
  their room.

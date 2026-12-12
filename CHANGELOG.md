# Changelog

Every change a user of lspen would notice, newest first. The format is
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and versions follow
[semantic versioning](https://semver.org/): while lspen is `0.x`, a minor release may change what the
previous one did.

## [Unreleased]

### Added

- **A file browser in the pane.** The folders and files of the machine the pane runs on (this computer, or a
  server over `ssh`), with a preview of the file the cursor is on.
- **The list.** Folders first, then by name, date, size or kind (a press on a column's head sorts by it); git's letter
  on every name that changed and a dot on a folder with a change inside; hidden names left out until asked for.
- **Preview.** Code coloured, Markdown as it reads, a picture whole, a PDF a page at a time.
- **Places.** The home folder and its usual folders, the projects you were in lately, and the room the disk has.
- **Find a name** in the open folder by typing it where the list is, or with the field in the bar, "Filter this folder" (`⌘F`).
- **Commands.** `F1` lists everything that can be done now, and `⌘?` the keys; a right press on a name opens the same.
- **Four views.** The list, columns (the way you came in a column each, `Right` goes into a folder and `Left` out of
  it), a tree (a folder opens in place) and icons (a small picture for a picture or a PDF, the kind's icon for the
  rest). The four buttons are always in the same place, and the view you chose is the one lspen opens with next time.
  A terminal older than icons shows that button faint.
- **Steady columns.** A press in a column leaves the columns before it where they are, with what they show.
- **Marking, moving and copying.** Mark names in any of the four views (`⌘`-click or the space bar, shift for a range; a
  plain click on another name chooses it alone), drag them onto a folder to move them or onto a terminal pane to type their paths there. `⌘C`, `⌘X` and `⌘V` copy and move too, and `⌘Z` takes the last change back.
  A name that is taken is never written over without asking.
- **Dragging is seen.** A card with the name and picture goes with the pointer, the names dragged are faint, `⌥` makes
  it a copy, and a place, a project, a part of the path or a folder of a column before the open one takes them, files
  from another program too; tree icons are the colour of their kind.
- **Dragging files and folders out.** Drag a file, a folder, or the names you marked onto Finder, Mail or any program
  that takes them and they are written there as what they are, up to 64 at a time, from this computer or from a server;
  what is in the pane stays where it was, and a name keeps its own but for a dot it begins with (or a number, where the
  folder has it already: `name 2.txt`). A folder arrives with everything in it, `.git` and the links as links; what
  cannot be read is left out and listed. One line at the foot of the pane for all the drags that go at once, with one bar and one Stop (or "Stop sending" in the palette); "Sent
  proje" goes by itself after a few seconds, and what is amiss (left out, failed, stopped) stays there until the next drag out takes its place or you close it. A link is not carried: onto a terminal pane it is typed as its path, as before.
- **Dropping files in.** Files dragged in from another program go into the folder they come down on, or the open one.
- **The trash, new folders and names.** `⌘⌫` moves names to the trash, `⌥⌘N` makes a folder and `F2` renames.
- **Open elsewhere.** `Enter` opens a file (in textpen beside the pane in bateri, in `$EDITOR`, or the system's own
  program; a file of a server is saved on this computer), `⌘E` edits any file, and `⌘J` opens a terminal here.
- **Narrow panes** put the preview away first, then the places, and the four view buttons become one menu.

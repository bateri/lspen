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
- **Find a name** by typing it where the list is, or with the filter in the bar (`⌘F`).
- **Commands.** `F1` lists everything that can be done now, and `⌘?` the keys; a right press on a name opens the same.
- **Narrow panes** put the preview away first, then the places.

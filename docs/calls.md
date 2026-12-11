# What the page asks of the program

The page draws and the program knows. The page talks to the program only by these calls and this topic
(`pencere.call`, `pencere.subscribe`); nothing else crosses. Every name and path is wire text
(`pencere.text.to_wire`): a name that is not UTF-8 is told as text that reads back to its bytes
(`text.from_wire`), so the page may hand a name back as it was given.

A call that fails answers `{ code, message }`. The codes are the ones `pencere.fs` gives (`not-found`,
`denied`, `not-a-directory`), and `invalid` for a call made out of order (a folder asked of before one was opened).

## The folder as it is told

`open`, `refresh` and `arrange` answer the folder that is open, with the first names of it:

| field | |
|---|---|
| `dir` | the folder's path |
| `up` | the path of the folder above it, nil at the top |
| `total` | how many names the person sees (hidden names and the filter taken out) |
| `all` | how many names the folder has |
| `visible` | how many of them are not hidden: what the filter narrows |
| `first`, `entries` | a window of the names, from place `first` (1-based), in the order asked for, folders first |
| `at` | the place of the name the call was asked to `keep`, nil where it is not among the shown |
| `git` | `{ branch, ahead, behind, changed }` where the folder is in a repository, else nil |
| `sort`, `desc`, `hidden`, `filter` | how the names are ordered and which are left out |

An entry is `{ name, dir, link, size, modified, hidden, ignored, git, inside }`: `modified` is Unix seconds;
`git` is the letter git says of the name (`M` changed, `A` added, `D` deleted, `R` renamed, `C` in conflict, `U` not
tracked) and `inside` the strongest letter of what is inside a folder; `ignored` is git ignoring it.

A folder holds more names than a call tells: the first 300 come with the answer, and the page asks `window` for
the others as the list comes to rows it has not read.

## Calls

| call | params | answers |
|---|---|---|
| `start` | none | `{ dir, home, host, user, remote, kept }`: the folder to start in (the one that is open where the page started again, else the folder lspen was given, else the home folder), the machine, whether it is reached over `ssh`, and what lspen remembers (`view`, `side`, `preview`, `hidden`, `sort`, `desc`). A stand-in program may add `without`, the names of the kit's features the page acts as if the terminal lacked (`ui.tiles`): the real program never does |
| `open` | `{ dir, keep? }` | the folder. A `dir` that is not absolute is read from the folder that is open (`~` is home). The filter is cleared. The folder joins the recent ones, which the projects come from |
| `refresh` | `{ keep? }` | the open folder, read again |
| `children` | `{ dir, git? }` | `{ dir, total, entries }`: the first window of the names of another folder (the tree's open folders, the folders on the way in the columns), ordered and with hidden names left out as the open folder's are, with no filter. `git` asks git's word on them |
| `thumbs` | `{ paths }` | `{ thumbs }`: for up to 40 files, `{ [path] = { name, width, height } }`, the small picture of each that has one (a picture, a drawing, the first page of a PDF) to be drawn by `name`. The view holds at most 400 of them, and lets them go when the open folder is another |
| `window` | `{ first, last }` | `{ first, entries, total }`: places `first` to `last` of the names shown (at most 600) |
| `arrange` | `{ sort?, desc?, hidden?, filter?, keep? }` | the folder. `sort` is `name`, `modified`, `size` or `kind`. What is said is remembered, but the filter |
| `preview` | `{ path }` | what the file is, below. Cancelled when the cursor moves on |
| `unpreview` | none | `{}`: the picture or PDF the view was given for the last preview is let go |
| `places` | none | `{ places, projects, disk }`: the home folder and its usual folders that exist, the repositories the recent folders are in, and `{ total, free }` of the disk the open folder is on |
| `remember` | `{ view?, side?, preview? }` | `{}`: how the page is shown, kept for the next start |
| `transfer` | `{ paths, to, copy?, replace?, keep_both? }` | `{ done, exists, failed, stopped, copy }`: the names moved (or copied) into the folder `to`. `done` is `{ from, to }` for each; `exists` is `{ name, path }` for each name that is taken there and was left alone; with `replace` what is in the way goes to the trash first, with `keep_both` the name that comes is changed to one that is free (`a 2.txt`); `failed` is `{ name, code, message }`. A name moved to the folder it is in stays; one copied there is named another way. Tells how far it is (`progress`: the names done, the names in all, the name) and stops at the next name when the page gives it up (`stopped`): what was done stays and `undo` takes it back; the answer of a call that was given up is not told to the page, which reads the folder again itself |
| `receive` | `{ files, to, replace?, keep_both? }` | the same answer, for what the person dropped on the view: each file is `{ handle?, name, size?, path? }`. Where the terminal says the `path` the file is copied from there (a folder too), else it is received by its `handle`. A name that is taken is in `exists` as `{ name, index }`, `index` being its place in `files` |
| `trash` | `{ paths }` | `{ trashed, failed }`: `trashed` is how many names were moved to the system's trash, which `undo` puts back |
| `mkdir`, `rename` | `{ dir, name }`, `{ path, name }` | `{ path }`. A name is one part: no slash, not `.` or `..`, no control character (`invalid`); one that is taken is `exists` |
| `undo`, `redo` | none | `{ title }` of what was taken back (done again), or `{ none = true }`. The program keeps the history of what it did, for as long as it runs |
| `launch` | `{ action, path?, dir? }` | `{ how }`. `enter` is what Enter does to a file: text in an editor, anything else in the system's program, and from a server `{ how = "send" }`, for the page to ask for a place on this computer (the Save panel) and `send` the file there. `edit` is the editor for any file, `terminal` a terminal in `dir`. In a pane of bateri's (`BATERI_TAB_URL` is set and `bateri` is on the path) the editor is `bateri split --right --focus --cwd DIR -- textpen PATH` and the terminal `bateri split --below --focus --cwd DIR`; elsewhere the pane is given to textpen, `$VISUAL` or `$EDITOR` (the terminal to `$SHELL`) until it ends. The program is named, the path is a whole one (it never begins with a dash, whatever the page said) and in `bateri split` it comes after `--`. Only a plain file is opened (a folder is `invalid`, a pipe or a device too) |
| `send` | `{ handle, path }` | `{ size }`: the file written to the place the person chose in the Save panel |
| `deliver` | `{ handle, path, folder? }` | what was let go on an application (Finder, Mail) that asked for it when the person dragged it out of the view. The terminal made the place and wrote nothing else there. For a plain file, `{ size }`: the file at `path` written to the place `handle` names. For a folder (`folder` is true, which the page says because it carried the entry as one), `{ folder = true, bytes, files, folders, links, left_out, left_out_count }`: the tree walked by `files.send_folder`, a link made as a link by the target it has (never followed), and `left_out` the first 200 of what did not go, as `{ path, reason }` (`path` is below the folder, `reason` is `unreadable`, `special`, `name` or the terminal's own code), `left_out_count` how many there were in all; the rest of the folder lands. What `path` is is looked at without following a link: a link, a file where a folder was said, a folder where a file was and what is gone are `invalid` or `not-found`, and nothing is sent. Tells how far it is (`progress`: the bytes sent, and the bytes in all, which a folder's are counted before it is sent, for two seconds at the most, and are left out where they cannot be), at most four times a second, and is given up when the page cancels it: a folder is given up at the file it is on and nothing of it stays, the files not begun are not sent, and a file that is going is sent whole (the terminal's writing of one cannot be stopped from here). A place the person gave up, or a view that is over, refuses the bytes |

`keep` is the name the cursor is on: where it is among the names shown, the window the answer holds is moved to
include it, and `at` says where it is.

## The preview

`preview` answers `{ path, name, size, modified, mode, owner, kind }` and, by `kind`:

| `kind` | adds |
|---|---|
| `dir` | nothing: the page tells a folder itself, and asks the program for nothing |
| `text` | `text` (the first 256 KiB), `truncated`, `ext` |
| `markdown` | the same as `text` |
| `image` | `image = { name, width, height }`: `name` is what the view was given (`files.attach`) to draw it by; a picture past 8 MiB or 4096 points a side is a smaller copy |
| `pdf` | `pdf = { name, pages, width, height }`, drawn a page at a time (`image(name):page(n)`) |
| `binary` | nothing: the file is not text |
| `none` | nothing: neither a file nor a folder |

The program holds one picture or PDF for the view at a time: the one before is let go when the next is made
or `unpreview` is called.

## The topic

`changes` with `{ dir }`: told, with `{ dir, changes }`, when something in that folder changed (a name came, went or
changed; not what is inside the folders in it). A burst is one value, told late: the page asks `refresh` once.
A folder that cannot be watched is shown all the same, and the subscription ends.

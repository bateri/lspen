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

# File search

## Problem

Finding a file by name and looking through folders means switching to Finder or a terminal. Provider menus can't
do it today: a provider runs once, with no arguments, when its menu opens, and its items can only run an action.

## Solution

- A provider menu can take the typed text: the launcher runs the provider with that text as its argument, again
  each time the text changes, and shows the items as the provider ordered them.
- A provider item can open a menu of its own: another provider, run with the arguments the item names.
- Files: a menu that searches file and folder names with fd under the home folder and the cloud storage folders.
  Enter on a file opens it, Enter on a folder lists its contents as a menu.

Considered and rejected:

- Searching text inside files: decided against for now (decision 2).
- Spotlight's index (`mdfind`): it misses folders Spotlight skips, and fd was chosen (decision 4).
- A files menu that lists every file once and filters in the launcher: the home folder alone has 113,164 entries.

## What exists today

- A provider runs with no arguments when its menu opens; the launcher ranks and filters its items by the typed
  text (`specs/first-version.md`, "Providers"). An item has exactly one of `run`, `open`, `copy` and `paste`.
- fd 10.5.2 is installed (Brewfile). On 2026-12-11, a search with no match under the home folder and OneDrive took
  0.08 s, and the first 1,000 matches of `e` took 0.02 s.
- `fd --exclude /Library` skips `~/Library` but keeps folders named Library deeper down. `--fixed-strings` with
  `--and` matches several words literally, in any order. Folders print with a trailing `/`.
- OneDrive lives in `~/Library/CloudStorage/OneDrive-<name>`. Folders it hasn't listed on this Mac read as empty.

## Decisions

1. Scope: "yes", to searching the home folder including OneDrive, and skipping the rest of `~/Library`, hidden
   files and what a project's `.gitignore` excludes.
2. Matching: "names only for now".
3. Generic: "yes", to building the typed text and menus from items so other menus can reuse them.
4. Tool: "it was fd".
5. Paths: "let's try A", to matching every word against the whole path when a word contains `/`, with `~` as the
   home folder, and against names otherwise. Asked after "why can't it just match the path as well?".

## Technical design

- Menu file: a provider entry may have `"query": true`. On any other entry, or with a value that isn't a boolean,
  it is a load error naming the field.
- A query menu:
  - With no text, it runs nothing and shows the empty state "Type to search <label>".
  - Otherwise it runs `providers/<name> "<text>"` 0.15 s after the last change to the text. A run whose text is no
    longer the current text is thrown away when it finishes.
  - Its items are shown in the provider's order. Each query word is highlighted where it first appears in the title.
  - Until the first run for the current text finishes, the rows of the previous text stay; the first run of all
    shows the loading row.
  - Failures show the failed state, as other providers do, and Retry runs the current text again. `cache` is ignored.
  - No items for a text shows "Nothing in <label> matches “<text>”".
- Items that open a menu: an item may have `provider` (a name in `providers/`) in place of `run`, `open`, `copy` or
  `paste`, with optional `arguments`, a list of strings. Its label defaults to "Open". `arguments` without
  `provider`, or not a list of strings, is a parse error. `alt` keeps its four kinds.
  - Enter runs `providers/<provider> <arguments...>` and shows its items as a menu, ranked by the typed text like
    any provider menu, with `cache` kept per provider and arguments. The chip shows the menus above it and the
    item's title.
  - Esc, or Delete with no text, goes back to the menu the item was in, with its rows and text as they were.
  - These menus can nest.
- `files` (query): fd with `--fixed-strings --ignore-case --exclude /Library`, the first word as the pattern and
  `--and` for each further word, under `$HOME` and each folder in `~/Library/CloudStorage/`, at most 1,000
  matches. When a word contains `/`, `--full-path` matches every word against the absolute path, and a word that
  is `~` or starts with `~/` has the `~` replaced by `$HOME`; fd refuses a `/` in a name pattern. Hidden files
  and `.gitignore` follow fd's defaults. It sorts by the number of path components, then
  the path, and keeps the first 50.
  - Title: the name. Subtitle: the parent folder, with the home folder as `~`.
  - A file: icon `doc`, Enter "Open" opens the path, Alt "Show in Finder" runs `open -R <path>`.
  - A folder: icon `folder`, Enter "Browse" opens `folder` with the path, Alt "Open in Finder" opens the path.
- `folder <path>`: the folder's entries without hidden ones, folders first, each group sorted by name ignoring
  case, shaped like the items of `files` without a subtitle. A path that isn't a folder fails with a message
  naming it.
- `menu.json`: Files (`files`, query) at the top level.

## Left to the implementer

- The Swift types and state for query menus and menus from items, and how the provider runs are kept.
- The SF Symbol and aliases of the Files entry.

## Acceptance criteria

1. `"query": true` loads on a provider entry and is an error elsewhere or when not a boolean. Test: `MenuFileTests`.
2. An item with `provider` and `arguments` parses; `provider` with `run`, `arguments` without `provider`, and
   `arguments` that aren't strings are errors. Test: `ProviderTests`.
3. A provider receives the arguments it is run with. Test: `ProviderTests`, with a script that prints its first
   argument as a title.
4. The recorded outputs of `files` and `folder` parse. Test: `ProviderTests`' fixtures.
5. By hand on this Mac, in the README checklist: typing in Files shows matching files and folders and the results
   follow the last text when typing fast; Enter on a file opens it; Enter on a folder lists its contents; Esc goes
   back one level with the earlier text; Alt shows the file in Finder.

## Out of scope

- Searching text inside files, and search history.

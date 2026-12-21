# Design

UDCodeKit's and UDCode's objects are designed by their responsibilities
(Wirfs-Brock and Wilkerson's Responsibility-Driven Design; Wirfs-Brock and
McKean, *Object Design: Roles, Responsibilities, and Collaborations*). Each
responsibility, something an object knows, does or decides, has one owner:
the object that holds the information it needs. Others ask that object; they
do not work it out again.

## Roles

| Role | Here |
|---|---|
| **Information holder** knows facts and answers questions about them | `UDTextModel` (the text), `UDLanguageMode` (a language), `UDSyntaxNode` (a parse), `UDPlistItem` (a property list), `UDSettingsFile` (a settings.json), `UDScheme` (what a folder builds and runs), `UDSchemeRunOptions` (a scheme's Run arguments and environment) |
| **Structurer** keeps objects and the links between them | `UDLanguageModeRegistry`, `UDCodeDocument` (a file's text, mode and custom document), `UDProject` (a folder's settings, build systems and schemes), `UDBreakpointStore` (a window's breakpoints and debug sessions) |
| **Service provider** does one kind of work on request | `UDPlistKeyInfo` |
| **Coordinator** turns a request into others' work, deciding little | `UDPlistTextDocument`, `UDPlistBinaryDocument`, `UDDebugSession` (the views' requests to a debug adapter, its events to the store) |
| **Controller** decides how a view answers the user | `UDDocumentWindowController`, `UDSchemeEditorController`, `UDQuickPickController`, `UDPlistEditorViewController`, `UDDebugNavigatorViewController`, `UDDebugBarViewController` |
| **Interfacer** connects UDCodeKit to what is outside it | the extensions' principal classes (`UDExtension`: `UDPlistPlugin`, the grammar bundles'), the build systems (`UDBuildSystem`: `UDXcodeBuildSystem`, `UDGNUstepMakeBuildSystem`, …: each a build tool) |

## Where a responsibility goes

- **What an object knows or can work out from what it holds** is a method of
  its class: a language mode whether a text is its own
  (`-isForFirstLineOfText:`) and the parse of a text (`-syntaxTreeOfText:`);
  a property list item its key path, a free key like its own, itself as
  another type.
- **Finding objects** is the class's, or the object they belong to: the
  registry finds a file's mode (`-modeForFileURL:text:`), an item its
  descendant (`-itemAtPath:`), the key catalogue an item's description.
- **Making a new object** is its class's: `+[UDPlistItem itemOfType:value:key:]`,
  a list read from its text by `+rootOfText:tree:format:problem:line:`.
- **A change of a document** is the document's: the property list editor
  asks its source (`UDPlistSource`) to set, insert, remove, duplicate or sort
  an item, and the source makes it the document's way (edits of the text,
  or of a binary list's model with its own undo).
- **A controller** shows what the model answers and passes the user's
  requests on. It does not edit the text, choose a mode, or decide what is
  wrong with a key.
- **A free C function** is only for what belongs to no object: a string's
  lines and indentation, quoting a string as the format writes it.

## Cards

### Language mode registry (`UDLanguageModeRegistry`)
- **Knows:** every mode the grammar bundles and extensions declare, by
  identifier, file extension and file name, and sorted by name; the user's
  `files.associations` and each open folder's.
- **Decides:** a file's mode, as VS Code does: the user's
  `files.associations` with its innermost folder's (the folder's for a glob
  both have; the longest matching glob), else the last registered
  for its whole name, else for the longest extension its name ends with, and
  only for a file none of those is for, the last whose `firstLine` pattern
  its first line matches.
- **Does:** tells when associations change
  (`UDLanguageModeAssociationsDidChangeNotification`).
- **Collaborates with:** `UDLanguageMode`, the bundles' `LanguageInfo.plist`.

### Code document (`UDCodeDocument`)
- **Knows:** its file's text and language mode, and whether that mode is the
  file's own (found for its URL) or one it was given.
- **Decides:** to follow association changes only while its mode is the
  file's own, as VS Code's model does.
- **Does:** takes a mode it is given (Change Language Mode) and tells
  (`UDCodeDocumentLanguageModeDidChangeNotification`).
- **Collaborates with:** `UDLanguageModeRegistry`.

### Settings file (`UDSettingsFile`)
- **Knows:** where a settings.json is (the user's, a folder's
  `.vscode/settings.json` or `.udcode/settings.json`), its settings, its
  `files.associations`.
- **Does:** sets or takes away a value at a path in its text, as VS Code's
  settings editing (jsonc-parser's `modify`) does: the value replaced, else
  the entry added after the last (the objects on the path it lacks made),
  else the entry and its comma taken out; a whole set of settings, only the
  values that differ; comments, order and the rest left as they are.
- **Collaborates with:** `UDSyntaxNode` (the JSON parse).

### Quick pick (`UDQuickPickController`)
- **Knows:** its placeholder, items and separators, the query, what it shows.
- **Decides:** what matches a query and in what order, as VS Code's quick
  pick does (text with `*`, or camel-case parts; label matches first,
  prefixes and the shortest first); which item is picked by the keys.
- **Collaborates with:** whoever opened it, told the item picked (or none).

### Document window (`UDDocumentWindowController`), Change Language Mode
- **Does:** shows VS Code's language pick for the shown document (Auto
  Detect, Configure File Association, the languages by name), then gives the
  document the mode picked, or asks the settings file VS Code would write
  (the folder's if it has the glob, else the user's) to set the association
  and the registry to take it; each text tab then gets an editor of the
  new mode.
- **Collaborates with:** `UDQuickPickController`, `UDCodeDocument`,
  `UDSettingsFile`, `UDLanguageModeRegistry`.

### Document controller (`UDDocumentController`)
- **Knows:** the app's documents, a project window among them.
- **Decides:** what a URL opens as: a folder as a project, a file package as
  the file it stands for, any other file as a document; which project
  window a folder already has; which recent documents are projects (folders
  and workspace files still there).
- **Does:** lets File › Open… choose folders too, as Xcode's; opens a
  folder's window (the one it has, else a new one), or VS Code's empty
  window; notes a folder opened
  from Open…, Open Recent or the Finder among the recent documents; tells
  when a document is added.
- **Collaborates with:** `UDWorkspace`, `UDProject`, `UDLanguageModeRegistry`
  (packages); `AppDelegate` hands it what the system asks to open.

### Command registry (`UDCommandRegistry`), template chooser (`UDTemplateChooserController`)
- **Knows:** the commands' handlers, their titles and the contributed menus'
  entries (VS Code's `vscode.commands` and `MenuRegistry`: the registry);
  the entries it shows and the one selected (the chooser).
- **Decides:** an entry's title (the command's `shortTitle`, else its
  `title`) and group (`group@order`); the entries' order, VS Code's New
  File…'s, and their sections, a group's (the chooser).
- **Does:** registers and runs commands for a window; reads a manifest's
  `contributes`; runs a menu: one entry's command at once, else the one
  chosen (the chooser), which comes back with an entry selected when its
  options' Previous asks for it.
- **Collaborates with:** `UDLanguageModeRegistry` (manifests),
  `UDDocumentController` (UDCode's own commands, New File… itself among
  them), the extensions (theirs); `AppDelegate` and the window controller,
  which run File › New's menus.

### Welcome window (`UDWelcomeWindowController`)
- **Knows:** the recent projects it lists; whether it shows at launch (the
  user's choice, in the defaults).
- **Decides:** nothing of its own: the projects listed are the document
  controller's, the clones the source control extensions'.
- **Does:** shows the app's icon, name and version, Create New Project…,
  Clone Git Repository…, Open Existing Project… and the recent projects;
  opens the one double-clicked; closes once a document is added.
- **Collaborates with:** `UDDocumentController`; the extensions'
  `-sourceControlMenuItemsForHost:` (it is the host of a window of no
  project); `AppDelegate`, which shows it at launch and from Window ›
  Welcome to UDCode, and makes the new project.

### Project (`UDProject`)
- **Knows:** its folder, its settings (`.udcode/settings.json`, a section for
  each system), every build system that builds the folder (each made once and
  kept while it still does), their schemes, and the scheme chosen.
- **Decides:** the scheme in effect: the one chosen, else the first that runs
  something, else the first; what is in effect on this system: the scheme's
  settings under the folder's, under its section for this system, under the
  chosen scheme's own section (`"schemes"`); what Run runs (the settings'
  program, else the scheme's).
- **Does:** reads and writes its settings, a value or a scheme's own
  section at a time, through `UDSettingsFile`, so their text stays as it was.
- **Collaborates with:** `UDBuildSystem`, `UDScheme`, the extensions (their
  environment, test runners, language server options).

### Build system (`UDBuildSystem`)
- **Knows:** whether it builds a folder (its class), its build and clean
  commands, what it builds that runs, how its tests are found and run.
- **Does:** gives its schemes (one for each program, else one), as a VS Code
  extension contributes tasks; reads its tool's lines of output that are not
  a compiler's.
- **Collaborates with:** `UDProject`, `UDScheme`, its `UDTestRunner`s.

### Scheme (`UDScheme`)
- **Knows:** its name, its build system, its identifier (both names, as it is
  remembered), what the settings would say for it (build, clean, test; run's
  arguments, environment and directory), what it runs, and whether it runs
  anything without asking a tool.
- **Does:** gives its Run options (`UDSchemeRunOptions`) and saves them: in
  its section of the folder's settings, unless its build system's tool keeps
  its schemes (an `.xcscheme`).
- **Collaborates with:** its build system, which made it; `UDProject`, whose
  settings keep its section.

### Run options (`UDSchemeRunOptions`, `UDSchemeOption`, `UDSchemeAction`)
- **Knows:** what a scheme runs (its title, Executable or URL; whether it
  is set here, and what runs when it is set to nothing); whether the
  program takes arguments; its arguments passed on launch and environment
  variables, each on or off, and whether one turned off is kept where they
  are saved; its pre-actions (Run Script actions; none where the scheme has
  none), how many it may have and how they run; the words the enabled
  arguments make, and the enabled variables.

### Scheme editor (`UDSchemeEditorController`)
- **Does:** shows a scheme's Run options as Xcode's editor: Run, and
  Pre-actions where the scheme has them, on the left; Run's Info (what
  runs, editable where the scheme sets it) and Arguments (two tables, only
  where the program takes them; the on/off column only where the scheme
  keeps those turned off); adds, edits and removes arguments, variables and
  pre-actions, no more of these than the scheme allows; Close drops the
  ones left empty and has the scheme save the rest, an error shown and the
  sheet left up when it can't.
- **Collaborates with:** `UDScheme`, `UDSchemeRunOptions`; the document
  window, which opens it for the chosen scheme.

### Xcode build system (`UDXcodeBuildSystem`, `UDXcodeScheme`)
- **Knows:** the folder's workspace or project; its schemes, as libs-xcode's
  `XCScheme` reads the `.xcscheme` files (the ones Xcode creates when there
  are none), read again when those files change; the tool (xcodebuild, or
  buildtool on GNUstep) and its arguments for a scheme.
- **Decides:** which schemes build for this machine (a target's SDKROOT);
  the scheme in effect among its own; the sources of its test targets, which
  the Test navigator shows.
- **Does:** reads and writes a scheme's Run options in its `.xcscheme`'s
  launch action (its runnable's product shown as the Executable): the
  lists' text replaced, made by the XML library and indented as their
  siblings, the rest of the file's text as it was;
  asks the tool where a scheme's runnable is built
  (`-showBuildSettings`), its test targets, and how each file compiles.
- **Collaborates with:** `XCScheme`, `PBXCoder`, `UDXcodeGroups`,
  `UDXcodeTestRunner`.

### Document window (`UDDocumentWindowController`), the scheme pop-up
- **Does:** lists launch.json's configurations, else the project's schemes
  (a name two build systems give followed by its build system's), shows the
  one in effect, and tells the project the one chosen, keeping it with the
  folder; Build, Clean, Run and Test then use what the project says. Its last
  item, under the schemes, is Edit Scheme… (the XIB's Scheme Actions menu),
  which opens the scheme editor on the chosen scheme. Product › Scheme opens
  it (Choose Scheme) or moves the choice to the next or previous scheme,
  round from the last to the first.
- **Collaborates with:** `UDProject`, `UDScheme`, `UDSchemeEditorController`.

### Breakpoint store (`UDBreakpointStore`)
- **Knows:** a window's breakpoints by file, each one's condition, hit
  count and log message, and what each session's adapter said of it; the
  watch expressions and exception filters; the sessions, running and ended,
  and the focused one (VS Code's debug model and focused session).
- **Decides:** whether a breakpoint shows bound (one session bound it, or
  none said otherwise); a new session's name, apart from the running ones';
  which session has the focus: the one started last, one that stops while
  no frame has it, a stopped one when the focused one ends; where the green
  line is (the focused session's selected frame).
- **Does:** keeps breakpoints on their lines as open files are edited; posts
  its changes; keeps itself in the user defaults.
- **Collaborates with:** `UDDebugSession` (tells it of starts, stops, frames
  and ends, and what its adapter bound), `UDTextModel` (decorations).

### Debug session (`UDDebugSession`)
- **Knows:** its adapter's client, state, threads and frames, the selected
  frame and its scopes, the watches' values, its console, its name, whether
  it runs without debugging.
- **Decides:** nothing of the others: what it sends follows the protocol
  and the adapter's capabilities.
- **Does:** starts the adapter, sends the store's breakpoints (none when run
  without debugging) and filters, steps, evaluates, stops.
- **Collaborates with:** `DAPClient`, `UDBreakpointStore`, its delegate (shows
  the selected frame's file).

### Debugger views (`UDDebugNavigatorViewController`, `UDDebugBarViewController`, `UDDebugAreaViewController`)
- **Know:** the store (navigator, bar) or the session (area) they show.
- **Decide:** nothing of the debugging: choosing a process or a frame, or a
  process in the bar's pop-up, sets the store's focused session; the buttons
  and Stop's menu ask a session.
- **Collaborate with:** `UDBreakpointStore`, `UDDebugSession`.

### Document window (`UDDocumentWindowController`), running beside
- **Does:** on Run while sessions run, asks Xcode's Stop or Add; Stop waits
  for them to end before it runs; names a session after its scheme,
  configuration or file; shows the focused session in the debug area and
  every running one in the activity.
- **Collaborates with:** `UDBreakpointStore` (the sessions, the focus).

### Test catalog (`UDTestCatalog`, `UDTestSuite`, `UDTest`)
- **Knows:** a project's test suites and their tests, where each is (file
  and line), how each last ran, when, and what its failures said, and
  whether that result is outdated (VS Code's retired result); its runners.
- **Decides:** which runner runs a suite; which tests and suites are in a
  file, by line (`-testsByLineInFile:`); what a run's line says of them
  (its runners read it); which results files changing outdates (each
  runner says which of its tests; a change older than a result, seen late,
  outdates nothing), and whether it may change which tests there are.
- **Does:** makes the command running some tests, or the plan debugging
  them, out of their runners'; copies itself (a catalog shown while it is
  still found); takes the results of the catalog it is found again after.
- **Collaborates with:** `UDTestRunner`s, which `UDProject` gives it: those
  of every build system its schemes have (the chosen scheme's first, as
  VS Code's test controllers are all there whatever is launched), then the
  extensions', those that only list tests (`listsOnly`) after those that
  run them. CFamily's find XCTest cases in the sources, `.h` included for a
  superclass between, and read xcodebuild's and xctest's output; any C,
  C++, Objective-C or Swift file of the project changing outdates all
  their results (the tests are built with it). `UDProject` finds them
  runner by runner (`-testCatalogAsFound:`); the window controller does it
  in the background from its opening, after a scheme is chosen, and when a
  file a runner finds tests in changes, showing each runner's as it comes
  and taking a catalog found during a test run when the run ends.

### Document window (`UDDocumentWindowController`), the Product menu's tests
- **Knows:** the last test run's tests (their suites' names and their own,
  or all of them) and whether it debugged them.
- **Does:** runs them again (Test Again), the Test navigator's selected ones
  (Test Selected Items); unmarks every test (Clear Test Results).
- **Collaborates with:** `UDTestCatalog` (finds the tests by name in the
  catalog found since), `UDTestNavigatorViewController`.

### Editor test marks (`UDCodeEditorViewController`, `UDLineNumberGutterView`)
- **Know:** the catalog whose tests of its file the gutter marks.
- **Decide:** nothing of the tests: a mark shows the status the catalog
  has, dimmed when its result is outdated; a click on one, or its menu (Run, Debug, Reveal in Test Navigator),
  asks the test delegate.
- **Collaborate with:** `UDTestCatalog`, the window (`UDCodeEditorTestDelegate`:
  runs the tests, reveals them in `UDTestNavigatorViewController`).

### Language mode (`UDLanguageMode`)
- **Knows:** its language's identifier, extensions, comments, brackets,
  queries, and the first-line pattern that tells its files when no name or
  extension does (a script's `#!`).
- **Does:** parses a text into a `UDSyntaxNode` tree, for code outside
  UDCodeKit that has no tree-sitter of its own.
- **Collaborates with:** its bundle (the tree-sitter language), `UDSyntaxNode`.

### Parse tree (`UDSyntaxNode`)
- **Knows:** a node's type, field name, range in the text's characters,
  whether it is named, an error or missing, and its children.
- **Does:** finds a child by field, its named children, its first error.

### Property list item (`UDPlistItem`)
- **Knows:** its key, type and value, its items, its parent, and where it is
  in the text it was read from (its value's range, its key's, its whole
  entry's).
- **Decides:** whether it may have a key, a free key like a given one, its
  value shown as text, itself converted to another type.
- **Does:** reads a list from a parse tree of its text (old-style or XML);
  works out the edits of that text that set its key or value, insert an item
  laid out as its neighbours, remove it with its comma, duplicate it as
  written, and sort its keys with the comments above each.
- **Collaborates with:** `UDSyntaxNode`.

### Property list sources (`UDPlistTextDocument`, `UDPlistBinaryDocument`)
- **Knows:** the list as it now reads, its format (the text document's by
  how its text starts, whatever the tab's mode), what is wrong with its
  text and on which line.
- **Does:** carries out the editor's changes: the text document as one edit
  of its text model (one undo, with the text's own), reading the list again
  as the text changes; the binary document on its model, with its own undo,
  saved as binary and shown as XML in a text tab.
- **Collaborates with:** `UDPlistItem`, `UDCodeDocument` and its
  `UDTextModel`, `UDLanguageMode`.

### Key catalogue (`UDPlistKeyInfo`)
- **Knows:** what common Info.plist and GNUstep defaults keys mean.
- **Decides:** what to say about an item and how to fix it (`UDPlistIssue`):
  `YES` or `NO` kept as text (made a Boolean), a value listed twice in an
  array (removed), a key set again later in its dictionary, which apps
  ignore as Apple's and GNUstep's parsers do (removed), a saved window frame
  (read out).

### Property list editor (`UDPlistEditorViewController`)
- **Does:** shows a source's list as an outline of keys, types and values,
  filtered by a search; passes the user's changes to the source; keeps the
  selection and the open items across the list's changes; shows the last
  list that read while the text has a problem.
- **Collaborates with:** a `UDPlistSource`, `UDPlistKeyInfo`.

### Property list plugin (`UDPlistPlugin`)
- **Does:** opens a binary list as a custom document, and gives a `.plist`'s
  or `.strings` file's tab the property list editor.
- **Collaborates with:** the workbench, `UDPlistTextDocument`,
  `UDPlistBinaryDocument`, `UDPlistEditorViewController`.

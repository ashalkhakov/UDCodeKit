# UDCode as a C and Objective-C IDE

Open a folder, build it, run it, debug it, change it. UDCode uses the tools
that already exist for each of those, and adds no project format:

- **Building** is the project's own command: `make`, `make -f Makefile.apple`,
  `cmake`, `xcodebuild` (on GNUstep libs-xcode's `buildtool`, which takes
  `xcodebuild`'s options).
- **The language** is clangd, the language server LLVM ships: completion,
  errors as you type, hover, definitions and references, rename, formatting,
  fixes, signatures, the symbol under the caret highlighted where it occurs.
- **Debugging** is the debugger's own Debug Adapter Protocol: `lldb-dap` (LLVM's,
  and Xcode's on macOS) or gdb's (`gdb -i dap`, gdb 14 and later).

## The window

Xcode's, so that whoever knows Xcode knows where everything is:

- **The toolbar**:
  - the Navigator's button;
  - Run (⌘R) and Stop (⌘.);
  - the scheme: launch.json's configurations, or the project's schemes;
  - the activity view, saying what goes on: "hello | Building hello…", "hello | Build Succeeded | 2 warnings", "hello | Running hello";
  - the Inspector's button.
- **The navigator**: on the left, its bar of icons (Files, Find, Issues, Debug, Breakpoints, Build log, ⌘1–⌘9). Issues lists the files that have issues, each message whole, wrapped to the navigator's width.
- **The editors**: in the middle, in tabs. An issue's label, right of its line, may cut its message short: a click on it opens the whole message under the line, and another click closes it. The strip right of the scroller marks the errors (red), the warnings (orange) and the find matches (yellow) where their lines are in the text, so a mark is level with the scroller's knob when its line is in view.
- **The debug area**: below the editors (⇧⌘Y).
- **The inspector**: on the right.

On macOS the icons are SF Symbols. GNUstep has none, so it gets drawings of
our own under the same names, from `scripts/draw-gnustep-images.swift` into
`Images/GNUstep/`. A segment's image in a XIB needs the gnustep-patches stack
with `xib-segment-image`.

## The menus

Xcode 26's, in its order (UDCode, File, Edit, View, Find, Navigate, Editor,
Product, Debug, Integrate, Window, Help), with its titles and its keys. What
Xcode has and UDCode can't do (Profile, Analyze, Archive, Packages,
Playgrounds, Devices, Organizer, Xcode Cloud) is left out. UDCode's own
commands stand where Xcode keeps their kind: the launch configurations under
Product › Scheme, Run Task and Run Without Debugging under Product › Perform
Action, Extensions… in the UDCode menu.

## On a Linux without build tools (Bazzite, SteamOS)

An immutable system has no compiler to install, by design; it has Distrobox
for that: a container that shares your home, display, GPU and sound, whose
programs run as any other. `scripts/udcode-box.sh` makes one to work in:

```sh
curl -fsSLO https://raw.githubusercontent.com/ashalkhakov/UDCodeKit/master/scripts/udcode-box.sh
bash udcode-box.sh
```

It is Ubuntu 22.04, what UDCode's AppImage and the GNUstep stack's archives
are built on, with:

- the patched GNUstep stack and FreeCoreData, their latest releases, in
  `/opt/gnustep`, and the packages building on them needs;
- LLVM 18's clangd and lldb-dap, gdb, make, cmake, ninja and ripgrep;
- what the Quake and Doom 3 engines build with: SDL2, OpenAL, Vorbis, Opus;
- UDCode, its latest release, in the application menu (or
  `distrobox enter udcode -- udcode`).

A project that builds on our libraries (UDQuakeTools on UDCodeKit, TopoText
on FreeCoreData) names them in its `.github/pins.env`; in the box, in the
project's folder, `udcode-deps` fetches and unpacks them as its CI does
(gnustep-release-actions' `deps.sh`).

Run it again to bring the box up to date. `--appimage FILE` installs UDCode
from an AppImage of your own (in your home); `--stack VERSION` a release of
the stack other than the latest.

The debugger in the box is lldb-dap (Ubuntu 22.04's gdb is older than its
DAP); the box is privileged, as Distrobox makes them, so lldb launches there.

## Opening a project

UDCode opens on its Welcome window, as Xcode does: Create New Project…
(File › New › Project…), Clone Git Repository… (the clone opens as a
project), Open Existing Project… (File › Open…), and the recent projects,
the latest first; a double click opens one. It closes when a project or a
file opens, and Window › Welcome to UDCode (⇧⌘1) shows it again. With "Show
this window when UDCode launches" off, UDCode opens on an untitled document
instead.

File › Open… (⌘O) opens a folder as a project, as Xcode's opens one, and a
file as a document; File › Open Recent lists both. Its files are in the
navigator's Files tab, folders first, hidden files left out; a click opens one.
⌘S saves the tab's file, and Build saves every edited one first.

A file opened from outside (Finder, the Dock, `open -a`, the command line)
opens as in VS Code: in a tab of the project window whose folder holds it
(the innermost), else of the frontmost window; with no window, in one of its
own.

Every build system that builds the folder, for the system UDCode runs on,
gives its schemes, as VS Code's extensions each contribute their tasks. The
toolbar's scheme pop-up lists them all (a name two of them give is followed
by its build system's), and Build, Clean, Run and Test follow the one
chosen, which is kept with the folder. Until one is chosen, the first that
runs something is in effect: in SimpleNotes, its Xcode scheme, not its
`Makefile.apple`. The folder's settings (below) override what a scheme says.

Product › Scheme › Edit Scheme… (⌘<, and the scheme pop-up's last item) is Xcode's
scheme editor for the chosen scheme's Run. On the left, Run, and its
Pre-actions where the scheme has them (a Cappuccino page's server, the one
Run Script that runs alongside it). Run's Info says what runs: the
Executable (an Xcode scheme's product, shown only; another scheme's
program, the one it runs otherwise as the placeholder) or a page's URL.
Run's Arguments, where the program takes them, has the arguments passed on
launch and the environment variables, each added, edited, turned on or
off, or removed. Close saves them. An Xcode scheme's are its `.xcscheme`'s
launch action's, written as Xcode writes them (Xcode sees the change, and
one turned off is kept); the file's own pre-actions are not run here, so
not shown. Any other scheme's go in its own section of the folder's
settings (below), which only that scheme takes; a page's, in its folder's
`cappuccino` settings.

| The folder has | On | Its schemes | Build | Run |
|---|---|---|---|---|
| `GNUmakefile` (or one in a folder of its own, as ProjectCenter's beside an Xcode project) | GNUstep | one for each application and tool, its `SUBPROJECTS`' too, applications first | `make debug=yes` (unoptimized, as Xcode's Run builds Debug), in GNUstep's environment | the scheme's application or tool |
| `Makefile.apple` | macOS | one | `make -f Makefile.apple` | asked |
| an `.xcworkspace` or an `.xcodeproj` (a workspace first) | macOS | the schemes their `.xcscheme` files describe (shared ones and every user's; a workspace's own and those of its projects), read with libs-xcode's `XCScheme` and again when the files change; when there are none, the ones Xcode creates (one for each target that isn't a test bundle, testing the test targets that depend on it or that it hosts, and one for each test target no other scheme tests). Only schemes that build for the Mac are listed: an iOS scheme is left out | `xcodebuild -configuration <its launch configuration> [-workspace <it>] -scheme <it> -destination platform=macOS,arch=<this Mac's> build`, into DerivedData as Xcode builds | its launch action's runnable, where the scheme's `-showBuildSettings` puts it, with the launch action's arguments, environment and working directory (`$(PROJECT_DIR)` and `$(SRCROOT)` put in) |
| an `.xcodeproj` | GNUstep, not Windows (buildtool runs its commands through cmd.exe, which its quoting isn't for) | as on macOS | `buildtool -configuration <its launch configuration> -scheme <it> build` (libs-xcode's, in the stack: the targets the scheme builds for running) | as on macOS, from `buildtool -showBuildSettings` |
| `Makefile` | both | one | `make` | asked |
| `CMakeLists.txt` | both | one | `cmake -S . -B build -DCMAKE_BUILD_TYPE=Debug -DCMAKE_EXPORT_COMPILE_COMMANDS=ON && cmake --build build` (`-G Ninja` where there is no make) | asked |

"Asked": the first Run opens File › Project Settings…, where the program is
named once.

In a folder with an `.xcodeproj`, the project navigator (the first tab)
shows the project's groups in place of the folder's files, as Xcode's does,
on both systems: the project at the top, its groups and files in the
project's order, a folder Xcode keeps in step with the disk and a folder
reference (a blue folder) as the disk has them, each file's source control
letter at its right. A click on a file opens it, and on a group or folder
opens or closes it; products and SDK frameworks are listed but open nothing.
Reveal in Project Navigator and the Integrate menu's Selected Files work on
the groups.
It is read with libs-xcode's XCode.framework (the stack's on GNUstep; on
macOS `scripts/fetch-xcode-framework.sh` builds it into `.deps/`, and
`Makefile.apple` runs that when it is missing), and read again when the
project file changed and the window comes to the front.

A folder with both a Makefile and a CMakeLists.txt is built with the one this
machine has the tool for: make where there is make, else CMake (a Steam Deck
has CMake and Ninja, not make). A `"macos"` or `"gnustep"` section in the
settings can say otherwise.

## Building, running, debugging

| | | |
|---|---|---|
| Product › Build | ⌘B | the build command; its log in the navigator's Build tab, its errors and warnings in Issues (and in the open file's editor) |
| Product › Clean Build Folder | ⇧⌘K | the clean command |
| Product › Run | ⌘R | builds, then runs the program under the debugger: breakpoints, stepping, threads, variables, the console |
| Product › Perform Action › Run Without Building | ⌃⌘R | Run, without the build (or launch.json's preLaunchTask) first |
| Product › Perform Action › Run Without Debugging | | builds, then runs it, its output in the console |
| Product › Stop | ⌘. | stops the build, or the program |
| Product › Scheme › Choose Scheme | ⌃0 | the toolbar's scheme pop-up, open |
| Product › Scheme › Select Next / Previous Scheme | ⌃⌘] / ⌃⌘[ | the next or previous scheme (or launch configuration) |

The debugger is lldb-dap on macOS and gdb on Linux, each falling back on the
other. lldb can't launch a program where address randomization can't be
turned off, a container among them.

## Tests

Product › Test (⌘U) runs the project's tests, as Xcode's does,
each kind by the tool that runs it:

| Tests | Found | Run | One alone | Debugged |
|---|---|---|---|---|
| a GNUstep project's XCTest bundles (a GNUmakefile's `BUNDLE_NAME` that links XCTest, in its folder or one of its own, as UDCalc's `CalculatorTests/`) | the sources' `XCTestCase`s | `make debug=yes`, then `xctest` | `xctest -XCTest Suite.test` | `xctest` under the debugger |
| an Xcode project's (its scheme's test targets: the Test navigator shows theirs, as Xcode's does) | the sources' `XCTestCase`s | `xcodebuild -scheme <it> test`, in its test action's configuration (`buildtool test`) | `-only-testing:Target/Suite/test`, the target the one a folder of the test's path is named after (Xcode's layout), else the first | built for testing, the debugger waiting for the test host (or `xctest`), then `test-without-building`; with `buildtool`, `build`, then `xctest` under the debugger; for a test host, the debugger waiting for it and `xctest -host-debuggable -host` (the stack's), which lets it attach where Linux lets a debugger trace only what it started |
| CMake's (`add_test`, GoogleTest's discovered ones among them) | `ctest --show-only=json-v1`, in the build folder (CMake Tools' `cmake.buildDirectory`, else `build/`) | `ctest` | `ctest -R '^(a\|b)$'` | one test's command, in its folder |
| GoogleTest executables, found as C++ TestMate finds them (its `testMate.cpp.test.executables` glob, else its default, `{build,out}/**/*test*`) | each asked (`--help`, `--gtest_list_tests`) | each, in its folder | `--gtest_filter=Suite.Test` | the executable, as TestMate's `testMate.cpp.debug.configTemplate` says if there is one |
| an extension's (Objective-J's OJUnit tests, ObjJKit: the folder's project's, or those of the projects in its folders) | as its test runner finds them | its command | its command's | as its runner says: Objective-J's under Node, which waits on a port for the extension's debugger to attach |

A folder's tests are all there whichever scheme is chosen, as VS Code's
are whatever is launched: in a server's folder with an Xcode project and
Cappuccino applications, the XCTests run with the Xcode project's scheme
and the applications' OJUnit tests with ojtest, while one application is
the scheme.

When none of these runs anything, tasks.json's default `"test"` task, the
settings' own `"test"` command, or a Makefile's `check` (or `test`) target
runs them all.

The Test navigator (⌘6, the ◇ tab) lists the tests before any run: they
are found as the window opens, in the background, each kind's shown as it
is found, and found again when a test file is added or changed. It marks
each as its last run left it: ◇ not run, ✓ passed, ✗ failed (a failure's
message in its tool tip). A result is outdated, its mark dimmed, when what
the test tests changed after it ran (a test file, or for compiled tests any
source of the project); the next run of the test makes it current. A failed assertion is an issue at its line, in
Issues and in its file's editor. Run (▶) and Debug (the bug) do the tests
selected — a suite's all — or every one; so does the row's menu. A debugged
test's breakpoints stop, in the tests and in what they test.

Product › Perform Action › Test Selected Items (⌃⌥⌘U) runs the Test
navigator's selected tests, and Test Again (⌃⌥⌘G) the last run's tests, as
that run did (debugged, if it debugged them). Product › Clear Test Results
(⌃⌥⌘K) unmarks every test.

In the editor, each test method and each test class has Xcode's diamond in
place of its line number (VS Code's glyph): hollow until it runs, then green
with a check or red with a cross, dimmed when the result is outdated. A click on it runs the test (the class's:
all its tests); its menu runs it, debugs it, or reveals it in the Test
navigator.

## A project set up for VS Code

A folder with `.vscode/tasks.json` and `.vscode/launch.json` works as it is,
read as VS Code reads them (comments and trailing commas included):

- **Build** runs the default build task (`"group": { "kind": "build",
  "isDefault": true }`), what it `dependsOn` first; Product › Perform Action › Run Task runs any.
- **Run** uses the launch configuration chosen in Product › Scheme › Launch
  Configuration (launch.json's first until one is chosen): its
  `preLaunchTask`, then its `program`, `args`, `cwd` and `env` (or the C/C++
  extension's `environment`). `"lldb"`, `"lldb-dap"` and `"cppdbg"` with
  `"MIMode": "lldb"` run under lldb-dap; `"cppdbg"` with `"MIMode": "gdb"`
  and `"gdb"` under gdb (`miDebuggerPath` too). An `"attach"` attaches to
  its `processId`, or to what listens on its `port`.
- `"osx"` and `"linux"` properties override the rest on that system.
- VS Code's variables: `${workspaceFolder}`, `${workspaceFolderBasename}`,
  `${file}`, `${fileBasename}`, `${fileBasenameNoExtension}`, `${fileDirname}`,
  `${fileExtname}`, `${relativeFile}`, `${cwd}`, `${userHome}`, `${env:NAME}`.

Without them, what follows is used.

## Finding and changing code

As in Xcode, with the language server doing the work:

| | | |
|---|---|---|
| File › Open Quickly… | ⇧⌘O | a file by the letters of its name (ripgrep's list, so `.gitignore`'s files are left out), or a symbol (`workspace/symbol`) |
| Navigate › Jump to Definition | ⌃⌘J | where the symbol at the caret is defined |
| Find › Find Selected Symbol in Workspace | ⇧⌃⌘F | everywhere it is used, in the Find navigator |
| Find › Find in Workspace… | ⇧⌘F | the folder's files searched (ripgrep, else grep), the matches by file in the Find navigator (⌘4) |
| Editor › Refactor › Rename… | ⌃⌘E | edited where it stands, as in Xcode: every place it is in the file changes as you type; Return, and the other files change too (open ones through their editors, the others on disk); Escape puts it back |
| Editor › Structure › Format File | ⌃⇧I | the server's formatting (clangd follows the project's `.clang-format`) |
| Editor › Change Language Mode… | ⌘K M | VS Code's language pick (also the inspector's Language): a language for the document until it closes, Auto Detect for its file's own, or Configure File Association to set `files.associations` for its extension (in the folder's `.vscode/settings.json` if that has it, else in yours) |
| Editor › Fix Issue at Cursor | ⌃⌥⌘F | the caret's issue and the server's fixes for it (then its refactorings), in a Fix-its panel at the issue, as Xcode's: Return or a click applies one, the arrows choose, Escape puts it away |

What only the compiler knows is coloured too: clangd's semantic tokens, over
tree-sitter's colours. A macro, a parameter, a field, a type behind a typedef
each get their own colour, and code an `#if` leaves out is greyed as a
comment. They come again whenever the typing pauses.

Typing `(` or `,` in a call shows the function's signature, the parameter
there in bold. Resting the caret on a symbol highlights it wherever it occurs
in the file, the places it is assigned to in a warmer colour.

## The terminal

View › Debug Area › Terminal (⌃`) opens a shell in the bottom area: the switch at the
right of its bar goes between the debugger's variables and console, the
terminal, and what extensions show there (a SQL document's results). The shell is your login shell (`$SHELL`), in the project's folder;
on GNUstep it gets the build's environment (GNUstep.sh's), so `make` there
works as Build does. It is xterm's terminal, as libvterm reads it (Neovim's
terminal library, compiled in, fetched at the commit `scripts/grammars.lock`
names): colours, a full-screen program's own screen (vim, less, top), the
lines that scroll off kept above. A drag selects, ⌘C copies, ⌘V pastes (in
brackets, when the shell asks). When the shell ends, the screen says so, and
⌃` starts another.

## Changes made elsewhere

The folder is watched (FSEvents on macOS, inotify on Linux): the navigator
lists what a build or git makes, an open file with no edits of its own takes
what another program wrote (one with edits keeps them), and the language
servers are told.

## Settings

What can't be guessed is set in File › Project Settings…, or in the folder's
`.udcode/settings.json`, which goes with the project. One file serves both
systems: a `"macos"` or `"gnustep"` section overrides the rest on that system,
as VS Code's `launch.json` has `"osx"` and `"linux"`. Project Settings writes
this system's section only.

`files.associations` is read as VS Code reads it, from the folder's
`.vscode/settings.json` and from yours: `~/Library/Application
Support/UDCode/User/settings.json` on macOS, `$XDG_CONFIG_HOME/UDCode/User`
(else `~/.config/UDCode/User`) on Linux, `%APPDATA%\UDCode\User` on Windows.
Changes to either take effect at once.

```json
{
  "build": "make",
  "clean": "make clean",
  "run": {
    "program": "obj/hello",
    "arguments": "--verbose \"two words\"",
    "directory": ".",
    "environment": { "NSZombieEnabled": "YES" }
  },
  "debugger": "lldb",
  "languageServers": { "c": ["clangd", "--background-index"] },
  "macos":   { "build": "make -f Makefile.apple", "run": { "program": "build/Hello.app" } },
  "gnustep": { "run": { "program": "Hello.app" } }
}
```

- `schemes`: a scheme's own settings, by its identifier (its build system's
  name and its own: `"Cappuccino: Desk"`), over the rest when it is the scheme
  chosen; Edit Scheme… writes its `run`'s `program`, `arguments` and
  `environment`.
- `debugger`: `"lldb"`, `"gdb"`, or any debug adapter's command, as an array.
- `languageServers`: a language mode's server, in place of its bundle's.
- Paths are relative to the folder. An application's path runs its executable.

## clangd

The C and Objective-C bundles name clangd, found on PATH, in Xcode, or under a
distribution's versioned names (`clangd-18`). A project's files share one
clangd, rooted at its folder, which finds the project's `compile_commands.json`
itself (CMake's, or Bear's for make). Otherwise it is told how each file
compiles:

- A GNUstep make project: each file's command from a dry run of make.
- An Xcode project: each source file's command from its target's Debug
  settings (`xcodebuild -showBuildSettings`, buildtool's on GNUstep; the
  targets of the first scheme that runs something, as it builds them, the
  other targets' built where it builds): the SDK, the language standards, ARC, modules, definitions,
  header and framework search paths, the products' folder's `include` and
  frameworks (as Xcode adds them), the prefix header, other flags, the file's own flags, and the
  folders of the project's headers, as Xcode's header map finds a header by
  its name. The headers (the project's, and those in its folder), and a file
  no target compiles, get the flags of the first target that compiles any; a
  header as an Objective-C header (Objective-C++ when the project compiles
  C++), as the files that import it compile it.
- Anything else: GNUstep's flags (`gnustep-config --objc-flags`) on GNUstep,
  the SDK on macOS, and the folder's headers.

## The pieces

| Piece | Where | What |
|---|---|---|
| `UDProject` | UDCodeKit `Project/` | a folder's settings, the build's environment; the rest its build system's and the extensions' |
| `UDBuildSystem`, `UDTestRunner`, `UDDebugger` | UDCodeKit `Project/`, `Debug/` | what a build system, a test runner and a debugger are: the extensions bring them (`UDExtension`), the core knows none; `UDCommandTestRunner` runs the project's test command |
| `UDCFamilyPlugin` | `Plugins/CFamily` (CFamily.bundle, in UDCode's PlugIns) | the C family: GNUstep make, Makefile.apple, Xcode, make, CMake; XCTest bundles, Xcode's test targets, CTest, GoogleTest (found as C++ TestMate finds them), and their runs' output; lldb-dap, gdb; GNUstep's environment; how each file compiles, for clangd; an `.xcodeproj`'s groups as the project navigator |
| `UDXcodeGroups` | `Plugins/CFamily` | an `.xcodeproj`'s groups, read with XCode.framework: what each holds, the file each stands for, the element of a file |
| `UDXcodeGroupsNavigator` | `Plugins/CFamily` | a window's project navigator for an `.xcodeproj` (`UDProjectNavigator`): its groups as a tree (`UDTreeViewController`), files opened and revealed, read again when the project file changes |
| `UDTestCatalog` | UDCodeKit `Project/` | the tests, each suite's runner, a run of several kinds |
| `UDToolLocator` | UDCodeKit `Project/` | where tools are: PATH, Xcode's toolchain, Homebrew's, a distribution's versioned LLVM names |
| `UDFileNavigatorViewController` | UDCodeKit `Project/`, `UDFileNavigator.xib` | the folder's files |
| `UDBuildRunner` | UDCodeKit `Project/` | the build command, its output, its diagnostics by file |
| `UDBuildLogViewController` | UDCodeKit `Project/`, `UDBuildLog.xib` | the build's log and how it went |
| `UDProjectSettingsController` | UDCodeKit `Project/`, `UDProjectSettings.xib` | the settings sheet |
| `UDSchemeEditorController` | UDCodeKit `Project/`, `UDSchemeEditor.xib` | Edit Scheme…: a scheme's Run: what runs, its arguments and environment, its pre-actions |
| `UDSchemeRunOptions` | UDCodeKit `Project/` | a scheme's Run arguments and environment variables, each on or off |
| `UDTasks` | UDCodeKit `Project/` | `.vscode/tasks.json` and `launch.json`, as VS Code reads them |
| `UDFileWatcher` | UDCodeKit `Project/` | the folder watched: FSEvents, inotify |
| `UDSearchResultsViewController` | UDCodeKit `Project/`, `UDSearchResults.xib` | the Find navigator: workspace search, references |
| `UDOpenQuicklyController` | UDCodeKit `Project/`, `UDOpenQuickly.xib` | Open Quickly |
| `UDSettingsFile` | UDCodeKit `Project/` | a VS Code settings.json (yours, a folder's): its `files.associations`, one set in its text |
| `UDQuickPickController` | UDCodeKit `Workbench/`, `UDQuickPick.xib` | VS Code's quick pick (Change Language Mode's) |
| `UDWorkspaceEdit` | UDCodeKit `LSP/` | a server's WorkspaceEdit or TextEdits, applied |
| `UDOccurrencesHighlighter` | UDCodeKit `Highlighters/` | the caret's symbol, where it occurs |
| `UDSemanticTokensHighlighter` | UDCodeKit `Highlighters/` | a server's semantic tokens, named as tree-sitter's captures |
| `UDLinkedEditing` | UDCodeKit `Highlighters/` | places edited together (Rename Symbol's) |
| `UDIssuePopupController` | UDCodeKit `Workbench/`, `UDIssuePopup.xib` | an issue's Fix-its |
| `UDTerminalViewController` | UDCodeKit `Terminal/`, `UDTerminal.xib` | a shell in a terminal |
| `UDTerminalView` | UDCodeKit `Terminal/` | libvterm's screen, drawn; keys, selection, paste |
| `UDPseudoTerminal` | UDCodeKit `Terminal/` | a program on a pseudo-terminal of its own (forkpty) |
| `UDDocumentWindowController` | UDCode | the project window: navigator, tabs, the menus' actions |
| `UDWelcomeWindowController` | UDCode, `UDWelcomeWindow.xib` | the Welcome window: new, clone, open, the recent projects |

How this compares with VS Code: [architecture.md](architecture.md).

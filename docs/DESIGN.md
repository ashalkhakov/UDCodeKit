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
| **Information holder** knows facts and answers questions about them | `UDTextModel` (the text), `UDLanguageMode` (a language), `UDSyntaxNode` (a parse), `UDPlistItem` (a property list) |
| **Structurer** keeps objects and the links between them | `UDLanguageModeRegistry`, `UDCodeDocument` (a file's text, mode and custom document) |
| **Service provider** does one kind of work on request | `UDPlistKeyInfo` |
| **Coordinator** turns a request into others' work, deciding little | `UDPlistTextDocument`, `UDPlistBinaryDocument` |
| **Controller** decides how a view answers the user | `UDDocumentWindowController`, `UDPlistEditorViewController` |
| **Interfacer** connects UDCodeKit to what is outside it | the extensions' principal classes (`UDExtension`: `UDPlistPlugin`, the grammar bundles') |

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
  identifier, file extension and file name; each open folder's
  `files.associations`.
- **Decides:** a file's mode, as VS Code does: its folder's
  `files.associations` (the longest matching glob), else the last registered
  for its whole name, else for the longest extension its name ends with, and
  only for a file none of those is for, the last whose `firstLine` pattern
  its first line matches.
- **Collaborates with:** `UDLanguageMode`, the bundles' `LanguageInfo.plist`.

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
  array (removed), a saved window frame (read out).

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

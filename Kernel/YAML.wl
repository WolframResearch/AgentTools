(* ::Section::Closed:: *)
(*Package Header*)
BeginPackage[ "Wolfram`AgentTools`YAML`" ];
Begin[ "`Private`" ];

Needs[ "Wolfram`AgentTools`"        ];
Needs[ "Wolfram`AgentTools`Common`" ];

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Reading YAML*)
(* YAML is read with the built-in YAML format. *)

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*importYAML*)
(* Returns an empty mapping when the file is missing or empty *)
importYAML // beginDefinition;

importYAML[ file_ ] := Enclose[
    Module[ { path },
        path = ConfirmBy[ ExpandFileName @ file, StringQ, "Path" ];
        If[ FileExistsQ @ path, importYAMLText[ readUTF8File @ path, path ], <| |> ]
    ],
    throwInternalFailure
];

importYAML // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*readUTF8File*)
(* Returns $Failed if the file can't be read *)
readUTF8File // beginDefinition;
readUTF8File[ path_String ] :=
    Replace[ ReadByteArray @ path, { EndOfFile -> "", b_ByteArray :> ByteArrayToString[ b, "UTF-8" ] } ];
readUTF8File // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*importYAMLString*)
importYAMLString // beginDefinition;
importYAMLString[ s_String ] := importYAMLText[ s, "<input>" ];
importYAMLString // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*importYAMLText*)
importYAMLText // beginDefinition;

importYAMLText[ text0_String, source_String ] :=
    Module[ { text, data },
        (* The checks in importableYAMLQ work on lines, so a byte order mark (which the built-in importer skips) is removed
           first, and line breaks are normalized (the built-in importer treats CRLF and CR like LF) *)
        text = StringReplace[ StringDelete[ text0, StartOfString ~~ "\:feff" ], "\r\n" | "\r" -> "\n" ];
        data = builtInYAMLImport @ text;
        If[ ! importableYAMLQ[ text, data ], throwFailure[ "InvalidYAMLFormat", source ] ];
        (* A document that is empty (or only has comments) imports as Null *)
        Replace[ data, Null -> <| |> ]
    ];

importYAMLText[ $Failed, source_String ] := throwFailure[ "InvalidYAMLFormat", source ];

importYAMLText // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*builtInYAMLImport*)
(* ImportString reads its string argument as UTF-8 bytes (so a decoded character in U+0080-U+00FF, like an accented
   letter, fails to import), so the string is imported as bytes instead. The built-in importer's messages are suppressed,
   since InvalidYAMLFormat is issued instead. *)
builtInYAMLImport // beginDefinition;
builtInYAMLImport[ text_String ] := Quiet @ ImportByteArray[ StringToByteArray[ text, "UTF-8" ], "YAML" ];
builtInYAMLImport // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*importableYAMLQ*)
(* False if the import failed, or if the built-in importer accepted a document that can't be written back faithfully.
   The YAML of a user's MCP client configuration is written back after a change, so this keeps their data safe. *)
importableYAMLQ // beginDefinition;

importableYAMLQ[ text_String, data_ ] := And[
    (* This includes integers that don't fit in 64 bits, which import as $Failed within the data *)
    FreeQ[ data, $Failed ],
    (* The built-in importer ignores a %YAML 1.1 directive and does not apply YAML 1.1 merge keys ("<<: *anchor"), which
       Continue's documentation suggests for its config.yaml. Any number of spaces or tabs can come before the version. *)
    ! StringContainsQ[ text, StartOfLine ~~ "%YAML" ~~ (" " | "\t").. ~~ "1.1" ],
    (* The built-in importer reads only the first document, so the others would be lost when the file is written back
       (or all of the file, if the first document is empty) *)
    singleDocumentQ @ text,
    (* The built-in importer (15.0 and 16.0) accepts a quoted string that is never closed if whitespace follows it, and
       the string swallows the rest of the document. Without the trailing whitespace, the import fails. *)
    FreeQ[ builtInYAMLImport @ StringDelete[ text, WhitespaceCharacter.. ~~ EndOfString ], $Failed ]
];

importableYAMLQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*singleDocumentQ*)
(* True if the document's content has no line that starts another document: a document marker ("---" or "...") or a
   directive ("%"). The built-in importer silently stops reading at such a line. These lines can't be part of a scalar,
   so this doesn't need to parse the YAML. A document that ends with "..." is refused too, which is simpler and unlikely
   to matter. *)

(* A line that can come before the "---" of the first document: a blank line, a comment, or a directive *)
$$beforeDocument = (WhitespaceCharacter... ~~ ("" | ("#" ~~ ___))) | ("%" ~~ ___);

(* The "---" line that starts a document, which can be followed by content *)
$$documentStart = "---" ~~ ("" | ((" " | "\t") ~~ ___));

(* A line that starts another document *)
$$documentBoundary = $$documentStart | ("..." ~~ ("" | ((" " | "\t") ~~ ___))) | ("%" ~~ ___);

singleDocumentQ // beginDefinition;

singleDocumentQ[ text_String ] :=
    Module[ { lines, body },
        lines = StringSplit[ text, "\n", All ];
        (* Skip the blank lines, comments and directives before the document, and the "---" that starts it *)
        body = Drop[ lines, LengthWhile[ lines, StringMatchQ @ $$beforeDocument ] ];
        If[ body =!= { } && StringMatchQ[ First @ body, $$documentStart ], body = Rest @ body ];
        NoneTrue[ body, StringMatchQ @ $$documentBoundary ]
    ];

singleDocumentQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Writing YAML*)

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*exportYAML*)
exportYAML // beginDefinition;

exportYAML[ file_, data_ ] := Enclose[
    Module[ { path, content },
        path    = ConfirmBy[ ExpandFileName @ ensureFilePath @ file, StringQ, "Path" ];
        content = ConfirmBy[ exportYAMLString @ data, StringQ, "Content" ];
        ConfirmBy[ writeYAMLString[ path, content ], FileExistsQ, "Write" ];
        File @ path
    ],
    throwInternalFailure
];

exportYAML // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*writeYAMLString*)
writeYAMLString // beginDefinition;

writeYAMLString[ path_String, content_String ] :=
    Module[ { stream },
        stream = OpenWrite[ path, CharacterEncoding -> "UTF-8" ];
        WriteString[ stream, content ];
        If[ ! StringEndsQ[ content, "\n" ], WriteString[ stream, "\n" ] ];
        Close @ stream;
        path
    ];

writeYAMLString // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*exportYAMLString*)
(* Uses the built-in YAML format. ExportString would give the UTF-8 bytes of the YAML as characters, so the bytes are
   decoded here. *)
exportYAMLString // beginDefinition;

exportYAMLString[ data_ ] := Enclose[
    Module[ { bytes },
        bytes = ConfirmBy[ ExportByteArray[ data, "YAML" ], ByteArrayQ, "Bytes" ];
        ConfirmBy[ ByteArrayToString[ bytes, "UTF-8" ], StringQ, "String" ]
    ],
    throwInternalFailure
];

exportYAMLString // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Writing SKILL.md Frontmatter*)
(* AgentTools' own YAML writer, used only for the frontmatter of generated SKILL.md files. The built-in YAML format
   quotes every key and string, and a generated SKILL.md must stay byte-identical across AgentTools and Wolfram versions,
   because deployments compare its hash to detect changes. *)

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*frontmatterYAMLString*)
frontmatterYAMLString // beginDefinition;

frontmatterYAMLString[ frontmatter_Association ] := Enclose[
    Block[ { $yamlDepth = 0 },
        ConfirmBy[ formatYAMLValue @ frontmatter, StringQ, "Formatted" ]
    ],
    throwInternalFailure
];

frontmatterYAMLString // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*Indentation state*)
$yamlDepth = 0;
$yamlIndent := StringJoin @ ConstantArray[ "  ", $yamlDepth ];

descendYAML // Attributes = { HoldFirst };
descendYAML[ eval_ ] := Internal`InheritedBlock[ { $yamlDepth }, $yamlDepth += 1; eval ];

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*formatYAMLValue*)
(* Top-level dispatch.  An empty association becomes "{}", an empty list becomes
   "[]", and other top-level associations/lists become block constructs starting
   at column 0. *)
formatYAMLValue // beginDefinition;

formatYAMLValue[ <| |> ] := "{}";
formatYAMLValue[ {  } ] := "[]";

formatYAMLValue[ as_? AssociationQ ] :=
    StringRiffle[ KeyValueMap[ formatYAMLMappingEntry, as ], "\n" ];

formatYAMLValue[ list_List ] :=
    StringRiffle[ formatYAMLSequenceItem /@ list, "\n" ];

formatYAMLValue[ scalar_ ] := formatYAMLScalar @ scalar;

formatYAMLValue // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*formatYAMLMappingEntry*)
formatYAMLMappingEntry // beginDefinition;

(* Empty nested association *)
formatYAMLMappingEntry[ key_, <| |> ] :=
    $yamlIndent <> formatYAMLKey @ key <> ": {}";

(* Nested association: emit "key:" then indent the children *)
formatYAMLMappingEntry[ key_, as_? AssociationQ ] :=
    $yamlIndent <> formatYAMLKey @ key <> ":\n" <>
        descendYAML @ formatYAMLValue @ as;

(* Empty list *)
formatYAMLMappingEntry[ key_, {  } ] :=
    $yamlIndent <> formatYAMLKey @ key <> ": []";

(* List of associations -> block sequence *)
formatYAMLMappingEntry[ key_, list: { __? AssociationQ } ] :=
    $yamlIndent <> formatYAMLKey @ key <> ":\n" <>
        descendYAML @ formatYAMLValue @ list;

(* List of scalars -> flow sequence (e.g. allowed-tools: [Bash, Read]) *)
formatYAMLMappingEntry[ key_, list_List ] :=
    $yamlIndent <> formatYAMLKey @ key <> ": " <> formatYAMLFlowList @ list;

(* Null value *)
formatYAMLMappingEntry[ key_, Null ] :=
    $yamlIndent <> formatYAMLKey @ key <> ":";

(* Scalar value *)
formatYAMLMappingEntry[ key_, value_ ] :=
    $yamlIndent <> formatYAMLKey @ key <> ": " <> formatYAMLScalar @ value;

formatYAMLMappingEntry // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*formatYAMLSequenceItem*)
formatYAMLSequenceItem // beginDefinition;

formatYAMLSequenceItem[ <| |> ] :=
    $yamlIndent <> "- {}";

(* Render the entries one indent level deeper so subsequent keys line up with
   the first key (which sits two columns past the "-").  The first line's deeper
   indent is then replaced with "<parent indent>- " to splice the dash in. *)
formatYAMLSequenceItem[ as_? AssociationQ ] :=
    Module[ { childIndent, body },
        childIndent = $yamlIndent <> "  ";
        body = descendYAML @ StringRiffle[
            KeyValueMap[ formatYAMLMappingEntry, as ],
            "\n"
        ];
        $yamlIndent <> "- " <> StringDrop[ body, StringLength @ childIndent ]
    ];

formatYAMLSequenceItem[ list_List ] :=
    $yamlIndent <> "- " <> formatYAMLFlowList @ list;

formatYAMLSequenceItem[ value_ ] :=
    $yamlIndent <> "- " <> formatYAMLScalar @ value;

formatYAMLSequenceItem // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*formatYAMLFlowList*)
formatYAMLFlowList // beginDefinition;
formatYAMLFlowList[ {  } ] := "[]";
formatYAMLFlowList[ list_List ] := "[" <> StringRiffle[ formatYAMLScalar /@ list, ", " ] <> "]";
formatYAMLFlowList // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*formatYAMLKey*)
(* Quote a key only if it contains characters that would confuse the parser.
   Plain identifiers and identifiers with hyphens/underscores stay unquoted; keys
   with colons, quotes, leading/trailing whitespace, or other special characters
   become double-quoted. *)
formatYAMLKey // beginDefinition;

formatYAMLKey[ key_String ] :=
    If[ plainScalarQ @ key, key, formatDoubleQuoted @ key ];

formatYAMLKey[ key_ ] := formatYAMLKey @ ToString @ key;

formatYAMLKey // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*formatYAMLReal*)
(* Convert a Real to a YAML-compatible numeric string.  ToString on a Real can
   emit Wolfram Language scientific notation like "1.5*^20" (or even multi-line
   superscript form), neither of which is valid YAML.  JSON's number grammar is
   a strict subset of YAML 1.2's float grammar, so we delegate to the JSON
   serializer to get plain decimals or "e"-style exponents that round-trip
   cleanly through importYAMLString and external YAML parsers. *)
formatYAMLReal // beginDefinition;
formatYAMLReal[ r_Real ] := Developer`WriteRawJSONString @ r;
formatYAMLReal // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*formatYAMLScalar*)
formatYAMLScalar // beginDefinition;

formatYAMLScalar[ True  ] := "true";
formatYAMLScalar[ False ] := "false";
formatYAMLScalar[ Null  ] := "null";
formatYAMLScalar[ n_Integer ] := ToString @ n;
formatYAMLScalar[ r_Real    ] := formatYAMLReal @ r;

formatYAMLScalar[ s_String ] :=
    If[ plainScalarQ @ s, s, formatDoubleQuoted @ s ];

formatYAMLScalar[ as_? AssociationQ ] :=
    "{" <> StringRiffle[
        KeyValueMap[ Function[ { k, v }, formatYAMLKey[ k ] <> ": " <> formatYAMLScalar @ v ], as ],
        ", "
    ] <> "}";

formatYAMLScalar[ list_List ] := formatYAMLFlowList @ list;

formatYAMLScalar[ other_ ] := formatDoubleQuoted @ ToString @ other;

formatYAMLScalar // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*plainScalarQ*)
(* True when a string can be safely emitted without quoting.  Errs on the side of
   quoting:  any character that could change the parse, any leading/trailing
   whitespace, or anything that looks like a YAML literal forces quoting. *)
plainScalarQ // beginDefinition;

plainScalarQ[ "" ] := False;

plainScalarQ[ s_String ] :=
    Which[
        StringMatchQ[ s, WhitespaceCharacter ~~ ___ ], False,
        StringMatchQ[ s, ___ ~~ WhitespaceCharacter ], False,
        StringContainsQ[ s, ":" | "#" | "\"" | "'" | "[" | "]" | "{" | "}" | "," | "&" | "*" | "!" | "|" | ">" | "%" | "@" | "`" | "\n" | "\r" | "\t" ], False,
        StringStartsQ[ s, "-" | "?" ], False,
        MemberQ[
            { "true", "True", "TRUE", "false", "False", "FALSE",
              "null", "Null", "NULL", "yes", "Yes", "YES",
              "no", "No", "NO", "on", "On", "ON", "off", "Off", "OFF", "~" },
            s
        ], False,
        integerStringQ @ s, False,
        floatStringQ @ s, False,
        True, True
    ];

plainScalarQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*formatDoubleQuoted*)
formatDoubleQuoted // beginDefinition;

formatDoubleQuoted[ s_String ] :=
    "\"" <> StringReplace[ s, {
        "\\" -> "\\\\",
        "\"" -> "\\\"",
        "\n" -> "\\n",
        "\t" -> "\\t",
        "\r" -> "\\r"
    } ] <> "\"";

formatDoubleQuoted // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*integerStringQ / floatStringQ*)
integerStringQ // beginDefinition;
integerStringQ[ s_String ] := StringMatchQ[ s, ("-"|"+"|"") ~~ DigitCharacter.. ];
integerStringQ // endDefinition;

floatStringQ // beginDefinition;
floatStringQ[ s_String ] := StringMatchQ[ s,
    ("-"|"+"|"") ~~ Alternatives[
        DigitCharacter.. ~~ "." ~~ DigitCharacter... ~~ ((("e"|"E") ~~ ("-"|"+"|"") ~~ DigitCharacter..) | ""),
        DigitCharacter.. ~~ ("e"|"E") ~~ ("-"|"+"|"") ~~ DigitCharacter..
    ]
];
floatStringQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Package Footer*)
addToMXInitialization[
    Null
];

End[ ];
EndPackage[ ];

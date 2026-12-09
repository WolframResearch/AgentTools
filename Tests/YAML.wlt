(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Initialization*)
VerificationTest[
    Needs[ "Wolfram`AgentToolsTests`", FileNameJoin @ { DirectoryName @ $TestFileName, "Common.wl" } ],
    Null,
    SameTest -> MatchQ,
    TestID   -> "GetDefinitions"
]

VerificationTest[
    Needs[ "Wolfram`AgentTools`" ],
    Null,
    SameTest -> MatchQ,
    TestID   -> "LoadContext"
]

(* :!CodeAnalysis::BeginBlock:: *)
(* :!CodeAnalysis::Disable::PrivateContextSymbol:: *)

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Helper Functions*)

(* Setup a temporary file to use for testing YAML I/O *)
testYAMLFile = Function[
    File @ FileNameJoin @ { $TemporaryDirectory, StringJoin[ "yaml_test_", CreateUUID[ ], ".yaml" ] }
];

(* Clean up any test files that might be created *)
cleanupTestFiles = Function[ files,
    DeleteFile /@ Select[ Flatten[ { files } ], FileExistsQ ]
];


(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*frontmatterYAMLString -- Scalars*)
(* The exact output of frontmatterYAMLString determines the hash of a generated SKILL.md, so changing it makes
   redeployed generated skills look like they were updated. *)
VerificationTest[
    Wolfram`AgentTools`Common`frontmatterYAMLString[ <| "k" -> "hello" |> ],
    "k: hello",
    SameTest -> Equal,
    TestID   -> "FrontmatterYAMLString-PlainString"
]

VerificationTest[
    Wolfram`AgentTools`Common`frontmatterYAMLString[ <| "k" -> "a: b" |> ],
    "k: \"a: b\"",
    SameTest -> Equal,
    TestID   -> "FrontmatterYAMLString-StringWithColon"
]

VerificationTest[
    Wolfram`AgentTools`Common`frontmatterYAMLString[ <| "k" -> "true" |> ],
    "k: \"true\"",
    SameTest -> Equal,
    TestID   -> "FrontmatterYAMLString-LiteralLikeString"
]

VerificationTest[
    Wolfram`AgentTools`Common`frontmatterYAMLString[ <| "k" -> "42" |> ],
    "k: \"42\"",
    SameTest -> Equal,
    TestID   -> "FrontmatterYAMLString-NumericLikeString"
]

VerificationTest[
    Wolfram`AgentTools`Common`frontmatterYAMLString[ <| "k" -> "line1\nline2" |> ],
    "k: \"line1\\nline2\"",
    SameTest -> Equal,
    TestID   -> "FrontmatterYAMLString-MultilineString"
]

VerificationTest[
    Wolfram`AgentTools`Common`frontmatterYAMLString[ <| "k" -> 42 |> ],
    "k: 42",
    SameTest -> Equal,
    TestID   -> "FrontmatterYAMLString-Integer"
]

VerificationTest[
    Wolfram`AgentTools`Common`frontmatterYAMLString[ <| "k" -> True, "j" -> False |> ],
    "k: true\nj: false",
    SameTest -> Equal,
    TestID   -> "FrontmatterYAMLString-Booleans"
]

VerificationTest[
    Wolfram`AgentTools`Common`frontmatterYAMLString[ <| "k" -> Null |> ],
    "k:",
    SameTest -> Equal,
    TestID   -> "FrontmatterYAMLString-Null"
]

VerificationTest[
    Wolfram`AgentTools`Common`frontmatterYAMLString[ <| "k" -> 3.14 |> ],
    "k: 3.14",
    SameTest -> Equal,
    TestID   -> "FrontmatterYAMLString-RealSimple"
]

VerificationTest[
    Wolfram`AgentTools`Common`frontmatterYAMLString[ <| "k" -> 1.5*^20 |> ],
    "k: 1.5e20",
    SameTest -> Equal,
    TestID   -> "FrontmatterYAMLString-RealLargeExponent"
]

VerificationTest[
    Wolfram`AgentTools`Common`frontmatterYAMLString[ <| "k" -> 1.0*^-10 |> ],
    "k: 1.0e-10",
    SameTest -> Equal,
    TestID   -> "FrontmatterYAMLString-RealSmallExponent"
]

VerificationTest[
    Wolfram`AgentTools`Common`frontmatterYAMLString[ <| "k" -> 100. |> ],
    "k: 1.0e2",
    SameTest -> Equal,
    TestID   -> "FrontmatterYAMLString-RealWholeNumber"
]

VerificationTest[
    Wolfram`AgentTools`Common`frontmatterYAMLString[ <| "a b" -> 1, "c:d" -> 2 |> ],
    "a b: 1\n\"c:d\": 2",
    SameTest -> Equal,
    TestID   -> "FrontmatterYAMLString-Keys"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*frontmatterYAMLString -- Mappings and Sequences*)
VerificationTest[
    Wolfram`AgentTools`Common`frontmatterYAMLString[ <| "a" -> <| "b" -> 1 |> |> ],
    "a:\n  b: 1",
    SameTest -> Equal,
    TestID   -> "FrontmatterYAMLString-NestedMapping"
]

VerificationTest[
    Wolfram`AgentTools`Common`frontmatterYAMLString[ <| "a" -> <| "b" -> <| "c" -> "deep" |> |> |> ],
    "a:\n  b:\n    c: deep",
    SameTest -> Equal,
    TestID   -> "FrontmatterYAMLString-DeeplyNestedMapping"
]

VerificationTest[
    Wolfram`AgentTools`Common`frontmatterYAMLString[ <| "a" -> <| |> |> ],
    "a: {}",
    SameTest -> Equal,
    TestID   -> "FrontmatterYAMLString-EmptyNestedMapping"
]

VerificationTest[
    Wolfram`AgentTools`Common`frontmatterYAMLString[ <| "args" -> { "a", "b", "c" } |> ],
    "args: [a, b, c]",
    SameTest -> Equal,
    TestID   -> "FrontmatterYAMLString-FlowSequence"
]

VerificationTest[
    Wolfram`AgentTools`Common`frontmatterYAMLString[ <| "args" -> { } |> ],
    "args: []",
    SameTest -> Equal,
    TestID   -> "FrontmatterYAMLString-EmptySequence"
]

VerificationTest[
    Wolfram`AgentTools`Common`frontmatterYAMLString[ <| "items" -> { <| "name" -> "Alice", "age" -> 30 |>, <| "name" -> "Bob" |> } |> ],
    "items:\n  - name: Alice\n    age: 30\n  - name: Bob",
    SameTest -> Equal,
    TestID   -> "FrontmatterYAMLString-SequenceOfMappings"
]

VerificationTest[
    Wolfram`AgentTools`Common`frontmatterYAMLString[ <|
        "name"          -> "my-skill",
        "description"   -> "Use when: something happens",
        "allowed-tools" -> { "Bash", "Read" },
        "metadata"      -> <| "version" -> "1.0.0" |>
    |> ],
    "name: my-skill\ndescription: \"Use when: something happens\"\nallowed-tools: [Bash, Read]\nmetadata:\n  version: 1.0.0",
    SameTest -> Equal,
    TestID   -> "FrontmatterYAMLString-SkillFrontmatter"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*frontmatterYAMLString -- Round Trips*)
(* The frontmatter must read back as the same data with the built-in YAML importer, which LLMSkill uses too *)
VerificationTest[
    Module[ { data },
        data = <| "a" -> 1, "b" -> "hello", "c" -> True, "d" -> Null, "e" -> "true", "f" -> "a: b" |>;
        Wolfram`AgentTools`Common`importYAMLString[ Wolfram`AgentTools`Common`frontmatterYAMLString @ data ] == data
    ],
    True,
    SameTest -> Equal,
    TestID   -> "FrontmatterYAMLString-RoundTrip-FlatMapping"
]

VerificationTest[
    Module[ { data },
        data = <| "a" -> 1.5*^20, "b" -> 1.0*^-10, "c" -> 100., "d" -> 3.14 |>;
        Wolfram`AgentTools`Common`importYAMLString[ Wolfram`AgentTools`Common`frontmatterYAMLString @ data ] == data
    ],
    True,
    SameTest -> Equal,
    TestID   -> "FrontmatterYAMLString-RoundTrip-Reals"
]

VerificationTest[
    Module[ { data },
        data = <| "items" -> { <| "name" -> "Alice", "config" -> <| "key" -> "value" |> |>, <| "name" -> "Bob" |> } |>;
        Wolfram`AgentTools`Common`importYAMLString[ Wolfram`AgentTools`Common`frontmatterYAMLString @ data ] == data
    ],
    True,
    SameTest -> Equal,
    TestID   -> "FrontmatterYAMLString-RoundTrip-SequenceOfMappings"
]

VerificationTest[
    Module[ { data },
        data = <| "name" -> "caf\[EAcute]", "description" -> "\:65e5\:672c\:8a9e \[LongDash] \"quoted\"\nsecond line" |>;
        Wolfram`AgentTools`Common`importYAMLString[ Wolfram`AgentTools`Common`frontmatterYAMLString @ data ] == data
    ],
    True,
    SameTest -> Equal,
    TestID   -> "FrontmatterYAMLString-RoundTrip-NonASCII"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*exportYAML / exportYAMLString*)
(* ExportString would give the UTF-8 bytes as characters *)
VerificationTest[
    Wolfram`AgentTools`Common`exportYAMLString[ <| "a" -> "\[EAcute] \:65e5\:672c" |> ],
    "\"a\": \"\[EAcute] \:65e5\:672c\"",
    SameTest -> Equal,
    TestID   -> "ExportYAMLString-NonASCII"
]

(* The file is UTF-8 and ends with a newline *)
VerificationTest[
    Module[ { file, data, parsed, bytes },
        file = testYAMLFile[ ];
        data = <|
            "extensions" -> <|
                "Wolfram" -> <|
                    "name"    -> "Wolfram",
                    "cmd"     -> "/path/to/wolfram",
                    "args"    -> { "-run", "test" },
                    "enabled" -> True,
                    "envs"    -> <| "WOLFRAM_BASE" -> "/path/to/caf\[EAcute]" |>,
                    "type"    -> "stdio",
                    "timeout" -> 300
                |>
            |>
        |>;
        Wolfram`AgentTools`Common`exportYAML[ file, data ];
        parsed = Wolfram`AgentTools`Common`importYAML @ file;
        bytes  = Normal @ ReadByteArray @ file;
        cleanupTestFiles @ file;
        { parsed === data, Last @ bytes, ByteArrayToString[ ByteArray @ bytes, "UTF-8" ] === Wolfram`AgentTools`Common`exportYAMLString[ data ] <> "\n" }
    ],
    { True, 10, True },
    SameTest -> Equal,
    TestID   -> "ExportYAML-RoundTrip"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*importYAML / importYAMLString*)
(* ImportString would read the string as UTF-8 bytes and fail on characters in U+0080-U+00FF *)
VerificationTest[
    Wolfram`AgentTools`Common`importYAMLString[ "a: \[EAcute]" ],
    <| "a" -> "\[EAcute]" |>,
    SameTest -> Equal,
    TestID   -> "ImportYAMLString-Latin1Character"
]

VerificationTest[
    Wolfram`AgentTools`Common`importYAMLString[ "a: 1\r\nb: [x, 'y, z']\r\n" ],
    <| "a" -> 1, "b" -> { "x", "y, z" } |>,
    SameTest -> Equal,
    TestID   -> "ImportYAMLString-CRLF"
]

VerificationTest[
    { Wolfram`AgentTools`Common`importYAMLString[ "" ], Wolfram`AgentTools`Common`importYAMLString[ "# only a comment\n" ] },
    { <| |>, <| |> },
    SameTest -> Equal,
    TestID   -> "ImportYAMLString-Empty"
]

VerificationTest[
    Wolfram`AgentTools`Common`importYAML[ File @ FileNameJoin @ { $TemporaryDirectory, "yaml_nonexistent_" <> CreateUUID[ ] <> ".yaml" } ],
    <| |>,
    SameTest -> Equal,
    TestID   -> "ImportYAML-MissingFile"
]

VerificationTest[
    Module[ { file, result },
        file = testYAMLFile[ ];
        Close @ OpenWrite @ First @ file;
        result = Wolfram`AgentTools`Common`importYAML @ file;
        cleanupTestFiles @ file;
        result
    ],
    <| |>,
    SameTest -> Equal,
    TestID   -> "ImportYAML-EmptyFile"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Invalid YAML*)
VerificationTest[
    Module[ { file, result },
        file = testYAMLFile[ ];
        WithCleanup[
            Export[ First @ file, "a:\n  b: 1\n   c: 2\n", "String" ];
            result = Wolfram`AgentTools`Common`catchAlways @ Wolfram`AgentTools`Common`importYAML @ file,
            cleanupTestFiles @ file
        ];
        { result, result[ "MessageParameters" ] === { ExpandFileName @ First @ file } }
    ],
    { _Failure, True },
    { AgentTools::InvalidYAMLFormat },
    SameTest -> MatchQ,
    TestID   -> "ImportYAML-InvalidReportsFilePath"
]

VerificationTest[
    Module[ { result },
        result = Wolfram`AgentTools`Common`catchAlways @ Wolfram`AgentTools`Common`importYAMLString[ "key: [1, 2, 3" ];
        { result, result[ "MessageParameters" ] }
    ],
    { _Failure, { "<input>" } },
    { AgentTools::InvalidYAMLFormat },
    SameTest -> MatchQ,
    TestID   -> "ImportYAMLString-InvalidReportsInputLabel"
]

(* Such integers import as $Failed within the data, which must never be written back to a user's file *)
VerificationTest[
    Wolfram`AgentTools`Common`catchAlways @ Wolfram`AgentTools`Common`importYAMLString[ "a: 1\nbig: 123456789012345678901234567890" ],
    _Failure,
    { AgentTools::InvalidYAMLFormat },
    SameTest -> MatchQ,
    TestID   -> "ImportYAMLString-IntegerTooLarge"
]

(* The built-in importer accepts a quoted string that is never closed if whitespace follows it, and the string
   swallows the rest of the document, so a user's config would lose data when it's written back *)
VerificationTest[
    Wolfram`AgentTools`Common`catchAlways @ Wolfram`AgentTools`Common`importYAMLString[ "key: \"unterminated\n" ],
    _Failure,
    { AgentTools::InvalidYAMLFormat },
    SameTest -> MatchQ,
    TestID   -> "ImportYAMLString-UnterminatedQuoteWithNewline"
]

VerificationTest[
    Wolfram`AgentTools`Common`catchAlways @ Wolfram`AgentTools`Common`importYAMLString[ "GOOSE_MODEL: 'gpt-4o\nextensions:\n  developer:\n    enabled: true\n" ],
    _Failure,
    { AgentTools::InvalidYAMLFormat },
    SameTest -> MatchQ,
    TestID   -> "ImportYAMLString-UnterminatedQuoteMidFile"
]

(* The built-in importer ignores a %YAML 1.1 directive and does not apply merge keys (from Continue's documentation) *)
VerificationTest[
    Wolfram`AgentTools`Common`catchAlways @ Wolfram`AgentTools`Common`importYAMLString[
        "%YAML 1.1\n---\nmodel_defaults: &model_defaults\n  provider: openai\nmodels:\n  - name: mistral\n    <<: *model_defaults\n"
    ],
    _Failure,
    { AgentTools::InvalidYAMLFormat },
    SameTest -> MatchQ,
    TestID   -> "ImportYAMLString-YAML11Directive"
]

(* Any number of spaces or tabs can come before the version, a byte order mark can come before the directive, and a
   lone CR is a line break *)
VerificationTest[
    Quiet[ Wolfram`AgentTools`Common`catchAlways @ Wolfram`AgentTools`Common`importYAMLString[ # <> "\n---\nd: &d\n  provider: openai\nm:\n  <<: *d\n" ] ] & /@
        { "%YAML  1.1", "%YAML\t1.1", "\:feff%YAML 1.1", "# comment\r%YAML 1.1" },
    { Failure[ "AgentTools::InvalidYAMLFormat", _ ].. },
    SameTest -> MatchQ,
    TestID   -> "ImportYAMLString-YAML11DirectiveSpellings"
]

(* The built-in importer reads only the first document, and silently stops at a directive line, so the rest would be
   lost when a config is written back. If the first document is empty, all of the config would be lost. *)
VerificationTest[
    Quiet[ Wolfram`AgentTools`Common`catchAlways @ Wolfram`AgentTools`Common`importYAMLString @ # ] & /@ {
        "a: 1\n---\nb: 2\n",
        "---\na: 1\n---\nb: 2\n",
        "---\n---\na: 1\n",
        "...\na: 1\n",
        "\:feff...\na: 1\n",
        "a: 1\r\n---\r\nb: 2\r\n",
        "---\r\n---\r\na: 1\r\n",
        "a: 1\r---\rb: 2\r",
        "models:\n  - name: x\n%YAML 1.2\n  - name: y\n"
    },
    { Failure[ "AgentTools::InvalidYAMLFormat", _ ].. },
    SameTest -> MatchQ,
    TestID   -> "ImportYAMLString-MultipleDocuments"
]

(* A single document can start with "---" after blank lines, comments and directives, and a byte order mark is skipped *)
VerificationTest[
    Wolfram`AgentTools`Common`importYAMLString /@ {
        "\:feffa: 1\n",
        "# comment\n%YAML 1.2\n---\na: 1\n",
        "--- # comment\r\na: 1\r\n",
        "\:feff---\na: 1\n",
        "\:feff# comment\n---\na: 1\n",
        "# comment\r\n\r\n---\r\na: 1\r\n",
        "a: |\n  ---\n  ...\n  %x\n"
    },
    { <| "a" -> 1 |>, <| "a" -> 1 |>, <| "a" -> 1 |>, <| "a" -> 1 |>, <| "a" -> 1 |>, <| "a" -> 1 |>, <| "a" -> "---\n...\n%x\n" |> },
    SameTest -> Equal,
    TestID   -> "ImportYAMLString-SingleDocument"
]

(* Trailing whitespace is only removed for the unclosed-quote check, not from the imported value *)
VerificationTest[
    { Wolfram`AgentTools`Common`importYAMLString[ "a: \"ok\"\nb: 2\n\n" ], Wolfram`AgentTools`Common`importYAMLString[ "a: |\n  x\n" ] },
    { <| "a" -> "ok", "b" -> 2 |>, <| "a" -> "x\n" |> },
    SameTest -> Equal,
    TestID   -> "ImportYAMLString-TrailingWhitespace"
]

(* :!CodeAnalysis::EndBlock:: *)

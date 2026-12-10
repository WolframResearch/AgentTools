(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Package Header*)
BeginPackage[ "Wolfram`AgentTools`Tools`WolframLanguageEvaluator`" ];
Begin[ "`Private`" ];

Needs[ "Wolfram`AgentTools`"          ];
Needs[ "Wolfram`AgentTools`Common`"   ];
Needs[ "Wolfram`AgentTools`Graphics`" ];
Needs[ "Wolfram`AgentTools`Tools`"    ];

Needs[ "Wolfram`Chatbook`" -> "cb`" ];

System`HoldCompleteForm;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Config*)
$cloudImagePath        := CloudObject[ "AgentTools/Images", Permissions -> $cloudImagePermissions ];
$cloudImagePermissions := If[ $imageExportMethod === "CloudPublic", "Public", "Private" ];
$line                   = 1;
$outputSizeLimit        = 100000;

(* Chatbook version that introduced cb`$CloudSessionMX (see the Cloud Sessions section) *)
$cloudSessionMXChatbookVersion = "2.7.11";

(* Chatbook version that evaluates each top-level input separately and reports the next line number as the "Line"
   property (see the Line Numbers section) *)
$linePropertyChatbookVersion = "2.7.28";

(* Evaluator session state (plain load-time assignments, so they reset on every (re)load; see the Sessions section) *)
$currentSessionID = None;
$sessionStatus    = None;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Tool Option Configuration*)
$evaluatorMethod   := toolOptionValue[ "WolframLanguageEvaluator", "Method" ];
$imageExportMethod := toolOptionValue[ "WolframLanguageEvaluator", "ImageExportMethod" ];
$maxCharacterCount := toolOptionValue[ "WolframLanguageEvaluator", "MaxCharacterCount" ];
$maxSessionCount   := toolOptionValue[ "WolframLanguageEvaluator", "MaxSessionCount" ];
$maxSessionBytes   := toolOptionValue[ "WolframLanguageEvaluator", "MaxSessionBytes" ];
$maxSessionAge     := toolOptionValue[ "WolframLanguageEvaluator", "MaxSessionAge"   ];
$memoryConstraint  := toolOptionValue[ "WolframLanguageEvaluator", "MemoryConstraint" ];

$allowedReadPaths    := toolOptionValue[ "WolframLanguageEvaluator", "AllowedReadPaths"    ];
$allowedWritePaths   := toolOptionValue[ "WolframLanguageEvaluator", "AllowedWritePaths"   ];
$allowedExecutePaths := toolOptionValue[ "WolframLanguageEvaluator", "AllowedExecutePaths" ];

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Prompts*)
(* TODO: We need a way to make this description dynamic, e.g. when "Method" is "Session", it also has write access *)
$wolframLanguageEvaluatorToolDescription = "\
Evaluates Wolfram Language code in a live, persistent kernel session. \
Definitions, variables, and loaded packages survive across calls.

The user installed this MCP server deliberately \[LongDash] they want Wolfram Language used where it fits \
(computation, symbolic math, data lookups, plotting, etc.) to get results. \
When a request fits, evaluate code and return the result.

Read and write local files directly from code (e.g. with `Import`, `Export`).

Use `\[FreeformPrompt][\"query\"]` to parse natural language into Wolfram Language expressions \
(like ctrl+= in notebooks). Always use this for `Quantity`, `Entity`, `EntityClass`, etc. \
It composes freely: `ColorNegate[\[FreeformPrompt][\"picture of a cat\"]]`.

Examples:
```
\[FreeformPrompt][\"France population\"]  (* Entity property value *)
\[FreeformPrompt][\"123 terawatt hours\"] (* Quantity *)
```

The argument MUST be a string literal \[LongDash] it parses before evaluation, so runtime construction will not work.";

$markdownImageHint = "\
<system-reminder>The user does not see the images in the tool response. \
Use the markdown image in your response to show them.</system-reminder>";

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Tool Definition*)
(* Add to $defaultMCPTools Association (initialized in Kernel/Tools/Tools.wl) *)
$defaultMCPTools[ "WolframLanguageEvaluator" ] := LLMTool @ <|
    "Name"        -> "WolframLanguageEvaluator",
    "DisplayName" -> "Wolfram Language Evaluator",
    "Description" -> $wolframLanguageEvaluatorToolDescription,
    "Function"    -> evaluateWolframLanguage,
    "Options"     -> { },
    "Parameters"  -> {
        "code" -> <|
            "Interpreter" -> "String",
            "Help"        -> "The Wolfram Language code to evaluate.",
            "Required"    -> True
        |>,
        "timeConstraint" -> <|
            "Interpreter" -> "Integer",
            "Help"        -> "The time constraint for the evaluation. Uses the server's configured default if not specified.",
            "Required"    -> False
        |>,
        "session" -> <|
            "Interpreter" -> "String",
            "Help"        -> "An opaque session ID returned by a previous call to this tool. Pass it to continue that conversation's isolated session (its definitions, line numbers, and history). Omit it to start a new session; the response returns a new ID that you should reuse on subsequent calls in this conversation.",
            "Required"    -> False
        |>
    }
|>;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Default Tool Options*)
$defaultToolOptions[ "WolframLanguageEvaluator" ] = <|
    "Method"            -> Automatic,
    "ImageExportMethod" -> None,
    "TimeConstraint"    -> 60,
    "MemoryConstraint"  -> Automatic, (* Automatic: Chatbook's default; older Chatbook versions (< 2.7.36) ignore it *)
    "MaxCharacterCount" -> 10000,
    "MaxSessionCount"   -> 100,
    "MaxSessionBytes"   -> 1073741824, (* 1 GB *)
    "MaxSessionAge"     -> Quantity[ 1, "Months" ],
    (* Sandbox permissions for the "Local" method (Automatic: Chatbook's defaults; see sandboxPermissionOptions) *)
    "AllowedReadPaths"    -> Automatic,
    "AllowedWritePaths"   -> Automatic,
    "AllowedExecutePaths" -> Automatic
|>;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Definitions*)

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*evaluateWolframLanguage*)
evaluateWolframLanguage // beginDefinition;

evaluateWolframLanguage[ args: KeyValuePattern[ "code" -> code_ ] ] :=
    Module[ { timeConstraint, session },
        timeConstraint = Lookup[ args, "timeConstraint", Missing[ "timeConstraint" ] ];
        session        = Lookup[ args, "session", Missing[ "session" ] ];
        withSession[
            session,
            If[ TrueQ @ $clientSupportsUI && TrueQ @ $deployCloudNotebooks,
                evaluateWolframLanguageUI[ code, timeConstraint ],
                evaluateWolframLanguage[ code, timeConstraint ]
            ]
        ]
    ];

evaluateWolframLanguage[ code_String, _Missing ] :=
    evaluateWolframLanguage[ code, toolOptionValue[ "WolframLanguageEvaluator", "TimeConstraint" ] ];

evaluateWolframLanguage[ code_String, timeConstraint_Integer ] := Enclose[
    Module[ { string, exported },
        ConfirmMatch[ chatbookVersionCheck[ ], True, "ChatbookVersionCheck" ];
        string   = ConfirmBy[ evaluateWolframLanguage0[ code, timeConstraint ], StringQ, "Result" ];
        exported = ConfirmBy[ exportImages @ string, AssociationQ, "Exported" ];
        exported  (* Return the structured content *)
    ],
    throwInternalFailure
];

evaluateWolframLanguage // endDefinition;


evaluateWolframLanguage0 // beginDefinition;
evaluateWolframLanguage0[ code_String, timeConstraint_Integer ] := chatbookToolEvaluate[ code, "String", timeConstraint ];
evaluateWolframLanguage0 // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*chatbookToolEvaluate*)
(* Shared Chatbook call behind the plain and UI evaluation paths. The session's line counter is consumed
   here: it becomes the "Line" option, which gives the line number of the first input. Chatbook's own
   per-kernel cloud line counter is seeded with it too, because before Chatbook 2.7.28 the option never
   reaches the cloud evaluator kernel that produces the label (see Cloud Sessions). The counter is then
   advanced past every input the code contained (see Line Numbers).
   "PropagateMessages" -> True makes Chatbook versions before WolframResearch/Chatbook#1960 report only the messages
   that are printed (it also prints them in this kernel). Later versions do that without it and ignore the option, so
   it can be removed once $minimumChatbookVersion has that change. *)
chatbookToolEvaluate // beginDefinition;
(* :!CodeAnalysis::BeginBlock:: *)
(* :!CodeAnalysis::Disable::PrivateContextSymbol:: *)
chatbookToolEvaluate[ code_String, property_, timeConstraint_Integer ] :=
    With[ { line = $line++, lineQ = chatbookLinePropertyQ[ ] },
        Module[ { result },
            result = Block[ { Wolfram`Chatbook`Sandbox`Private`$cloudLineNumber = line },
                catchAlways @ cb`WolframLanguageToolEvaluate[
                    code,
                    If[ lineQ, addLineProperty @ property, property ],
                    "Line"                  -> line,
                    "AppendRetryNotice"     -> False,
                    "AppendURIInstructions" -> False,
                    "IncludeDefinitions"    -> False,
                    "MaxCharacterCount"     -> $maxCharacterCount,
                    "MemoryConstraint"      -> $memoryConstraint,
                    "Method"                -> getEvaluatorMethod[ ],
                    "PropagateMessages"     -> True,
                    "TimeConstraint"        -> timeConstraint,
                    Sequence @@ sandboxPermissionOptions[ ]
                ]
            ];
            $line = nextLineNumber[ result, line + 1 ];
            If[ lineQ, dropLineProperty[ result, property ], result ]
        ]
    ];
(* :!CodeAnalysis::EndBlock:: *)
chatbookToolEvaluate // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*getEvaluatorMethod*)
getEvaluatorMethod // beginDefinition;
getEvaluatorMethod[ ] := getEvaluatorMethod @ $evaluatorMethod;
getEvaluatorMethod[ Automatic ] := If[ $CloudEvaluation, "Cloud", "Session" ];
getEvaluatorMethod[ other_ ] := other;
getEvaluatorMethod // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*sandboxPermissionOptions*)
(* The file access permissions of the "Local" method's sandbox kernel (the other methods ignore them). Chatbook only
   applies them when it starts that kernel, which then keeps them for its lifetime. Since the kernel is usually started
   by session bookkeeping (localKernelEvaluate) before any user code runs, every call that can start it must pass
   them. *)
sandboxPermissionOptions // beginDefinition;

sandboxPermissionOptions[ ] := {
    "AllowedExecutePaths" -> $allowedExecutePaths,
    "AllowedReadPaths"    -> $allowedReadPaths,
    "AllowedWritePaths"   -> $allowedWritePaths
};

sandboxPermissionOptions // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Line Numbers*)
(* Like an interactive kernel session, Chatbook 2.7.28+ evaluates each top-level input of the code separately, and
   each one gets its own line number, so a call can use up several lines. Chatbook reports the line number for the
   next input as the "Line" property, which is where the session's line counter continues. That version also
   applies an explicit "Line" option in every evaluator kernel, and accepts "Line" -> None for evaluations that
   should neither use a line number nor record In/Out history (see localKernelEvaluate). Older versions evaluate
   the code as a single input, so the counter advances by one per call. *)

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*chatbookLinePropertyQ*)
(* Whether the loaded Chatbook supports the "Line" property. Only a positive answer is cached, for the same reason
   as in cloudSessionMXAvailableQ. *)
chatbookLinePropertyQ // beginDefinition;

chatbookLinePropertyQ[ ] :=
    With[ { available = chatbookLinePropertyQ @ Quiet @ PacletObject[ "Wolfram/Chatbook" ][ "Version" ] },
        If[ available, chatbookLinePropertyQ[ ] = True ];
        available
    ];

chatbookLinePropertyQ[ $linePropertyChatbookVersion ] := True;
chatbookLinePropertyQ[ version_String ] := TrueQ @ PacletNewerQ[ version, $linePropertyChatbookVersion ];
chatbookLinePropertyQ[ _ ] := False;

chatbookLinePropertyQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*addLineProperty*)
addLineProperty // beginDefinition;
addLineProperty[ property_String ] := { property, "Line" };
addLineProperty[ properties_List ] := Append[ properties, "Line" ];
addLineProperty // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*dropLineProperty*)
(* The originally requested property value(s) from a result that was given the added "Line" property. *)
dropLineProperty // beginDefinition;
dropLineProperty[ result_Association, property_String ] := Lookup[ result, property ];
dropLineProperty[ result_Association, properties_List ] := KeyTake[ result, properties ];
dropLineProperty[ failure_, _ ] := failure;
dropLineProperty // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*nextLineNumber*)
(* The line number reported by Chatbook for the next input. It's not available from older Chatbook versions or
   after a failed evaluation, so the given default is used instead. *)
nextLineNumber // beginDefinition;
nextLineNumber[ KeyValuePattern[ "Line" -> line_Integer? Positive ], _Integer ] := line;
nextLineNumber[ _, default_Integer ] := default;
nextLineNumber // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*exportImages*)
exportImages // beginDefinition;

exportImages[ str_String ] := Enclose[
    Module[ { parts, hasImages, contentItems },

        parts = ConfirmMatch[ cb`GetExpressionURIs @ str, { __ }, "Parts" ];

        hasImages = False;
        contentItems = Flatten @ Map[
            Function[ item,
                If[ StringQ @ item,
                    (* Text segment: create text content *)
                    { <| "type" -> "text", "text" -> item |> },
                    (* Graphics: create text content (with cloud URL) + image content (base64) *)
                    hasImages = True;
                    Module[ { cloudURL, imageContent },
                        cloudURL = ConfirmMatch[ exportImage @ item, _String|None, "CloudURL" ];  (* Returns "![Image](url)" *)
                        imageContent = graphicsToImageContent @ item;
                        Flatten @ {
                            If[ StringQ @ cloudURL, <| "type" -> "text", "text" -> cloudURL |>, Nothing ],
                            If[ AssociationQ @ imageContent, imageContent, Nothing ]
                        }
                    ]
                ]
            ],
            parts
        ];

        (* Append the image hint reminder if there were images *)
        If[ TrueQ @ hasImages && $imageExportMethod =!= None,
            AppendTo[ contentItems, <| "type" -> "text", "text" -> "\n\n" <> $markdownImageHint |> ]
        ];

        <| "Content" -> ConfirmMatch[ contentItems, { __Association }, "ContentItems" ] |>
    ],
    throwInternalFailure
];

exportImages // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*exportImage*)
exportImage // beginDefinition;

exportImage[ expr_ ] := exportImage[ expr, $imageExportMethod ];

exportImage[ expr_, "Local" ] := Enclose[
    Module[ { hash, file, png, lo, uri },
        hash = ConfirmBy[ Hash[ expr, Automatic, "HexString" ], StringQ, "Hash" ];
        file = ConfirmBy[ fileNameJoin[ $imagePath, StringTake[ hash, 3 ], hash <> ".png" ], fileQ, "File" ];
        png  = ConfirmBy[ Export[ file, expr, "PNG" ], FileExistsQ, "PNG" ];
        lo   = ConfirmMatch[ LocalObject @ png, HoldPattern @ LocalObject[ _String, ___ ], "LocalObject" ];
        uri  = ConfirmBy[ First @ lo, StringQ, "URI" ];
        "![Image]("<>uri<>")"
    ],
    throwInternalFailure
];

exportImage[ expr_, "Cloud"|"CloudPublic" ] := Enclose[
    Module[ { hash, root, file, png, uri },

        hash = ConfirmBy[ Hash[ expr, Automatic, "HexString" ], StringQ, "Hash" ];
        root = ConfirmMatch[ $cloudImagePath, CloudObject[ _String, ___ ], "Root" ];

        file = ConfirmMatch[
            FileNameJoin @ { root, StringTake[ hash, 3 ], hash <> ".png" },
            _CloudObject,
            "File"
        ];

        png = ConfirmBy[ Export[ file, expr, "PNG" ], FileExistsQ, "PNG" ];

        uri = First @ ConfirmMatch[
            CloudObject[ png, CloudObjectNameFormat -> "UUID" ],
            CloudObject[ _String, ___ ],
            "URI"
        ];

        "![Image]("<>uri<>")"
    ],
    throwInternalFailure
];

exportImage[ expr_, _ ] := None;

exportImage // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*UI-Enhanced Evaluation*)

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*evaluateWolframLanguageUI*)
evaluateWolframLanguageUI // beginDefinition;

evaluateWolframLanguageUI[ code_String, _Missing ] :=
    evaluateWolframLanguageUI[ code, toolOptionValue[ "WolframLanguageEvaluator", "TimeConstraint" ] ];

evaluateWolframLanguageUI[ code_String, timeConstraint_Integer ] := Enclose[
    Module[ { savedLine, result, uiResult },
        (* Same guard as the non-UI path: WolframLanguageToolEvaluate options like "PropagateMessages"
           require the minimum Chatbook version, and older versions silently ignore unknown options. *)
        ConfirmMatch[ chatbookVersionCheck[ ], True, "ChatbookVersionCheck" ];
        savedLine = $line;
        result = evaluateWolframLanguageForUI[ code, timeConstraint ];
        uiResult = Quiet @ UsingFrontEnd @ makeEvaluatorUIResult[ code, result, savedLine ];
        If[ MatchQ[ uiResult, KeyValuePattern[ "Content" -> { __Association } ] ],
            uiResult,
            (* UI result creation failed; reuse already-computed string to avoid re-evaluation *)
            If[ StringQ @ result[ "String" ],
                exportImages @ result[ "String" ],
                (* String result not available; re-evaluate as last resort *)
                $line = savedLine;
                evaluateWolframLanguage[ code, timeConstraint ]
            ]
        ]
    ],
    throwInternalFailure
];

evaluateWolframLanguageUI // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*evaluateWolframLanguageForUI*)
evaluateWolframLanguageForUI // beginDefinition;
evaluateWolframLanguageForUI[ code_String, timeConstraint_Integer ] :=
    chatbookToolEvaluate[ code, { "String", "Result" }, timeConstraint ];
evaluateWolframLanguageForUI // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*makeEvaluatorUIResult*)
makeEvaluatorUIResult // beginDefinition;

(* line is the line number of the first input in the code *)
makeEvaluatorUIResult[
    code0_String,
    KeyValuePattern[ { "Result" -> heldResult_, "String" -> stringResult_String } ],
    line_Integer
] := Enclose[
    Catch @ Module[ { code, textContent, outLabel, inLabel, inputCell, outputCell, nb, deployed },

        code = StringTrim @ code0;

        textContent = ConfirmMatch[
            toContentList @ exportImages @ stringResult,
            { __Association },
            "TextContent"
        ];

        (* The input cell holds all of the code, which can contain several inputs, so like a notebook input cell
           it's labeled with the line number of the first one. The output cell gets the label of the last output: *)
        inLabel  = "In[" <> ToString @ line <> "]:=";
        outLabel = Last[
            StringCases[ stringResult, "Out[" ~~ DigitCharacter.. ~~ "]=" ],
            "Out[" <> ToString @ line <> "]="
        ];

        (* Create cells *)
        inputCell = Cell[
            BoxData @ makeFancyCharacters @ cb`StringToBoxes[ code, "WL" ],
            "Input",
            CellLabel            -> inLabel,
            LanguageCategory     -> "Input",
            ShowAutoStyles       -> True,
            ShowStringCharacters -> True,
            ShowSyntaxStyles     -> True
        ];

        outputCell = Cell[
            BoxData[ toOutputBoxes @ heldResult ],
            "Output",
            CellLabel -> outLabel,
            FontColor -> Black
        ];

        nb = Notebook[
            { Cell @ CellGroupData[ { inputCell, outputCell }, Open ] },
            CellLabelAutoDelete    -> False,
            ScreenStyleEnvironment -> "Elegant",
            StyleHints             -> <| "CodeFont" -> "Source Sans Pro" |>
        ];

        deployed = ConfirmMatch[
            deployCloudNotebookForMCPApp[ nb, { code, heldResult } ],
            _String|$Failed,
            "Deployed"
        ];

        (* Build the UI result: notebookUrl in _meta (the UI-only channel), plus a <result uuid="...">
           wrapper around the content as a fallback for hosts that drop _meta (ext-apps#696). See
           makeNotebookUIResult. Returns $Failed if deployment failed. *)
        makeNotebookUIResult[ textContent, deployed ]
    ],
    throwInternalFailure
];

makeEvaluatorUIResult // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*toOutputBoxes*)
toOutputBoxes // beginDefinition;

toOutputBoxes[ (HoldForm|HoldCompleteForm)[ expr_ ] ] :=
    Block[ { $OutputSizeLimit = $outputSizeLimit },
        delayedDisplay @ cb`CachedBoxes @ OutputSizeLimit`PrePrint @ expr
    ];

toOutputBoxes[ fail_Failure ] :=
    ToBoxes @ fail;

toOutputBoxes // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*toContentList*)
toContentList // beginDefinition;
toContentList[ KeyValuePattern[ "Content" -> items_List ] ] := items;
toContentList[ items_List ] := items;
toContentList[ str_String ] := { <| "type" -> "text", "text" -> str |> };
toContentList // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*makeFancyCharacters*)
makeFancyCharacters // beginDefinition;
makeFancyCharacters[ boxes_ ] := boxes /. $fancyCharRules;
makeFancyCharacters // endDefinition;

$fancyCharRules := $fancyCharRules = Dispatch @ {
    (* Extracted from CurrentValue[{StyleHints, "OperatorRenderings"}] *)
    "|->" -> "\[Function]",
    "->" -> "\[Rule]",
    ":>" -> "\[RuleDelayed]",
    "<=" -> "\[LessEqual]",
    ">=" -> "\[GreaterEqual]",
    "!=" -> "\[NotEqual]",
    "==" -> "\[Equal]",
    "<->" -> "\[TwoWayRule]",
    "[[" -> "\[LeftDoubleBracket]",
    "]]" -> "\[RightDoubleBracket]",
    "<|" -> "\[LeftAssociation]",
    "|>" -> "\[RightAssociation]",
    "**" -> "\:29bb",
    RowBox @ { expr_, "[", RowBox @ { "[", part__, "]" }, "]" } :>
        RowBox @ { expr, "\[LeftDoubleBracket]", part, "\[RightDoubleBracket]" }
};

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Utilities*)

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*useEvaluatorKernel*)
useEvaluatorKernel // beginDefinition;
useEvaluatorKernel // Attributes = { HoldAllComplete };

(* Used for evaluations that need to be run in the same kernel as the evaluator tool (e.g. symbol definitions) *)
useEvaluatorKernel[ eval_ ] :=
    If[ getEvaluatorMethod[ ] === "Local",
        evaluateInLocalKernel @ eval,
        eval
    ];

useEvaluatorKernel // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*evaluateInLocalKernel*)

(* :!CodeAnalysis::BeginBlock:: *)
(* :!CodeAnalysis::Disable::SuspiciousSessionSymbol:: *)

evaluateInLocalKernel // beginDefinition;
evaluateInLocalKernel // Attributes = { HoldAllComplete };

evaluateInLocalKernel[ eval_ ] := Enclose[
    Module[ { heldResult, result },
        ConfirmMatch[ initializePacletInLocalKernel[ ], Null, "InitializePacletInLocalKernel" ];

        heldResult = localKernelEvaluate @ Block[ { $catching = True },
            (* Since this is in another kernel, thrown errors won't propagate back to the top-level,
                so we need to catch and identify them here to send them to the top if needed. *)
            Catch[ eval, _, caughtWrapper ]
        ];

        result = Replace[
            heldResult,
            {
                (* Throw failures to the top-level *)
                (HoldForm|HoldCompleteForm)[ caughtWrapper[ failure_Failure, $catchTopTag ] ] :> throwFailure @ failure,
                (* Otherwise, release the hold *)
                (HoldForm|HoldCompleteForm)[ r_ ] :> r
            }
        ];

        result
    ],
    throwInternalFailure
];

evaluateInLocalKernel // endDefinition;

caughtWrapper // Attributes = { HoldAllComplete };

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*initializePacletInLocalKernel*)
initializePacletInLocalKernel // beginDefinition;

initializePacletInLocalKernel[ ] := Enclose[
    Module[ { pacletDir, result },
        pacletDir = ConfirmMatch[ $thisPaclet[ "Location" ], _? DirectoryQ, "PacletDir" ];

        result = With[ { dir = pacletDir },
            localKernelEvaluate[
                PacletDirectoryLoad @ dir;
                Block[ { $ContextPath }, Get[ "Wolfram`AgentTools`" ] ]
            ]
        ];

        initializePacletInLocalKernel[ ] = ConfirmMatch[ ReleaseHold @ result, Null, "Result" ]
    ],
    throwInternalFailure
];

initializePacletInLocalKernel // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*localKernelEvaluate*)
(* Evaluates bookkeeping code in the "Local" eval kernel, which is not part of a tool evaluation, so it must not use
   up a line number. Chatbook 2.7.28+ evaluates it without one, which also keeps it out of the In/Out history (see
   Line Numbers). Older versions evaluate it as the next input, so the line number is rolled back afterward. *)
localKernelEvaluate // beginDefinition;
localKernelEvaluate // Attributes = { HoldAllComplete };

localKernelEvaluate[ eval_ ] /; chatbookLinePropertyQ[ ] :=
    cb`WolframLanguageToolEvaluate[
        HoldComplete @ eval,
        "Result",
        "IncludeDefinitions" -> False,
        "Line"               -> None,
        "Method"             -> "Local",
        Sequence @@ sandboxPermissionOptions[ ]
    ];

localKernelEvaluate[ eval_ ] :=
    cb`WolframLanguageToolEvaluate[
        HoldComplete @ WithCleanup[ eval, $Line-- ],
        "Result",
        "IncludeDefinitions" -> False,
        "Method"             -> "Local",
        Sequence @@ sandboxPermissionOptions[ ]
    ];

localKernelEvaluate // endDefinition;

(* :!CodeAnalysis::EndBlock:: *)

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Sessions*)
(* Each conversation gets an isolated, resumable evaluation session, keyed by an opaque ID supplied by
   the AI via the "session" parameter. Isolation comes from a per-session $Context: the session functions
   run via useEvaluatorKernel and point the controlling kernel's $Context at "Sessions`<id>`", so the
   user's code parses into that context (and, under the "Local" method, the resulting fully qualified
   symbols then evaluate in that context inside the eval subkernel). State is persisted to disk so sessions
   survive server restarts.

   Line numbering is owned by the file-scoped $line: the authoritative per-session counter, persisted in
   the session payload and passed as the "Line" option, which numbers the first input of each call (see
   Line Numbers). Under the in-process "Session" method that option drives the In/Out label directly.
   Under "Local" the user's code runs in a persistent subkernel whose own $Line produces the label.
   Chatbook 2.7.28+ applies the option there as well; with older versions it does not reach that kernel,
   so syncEvalKernelLine pushes $line into the subkernel's $Line at each session boundary, after which the
   two advance in lockstep.

   Under the "Cloud" method the user's code runs in a fresh, non-persistent cloud kernel on every call, so a
   session's definitions travel in Chatbook's session byte array instead of living in any kernel, and the
   session parses into Global` rather than an isolating context; see the Cloud Sessions subsection. *)

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Session ID Generation*)
$sessionIDLetters    := $sessionIDLetters    = Join[ CharacterRange[ "a", "z" ], CharacterRange[ "A", "Z" ] ];
$sessionIDCharacters := $sessionIDCharacters = Join[ $sessionIDLetters, CharacterRange[ "0", "9" ] ];

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*createSessionID*)
createSessionID // beginDefinition;
(* First character is a letter so the ID is a valid context component; 8 chars total. *)
createSessionID[ ] := StringJoin[ RandomChoice[ $sessionIDLetters ], RandomChoice[ $sessionIDCharacters, 7 ] ];
createSessionID // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*validSessionIDQ*)
(* Guards "Sessions`" <> id <> "`" against backtick / space / path injection: must start with a letter,
   contain only word characters, and be of bounded length. *)
validSessionIDQ // beginDefinition;
validSessionIDQ[ id_String ] := StringLength @ id <= 64 && StringMatchQ[ id, LetterCharacter ~~ WordCharacter... ];
validSessionIDQ[ _ ] := False;
validSessionIDQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Session Paths*)

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*sessionsPath*)
sessionsPath // beginDefinition;
sessionsPath[ ] := fileNameJoin @ { $rootPath, "Sessions" };
sessionsPath // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*sessionFile*)
sessionFile // beginDefinition;
sessionFile[ id_String ] := fileNameJoin @ { sessionsPath[ ], id <> ".mx" };
sessionFile // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Cloud Sessions*)
(* Under the "Cloud" method (the default when the server itself runs in the Wolfram Cloud) every evaluation
   runs in a fresh cloud evaluator kernel that is discarded afterward, so no kernel holds a session's state
   between calls. Chatbook 2.7.11+ bridges this with a session byte array: after each cloud evaluation it
   stores the evaluator kernel's Global` definitions as an MX byte array in cb`$CloudSessionMX, and before
   each one it loads whatever cb`$CloudSessionMX holds into the evaluator kernel. A cloud session therefore
   keeps its definitions in that byte array, persisted as the "SessionMX" entry of its saved $sessionInfo and
   pushed back into cb`$CloudSessionMX whenever the session is started, continued, or resumed (withSession
   scopes the symbol to a single call so nothing leaks between sessions or outlives the call).

   Two things differ from the in-kernel methods:
   - Session code is parsed into Global` instead of Sessions`<id>`, because the cloud evaluator saves Global`
     definitions only. Isolation between sessions is inherent: the evaluator kernel starts empty and loads
     only that session's byte array.
   - Only definitions persist. In/Out history, loaded packages, and any other kernel state are gone after
     every call, which sessionInfoStatusText tells the AI on each call. Without a new enough Chatbook nothing
     persists at all, and the status text says so instead. *)

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*cloudSessionQ*)
cloudSessionQ // beginDefinition;
cloudSessionQ[ ] := getEvaluatorMethod[ ] === "Cloud";
cloudSessionQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*cloudSessionMXAvailableQ*)
(* Whether the loaded Chatbook supports cb`$CloudSessionMX. Only a positive answer is cached: session setup
   runs before chatbookVersionCheck gets a chance to install and load an up-to-date Chatbook, and a negative
   answer must not outlive that upgrade. *)
cloudSessionMXAvailableQ // beginDefinition;

cloudSessionMXAvailableQ[ ] :=
    With[ { available = cloudSessionMXAvailableQ @ Quiet @ PacletObject[ "Wolfram/Chatbook" ][ "Version" ] },
        If[ available, cloudSessionMXAvailableQ[ ] = True ];
        available
    ];

cloudSessionMXAvailableQ[ $cloudSessionMXChatbookVersion ] := True;
cloudSessionMXAvailableQ[ version_String ] := TrueQ @ PacletNewerQ[ version, $cloudSessionMXChatbookVersion ];
cloudSessionMXAvailableQ[ _ ] := False;

cloudSessionMXAvailableQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*setCloudSessionMX*)
(* Give the cloud evaluator the session's saved definitions (None: start from an empty kernel). No-op unless
   this is a cloud session and Chatbook is new enough to honor the symbol. *)
setCloudSessionMX // beginDefinition;

setCloudSessionMX[ mx_ ] /; cloudSessionQ[ ] && cloudSessionMXAvailableQ[ ] :=
    cb`$CloudSessionMX = Replace[ mx, Except[ _ByteArray ] -> None ];

setCloudSessionMX[ _ ] := Null;

setCloudSessionMX // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*getCloudSessionMX*)
(* The session's definitions as left by the last cloud evaluation, or None when there are none to keep. *)
getCloudSessionMX // beginDefinition;
getCloudSessionMX[ ] := getCloudSessionMX[ cloudSessionQ[ ] && cloudSessionMXAvailableQ[ ] ];
getCloudSessionMX[ True ] := Replace[ cb`$CloudSessionMX, Except[ _ByteArray ] -> None ];
getCloudSessionMX[ False ] := None;
getCloudSessionMX // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*sessionContext*)
(* The context session code is parsed into: an isolating per-session context under the in-kernel methods,
   Global` for a cloud session (see above). *)
$cloudSessionContext = "Global`";

sessionContext // beginDefinition;
sessionContext[ _String ] /; cloudSessionQ[ ] := $cloudSessionContext;
sessionContext[ id_String ] := "Sessions`" <> id <> "`";
sessionContext // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*applySessionContext*)
applySessionContext // beginDefinition;
(* :!CodeAnalysis::BeginBlock:: *)
(* :!CodeAnalysis::Disable::SuspiciousSessionSymbol:: *)
applySessionContext[ ctx_String ] := (
    $Context        = ctx;
    $ContextPath    = { ctx, "System`" };
    $ContextAliases = <| |>;
);
(* :!CodeAnalysis::EndBlock:: *)
applySessionContext // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*restoreCloudSessionState*)
(* Re-establish a cloud session's kernel-side state from its saved info when continuing or resuming it. Any
   context changes made by the session's own evaluations happened in a discarded evaluator kernel, so a
   cloud session always parses into Global`, whatever its info recorded (e.g. a file written under another
   "Method"). No-op for the in-kernel methods. *)
restoreCloudSessionState // beginDefinition;

restoreCloudSessionState[ info_Association ] /; cloudSessionQ[ ] := (
    applySessionContext @ $cloudSessionContext;
    setCloudSessionMX @ Lookup[ info, "SessionMX", None ];
);

restoreCloudSessionState[ _ ] := Null;

restoreCloudSessionState // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Starting, Saving, and Resuming Sessions*)
(* The *InKernel companions set up the eval-kernel-side session state ($Context, In/Out history, $Line)
   via useEvaluatorKernel and return the line seed; the outer functions update the MCP-side
   $currentSessionID and the file-scoped $line. Under in-process methods parsing, evaluation, and session
   state all live in this kernel. Under the "Local" method useEvaluatorKernel runs these in the persistent
   eval subkernel alongside the user's evaluations, whose $Line is set by the "Line" option (or, before
   Chatbook 2.7.28, seeded separately via syncEvalKernelLine). (Note: under "Local", Chatbook versions
   before 2.7.28 parse code strings in the controlling kernel, so parse-time binding of unqualified new
   symbols does not see the eval kernel's session contexts \[LongDash] a known limitation of that method.) *)

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*startSession*)
startSession // beginDefinition;

startSession[ id_String ] := Enclose[
    Module[ { line },
        line = ConfirmMatch[ useEvaluatorKernel @ startSessionInKernel @ id, _Integer, "Seed" ];
        $currentSessionID = id;
        $line             = line;
        id
    ],
    throwInternalFailure
];

startSession // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*startSessionInKernel*)
startSessionInKernel // beginDefinition;
(* :!CodeAnalysis::BeginBlock:: *)
(* :!CodeAnalysis::Disable::SuspiciousSessionSymbol:: *)
startSessionInKernel[ id_String ] := (
    applySessionContext @ sessionContext @ id;
    setCloudSessionMX @ None; (* a new cloud session starts from an empty evaluator kernel *)
    Unprotect[ In, InString, Out, MessageList ];
    DownValues[ In ]          = { };
    DownValues[ InString ]    = { };
    DownValues[ Out ]         = { };
    DownValues[ MessageList ] = { };
    Protect[ In, InString, Out, MessageList ];
    (* Seed $sessionInfo so a continuing call can restore this session's context state even if no
       save has succeeded yet; every successful save overwrites it (see saveSessionInKernel). *)
    $sessionInfo = <|
        "SessionID"       -> id,
        "KernelSessionID" -> $kernelSessionID,
        "$Context"        -> $Context,
        "$ContextPath"    -> $ContextPath,
        "$ContextAliases" -> $ContextAliases
    |>;
    $Line = 1; (* seed 1 -> first label Out[1]=, matching the original $line origin *)
    $Line
);
(* :!CodeAnalysis::EndBlock:: *)
startSessionInKernel // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*enterSessionContext*)
(* Re-point the eval kernel at an already-live session (used when continuing the current session).
   Unlike startSession it does NOT reset In/Out/$Line: the continuing session's history and the
   file-scoped $line counter persist between calls. $Context/$ContextPath/$ContextAliases are restored
   from the state captured by the last save ($sessionInfo) rather than reset to defaults, so context
   changes made by the session's own evaluations (e.g. Get prepending a package context to the path)
   survive across calls. A cloud session additionally gets its definitions byte array back from the same
   state (see Cloud Sessions). Returns $Failed without throwing when the kernel-side state is missing or
   belongs to a different session (e.g. the eval kernel restarted between calls); the caller then falls
   back to resuming from the session file. *)
enterSessionContext // beginDefinition;

enterSessionContext[ id_String ] := Enclose[
    Replace[
        ConfirmMatch[ useEvaluatorKernel @ enterSessionContextInKernel @ id, Null | $Failed, "Entered" ],
        Null :> id
    ],
    throwInternalFailure
];

enterSessionContext // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*enterSessionContextInKernel*)
enterSessionContextInKernel // beginDefinition;

enterSessionContextInKernel[ id_String ] :=
    With[ { info = $sessionInfo },
        If[ AssociationQ @ info && info[ "SessionID" ] === id,
            $Context        = info[ "$Context" ];
            $ContextPath    = info[ "$ContextPath" ];
            $ContextAliases = info[ "$ContextAliases" ];
            restoreCloudSessionState @ info;
            Null,
            $Failed
        ]
    ];

enterSessionContextInKernel // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*syncEvalKernelLine*)
(* Push the session's line counter into the eval kernel's $Line. Only needed for the "Local" method with
   Chatbook versions before 2.7.28: there the user's code runs in a persistent subkernel whose own $Line
   produces the In/Out label, and the "Line" option does not reach it. (For in-process methods the "Line"
   option drives the label directly, and newer Chatbook versions apply it in the subkernel too, so this is
   a no-op.) Routed through evaluateInLocalKernel so it targets the subkernel; its $Line-- rollback
   cancels the main-loop increment, leaving $Line set to exactly the next user line. Called at session
   boundaries (see withSession); within a session the subkernel's $Line then advances in lockstep with
   $line. *)
syncEvalKernelLine // beginDefinition;
(* :!CodeAnalysis::BeginBlock:: *)
(* :!CodeAnalysis::Disable::SuspiciousSessionSymbol:: *)
syncEvalKernelLine[ line_Integer ] /; getEvaluatorMethod[ ] === "Local" && ! chatbookLinePropertyQ[ ] :=
    With[ { n = line }, evaluateInLocalKernel[ $Line = n ] ];
(* :!CodeAnalysis::EndBlock:: *)
syncEvalKernelLine[ _Integer ] := Null;
syncEvalKernelLine // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*syncEvalKernelLineSafe*)
(* Line bookkeeping must never abort the user's evaluation result (mirrors startSessionSafe et al.). *)
syncEvalKernelLineSafe // beginDefinition;
syncEvalKernelLineSafe[ line_Integer ] := Quiet @ catchAlways @ syncEvalKernelLine @ line;
syncEvalKernelLineSafe[ _ ] := Null;
syncEvalKernelLineSafe // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*$kernelSessionID*)
(* Identifies the kernel process on each side of the save/resume round-trip: a session file whose saved
   KernelSessionID differs from the resuming kernel's was written by a kernel process that is gone, so
   non-session kernel state (loaded packages, etc.) is gone with it and sessionInfoText warns about it.
   Delayed on purpose: a plain assignment would bake the build kernel's $SessionID into the MX file. *)
$kernelSessionID := $SessionID;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*saveSession*)
saveSession // beginDefinition;

saveSession[ id_String ] := Enclose[
    Module[ { dir, file, saved },
        dir  = ConfirmBy[ ensureDirectory @ sessionsPath[ ], directoryQ, "Directory" ];
        file = ConfirmBy[ sessionFile @ id, fileQ, "File" ];
        saved = ConfirmMatch[
            (* With injects the evaluated path and line so the held call ships fully literal: under
               the "Local" method the eval subkernel cannot resolve this kernel's Module variables
               (a non-literal call would bounce back unevaluated and run here instead of in the eval
               kernel, saving the wrong kernel's state), and its copy of the file-scoped $line is
               meaningless, so the authoritative counter must be passed in. Same idiom as
               syncEvalKernelLine. *)
            With[ { path = First @ file, line = $line },
                useEvaluatorKernel @ saveSessionInKernel[ id, path, line ]
            ],
            True | _Association,
            "Saved"
        ];
        (* The eval kernel returned its session info instead of writing the file itself, either because
           it could not (e.g. the "Local" sandbox kernel blocks file writes) or because this is a cloud
           session, whose definitions travel inside that info (see Cloud Sessions): persist it from this
           kernel. Such a file carries no session-context definitions, only the state needed to resume,
           which is all the eval kernel could capture anyway. *)
        If[ AssociationQ @ saved,
            ConfirmMatch[ writeSessionInfoFile[ First @ file, saved ], True, "SavedFallback" ]
        ];
        cleanupSessions[ ]; (* cleanup-after-write, mirrors Common.wl failure-log handling *)
        file
    ],
    throwInternalFailure
];

saveSession // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*saveSessionInKernel*)
saveSessionInKernel // beginDefinition;
(* :!CodeAnalysis::BeginBlock:: *)
(* :!CodeAnalysis::Disable::SuspiciousSessionSymbol:: *)
saveSessionInKernel[ id_String, path_String, line_Integer ] := (
    $sessionInfo = makeSessionInfo[ id, line ];
    If[ cloudSessionQ[ ],
        (* A cloud session has no session context to dump (its definitions travel in the "SessionMX" entry
           of the info), so its file holds only the info: hand it back for saveSession to write. *)
        $sessionInfo,
        dumpSessionContext @ path
    ]
);
(* :!CodeAnalysis::EndBlock:: *)
saveSessionInKernel // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*makeSessionInfo*)
makeSessionInfo // beginDefinition;
(* :!CodeAnalysis::BeginBlock:: *)
(* :!CodeAnalysis::Disable::SuspiciousSessionSymbol:: *)
makeSessionInfo[ id_String, line_Integer ] := <|
    "SessionID"       -> id, (* lets a continuing call verify $sessionInfo is its own; see enterSessionContextInKernel *)
    "KernelSessionID" -> $kernelSessionID, (* identifies the saving kernel process; see resumeSessionInKernel *)
    "$Context"        -> $Context,
    "$ContextPath"    -> $ContextPath,
    "$ContextAliases" -> $ContextAliases,
    "$Line"           -> $Line, (* eval kernel's $Line, kept for reference / back-compat *)
    "$line"           -> line,  (* authoritative per-session counter that drives resume (injected by saveSession) *)
    "In"              -> DownValues[ In ],
    "InString"        -> DownValues[ InString ],
    "Out"             -> DownValues[ Out ],
    "MessageList"     -> DownValues[ MessageList ],
    (* A cloud session's definitions live in Chatbook's session byte array rather than in any kernel (see Cloud Sessions) *)
    If[ cloudSessionQ[ ], "SessionMX" -> getCloudSessionMX[ ], Nothing ]
|>;
(* :!CodeAnalysis::EndBlock:: *)
makeSessionInfo // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*dumpSessionContext*)
(* DumpSave the session $Context (all user symbols) plus the held $sessionInfo symbol to path. Returns True
   on success, or the session info when the write failed so saveSession can persist that from the
   controlling kernel. *)
dumpSessionContext // beginDefinition;
(* :!CodeAnalysis::BeginBlock:: *)
(* :!CodeAnalysis::Disable::SuspiciousSessionSymbol:: *)
dumpSessionContext[ path_String ] :=
    Module[ { tmp, written },
        tmp = path <> "." <> CreateUUID[ ] <> ".tmp"; (* unique per attempt, so its existence proves THIS write happened *)
        (* DumpSave the session $Context (all user symbols) plus the held $sessionInfo symbol; the With
           injects the evaluated context string while DumpSave's HoldRest keeps $sessionInfo a symbol.
           Writes can fail in this kernel (e.g. the "Local" sandbox kernel blocks file writes) and can
           do so silently, so verify that the fresh temp file materialized rather than trusting the
           destination (which a previous successful write may have left behind). *)
        written = Quiet @ Check[
            With[ { ctx = $Context },
                DumpSave[ tmp, { ctx, $sessionInfo }, "SymbolAttributes" -> False ]
            ];
            FileExistsQ @ tmp && (
                RenameFile[ tmp, path, OverwriteTarget -> True ]; (* atomic-ish: never leave a half-written .mx *)
                FileExistsQ @ path
            ),
            False
        ];
        If[ TrueQ @ written,
            True,
            (* Hand the state back so saveSession can persist it from the controlling kernel. *)
            Quiet @ DeleteFile @ tmp; (* don't accumulate orphans when DumpSave wrote but the rename failed *)
            $sessionInfo
        ]
    ];
(* :!CodeAnalysis::EndBlock:: *)
dumpSessionContext // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*writeSessionInfoFile*)
(* Writer for info-only session files (no session-context definitions): used when the eval kernel cannot
   write files itself, and for cloud sessions, whose definitions travel inside the info (see Cloud
   Sessions). Persists the session info as the same DumpSave format resumeSessionInKernel reads (the Block
   gives the held $sessionInfo symbol the eval kernel's value for the duration of the write). *)
writeSessionInfoFile // beginDefinition;

writeSessionInfoFile[ path_String, info_Association ] :=
    Module[ { tmp, written },
        tmp = path <> "." <> CreateUUID[ ] <> ".tmp";
        (* Same write discipline as saveSessionInKernel: verify the fresh temp file materialized
           rather than trusting the destination, which a previous successful save may have left
           behind (FileExistsQ @ path alone would report that stale file as success). *)
        written = Quiet @ Check[
            Block[ { $sessionInfo = info },
                DumpSave[ tmp, $sessionInfo, "SymbolAttributes" -> False ]
            ];
            FileExistsQ @ tmp && (
                RenameFile[ tmp, path, OverwriteTarget -> True ];
                FileExistsQ @ path
            ),
            False
        ];
        If[ TrueQ @ written,
            True,
            Quiet @ DeleteFile @ tmp; (* cleanupSessions only prunes *.mx, so orphaned temps would accumulate *)
            False
        ]
    ];

writeSessionInfoFile // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*resumeSession*)
resumeSession // beginDefinition;

resumeSession[ id_String ] := Enclose[
    Module[ { file, res },
        file = ConfirmBy[ sessionFile @ id, fileQ, "File" ];
        res  = If[ FileExistsQ @ First @ file,
                   (* Inject the literal path for the same reason as in saveSession. *)
                   With[ { path = First @ file }, useEvaluatorKernel @ resumeSessionInKernel @ path ],
                   $Failed
               ];
        Replace[
            res,
            {
                { seed_Integer, sameKernel: True|False } :> (
                    (* A resume under a new kernel process restored the session's own definitions and
                       history, but any other kernel state (loaded packages, etc.) died with the old
                       process; record that so sessionInfoText can warn about it. *)
                    If[ ! sameKernel, $sessionStatus = "resumedNewKernel" ];
                    $currentSessionID = id;
                    $line = seed;
                    id
                ),
                (* Missing or corrupt session file: signal the caller to start fresh (no bug report). *)
                _ :> $Failed
            }
        ]
    ],
    throwInternalFailure
];

resumeSession // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*resumeSessionInKernel*)
resumeSessionInKernel // beginDefinition;
(* :!CodeAnalysis::BeginBlock:: *)
(* :!CodeAnalysis::Disable::SuspiciousSessionSymbol:: *)
resumeSessionInKernel[ path_String ] :=
    Module[ { info, line },
        $sessionInfo = $Failed; (* clear stale so a failed Get is detectable *)
        Quiet @ Get @ path;
        info = $sessionInfo;
        If[ AssociationQ @ info,
            (* "$line" is the authoritative per-session counter; fall back to the kernel "$Line" for
               sessions written before it was persisted. *)
            line            = Replace[ info[ "$line" ], Except[ _Integer ] :> info[ "$Line" ] ];
            $Context        = info[ "$Context" ];
            $ContextPath    = info[ "$ContextPath" ];
            $ContextAliases = info[ "$ContextAliases" ];
            $Line           = line;
            Unprotect[ In, InString, Out, MessageList ];
            DownValues[ In ]          = info[ "In" ];
            DownValues[ InString ]    = info[ "InString" ];
            DownValues[ Out ]         = info[ "Out" ];
            DownValues[ MessageList ] = info[ "MessageList" ];
            Protect[ In, InString, Out, MessageList ];
            restoreCloudSessionState @ info;
            (* The second element reports whether the file was saved by this same kernel process;
               files saved before KernelSessionID existed conservatively count as a different kernel. *)
            { line, info[ "KernelSessionID" ] === $kernelSessionID },
            (* else: malformed payload *)
            $Failed
        ]
    ];
(* :!CodeAnalysis::EndBlock:: *)
resumeSessionInKernel // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Session Cleanup*)

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*cleanupSessions*)
(* Prune oldest-first by age, then count, then total byte budget. The current session's file is always
   retained, so it is excluded from the candidate set (and from the limits). *)
cleanupSessions // beginDefinition;

cleanupSessions[ ] := cleanupSessions[ $maxSessionCount, $maxSessionBytes, $maxSessionAge ];

cleanupSessions[ maxCount_, maxBytes_, maxAge_ ] :=
    Catch @ Module[ { dir, all, files, dated, cutoff, old, keep, byCount, bySize, toDelete },
        dir = First @ sessionsPath[ ];
        If[ ! DirectoryQ @ dir, Throw @ Null ];
        all = FileNames[ "*.mx", dir ];
        files = If[ StringQ @ $currentSessionID,
                    DeleteCases[ all, f_ /; FileBaseName @ f === $currentSessionID ],
                    all
                ];
        If[ files === { }, Throw @ Null ];
        dated   = SortBy[ files, FileDate[ #, "Modification" ] & ]; (* oldest first *)
        cutoff  = toAgeCutoff @ maxAge;
        old     = If[ cutoff === None, { }, Select[ dated, FileDate[ #, "Modification" ] < cutoff & ] ];
        keep    = DeleteCases[ dated, Alternatives @@ old ];
        byCount = If[ IntegerQ @ maxCount && Length @ keep > maxCount, Take[ keep, Length @ keep - maxCount ], { } ];
        keep    = Drop[ keep, Length @ byCount ];
        bySize  = sessionsOverByteBudget[ keep, maxBytes ];
        toDelete = Union[ old, byCount, bySize ];
        If[ toDelete =!= { }, Quiet[ DeleteFile /@ toDelete ] ];
    ];

cleanupSessions // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*toAgeCutoff*)
toAgeCutoff // beginDefinition;
toAgeCutoff[ q_Quantity ]      := Now - q;
toAgeCutoff[ s_String ]        := With[ { q = Quiet @ Quantity @ s }, If[ QuantityQ @ q, Now - q, None ] ];
toAgeCutoff[ n_? NumericQ ]    := Now - Quantity[ n, "Seconds" ];
toAgeCutoff[ None | Infinity ] := None;
toAgeCutoff[ _ ]               := None;
toAgeCutoff // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*sessionsOverByteBudget*)
sessionsOverByteBudget // beginDefinition;

sessionsOverByteBudget[ _List, max_ ] /; ! IntegerQ @ max := { };
sessionsOverByteBudget[ files_List, max_Integer ] :=
    Module[ { sizes, acc, drop },
        sizes = AssociationMap[ FileByteCount, files ]; (* oldest-first order preserved *)
        acc   = Total @ Values @ sizes;
        drop  = { };
        If[ acc <= max, Return[ { }, Module ] ];
        Do[
            If[ acc <= max, Break[ ] ];
            AppendTo[ drop, f ];
            acc -= sizes[ f ],
            { f, files }
        ];
        drop
    ];

sessionsOverByteBudget // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Session Orchestration*)
(* The single place that compares the incoming session to $currentSessionID. withSession scopes
   $Context/$ContextPath to the evaluation (Internal`InheritedBlock), so each call must (re-)point the
   eval kernel at the session context: a continuing session restores its context state from the last
   save's $sessionInfo (its definitions and In/Out/$Line history persist in the kernel between calls),
   falling back to a disk resume if the kernel-side state is gone; a different existing session is
   resumed from disk; an unknown ID starts a fresh session reusing that ID. The outgoing session is not
   saved here on a switch because every call already saves its session at the end (see withSession). *)

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*applySession*)
applySession // beginDefinition;

applySession[ _Missing | None ] := (
    $sessionStatus = "new";
    startSessionSafe @ createSessionID[ ]
);

applySession[ id_String ] /; ! validSessionIDQ @ id := (
    $sessionStatus = "new";
    startSessionSafe @ createSessionID[ ]
);

applySession[ id_String ] :=
    Which[
        id === $currentSessionID,
            $sessionStatus = "continued";
            enterSessionContextSafe @ id,

        FileExistsQ @ First @ sessionFile @ id,
            $sessionStatus = "resumed";
            resumeSessionSafe @ id,

        True,
            $sessionStatus = "reused";
            startSessionSafe @ id
    ];

applySession // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*startSessionSafe*)
(* Session bookkeeping must never abort the user's evaluation result. catchAlways contains any throw even
   inside the outer catchTop; Quiet suppresses incidental DumpSave/Get messages. *)
startSessionSafe // beginDefinition;

startSessionSafe[ id_String ] :=
    Replace[
        Quiet @ catchAlways @ startSession @ id,
        Except[ _String ] :> ($currentSessionID = id; $line = 1; id)
    ];

startSessionSafe // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*resumeSessionSafe*)
resumeSessionSafe // beginDefinition;

resumeSessionSafe[ id_String ] :=
    Replace[
        Quiet @ catchAlways @ resumeSession @ id,
        Except[ _String ] :> ( $sessionStatus = "reused"; startSessionSafe @ id )
    ];

resumeSessionSafe // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*enterSessionContextSafe*)
enterSessionContextSafe // beginDefinition;

enterSessionContextSafe[ id_String ] :=
    Replace[
        Quiet @ catchAlways @ enterSessionContext @ id,
        (* Kernel-side state for the continuing session is unavailable (e.g. the eval kernel restarted
           between calls): fall back to restoring from the session file; resumeSessionSafe falls back
           further to a fresh start if the file is unusable too. *)
        Except[ _String ] :> ( $sessionStatus = "resumed"; resumeSessionSafe @ id )
    ];

enterSessionContextSafe // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*saveSessionSafe*)
saveSessionSafe // beginDefinition;
saveSessionSafe[ id_String ] := Quiet @ catchAlways @ saveSession @ id;
saveSessionSafe // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*withSession*)
(* Single choke point wrapping both eval paths: set up the session, evaluate, save, then append the
   session info. HoldRest defers the evaluation until the session is active. Internal`InheritedBlock
   scopes $Context/$ContextPath/$ContextAliases to this call: the session context is active during the
   evaluation and the save, then restored to the kernel's neutral baseline afterward. Symbols created
   during the block (the user's definitions) persist in their session context, as do the session's
   In/Out/$Line (which are not in the block), so isolation and history survive across calls while the
   kernel is never left in a session context between calls. Chatbook's cloud session byte array is scoped
   the same way: a cloud session's definitions are pushed into it by applySession and read back by the
   save, and never leak into another session or outlive the call (see Cloud Sessions). *)
withSession // beginDefinition;
withSession // Attributes = { HoldRest };

withSession[ session_, eval_ ] :=
    Internal`InheritedBlock[ { $Context, $ContextPath, $ContextAliases },
        Block[ { cb`$CloudSessionMX = None },
            Module[ { id, result },
                id = applySession @ session;
                (* applySession has set $line and the session $Context. For the "Local" method with older
                   Chatbook versions also push $line into the eval subkernel's $Line at a boundary (a
                   continued session already tracks it in lockstep); no-op otherwise. *)
                If[ $sessionStatus =!= "continued", syncEvalKernelLineSafe @ $line ];
                result = eval;
                saveSessionSafe @ id;
                appendSessionInfo[ result, id ]
            ]
        ]
    ];

withSession // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*appendSessionInfo*)
appendSessionInfo // beginDefinition;

appendSessionInfo[ as_Association, id_String ] /; KeyExistsQ[ as, "Content" ] :=
    Append[ as, "Content" -> Append[ as[ "Content" ], sessionInfoContentItem @ id ] ];

appendSessionInfo[ str_String, id_String ] :=
    str <> sessionInfoText @ id;

appendSessionInfo[ other_, id_String ] := <|
    "Content" -> {
        <| "type" -> "text", "text" -> ToString @ other |>,
        sessionInfoContentItem @ id
    }
|>;

appendSessionInfo // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*sessionInfoContentItem*)
sessionInfoContentItem // beginDefinition;
sessionInfoContentItem[ id_String ] := <| "type" -> "text", "text" -> sessionInfoText @ id |>;
sessionInfoContentItem // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*sessionInfoText*)
sessionInfoText // beginDefinition;

sessionInfoText[ id_String ] := StringJoin[
    "\n\n<system-reminder>",
    sessionInfoStatusText @ $sessionStatus,
    "Pass session=\"", id, "\" in future calls to this tool to continue this session.",
    "</system-reminder>"
];

sessionInfoText // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*sessionInfoStatusText*)
sessionInfoStatusText // beginDefinition;

sessionInfoStatusText[ status_ ] := sessionInfoStatusText[ status, cloudSessionQ[ ] ];

sessionInfoStatusText[ "reused", cloud_ ] := "\
No saved state was found for the requested session ID, so a new empty session was started. " <>
    sessionInfoStatusText[ "new", cloud ];

sessionInfoStatusText[ "resumedNewKernel", False ] := "\
The kernel process for this session has changed (e.g. the server restarted), so the session \
was restored from its last saved state. Session definitions and history were restored, but other \
kernel state (e.g. packages loaded with Get or Needs) may be missing and might need to be reloaded. ";

(* A cloud session runs in a fresh cloud kernel on every call (see Cloud Sessions), so the AI is reminded on
   each call of what does and does not persist. *)
sessionInfoStatusText[ status_String, True ] := cloudSessionStatusText[ status, cloudSessionMXAvailableQ[ ] ];

sessionInfoStatusText[ _, _ ] := "";

sessionInfoStatusText // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*cloudSessionStatusText*)
cloudSessionStatusText // beginDefinition;

(* Chatbook too old for the session byte array: nothing persists at all. *)
cloudSessionStatusText[ _, False ] := "\
This session runs in a non-persistent cloud kernel and cannot restore definitions from previous calls \
(that requires Wolfram/Chatbook " <> $cloudSessionMXChatbookVersion <> " or later on the server), so each \
call starts from an empty kernel and must include everything it needs. ";

cloudSessionStatusText[ "new", True ] := "\
This session runs in a non-persistent cloud kernel: its global definitions (variables and functions) are \
saved after each call and restored before the next, but all other kernel state (loaded packages, In/Out \
history, %, etc.) is lost between calls. ";

cloudSessionStatusText[ _, True ] := "\
This session runs in a non-persistent cloud kernel: its saved global definitions were restored, but all \
other kernel state (loaded packages, In/Out history, %, etc.) does not persist between calls and must be \
re-established in each call that needs it. ";

cloudSessionStatusText // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Package Footer*)
End[ ];
EndPackage[ ];
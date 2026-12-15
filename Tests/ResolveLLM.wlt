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

$testResourceDirectory = FileNameJoin @ { DirectoryName[ $TestFileName, 2 ], "TestResources" };
$mockPacletDirectories = FileNameJoin @ { $testResourceDirectory, # } & /@ {
    "MockMCPPacletTest",
    "MockMCPPacletMissingFiles",
    "MockMCPPacletSkills"
};
PacletDirectoryLoad /@ $mockPacletDirectories;

VerificationTest[
    MemberQ[ Wolfram`AgentTools`$AgentToolsProtectedNames, "Wolfram`AgentTools`" <> # ] & /@ {
        "ResolveLLMSkill",
        "ResolveLLMTool"
    },
    { True, True },
    TestID -> "ProtectedNames"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*ResolveLLMTool*)

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Built-in Tools*)
VerificationTest[
    ResolveLLMTool[ "WolframLanguageEvaluator" ] === $DefaultMCPTools[ "WolframLanguageEvaluator" ],
    True,
    TestID -> "ResolveLLMTool-BuiltIn"
]

(* Tool names resolve to the same tools as the tools of an MCP server: *)
VerificationTest[
    With[ { server = MCPServerObject[ "WolframPacletDevelopment" ] },
        ResolveLLMTool /@ server[ "ToolNames" ] === server[ "Tools" ]
    ],
    True,
    TestID -> "ResolveLLMTool-BuiltIn-SameAsServer"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Paclet Tools*)
VerificationTest[
    #[ "Name" ] & /@ ResolveLLMTool /@ {
        "MockMCPPacletTest/TestTool",
        "MockMCPPacletTest/AssocTool",
        "MockMCPPacletTest/LLMToolTest"
    },
    { "TestTool", "AssocTool", "LLMToolTest" },
    TestID -> "ResolveLLMTool-Paclet"
]

VerificationTest[
    With[ { server = MCPServerObject[ "MockMCPPacletTest/TestServer" ] },
        ResolveLLMTool /@ server[ "ToolNames" ] === server[ "Tools" ]
    ],
    True,
    TestID -> "ResolveLLMTool-Paclet-SameAsServer"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Errors*)
VerificationTest[
    ResolveLLMTool[ "MockMCPPacletTest/NoSuchTool" ],
    Failure[ "ResolveLLMTool::PacletToolNotFound", KeyValuePattern[ "MessageParameters" :> { "NoSuchTool", "MockMCPPacletTest" } ] ],
    { ResolveLLMTool::PacletToolNotFound },
    SameTest -> MatchQ,
    TestID   -> "ResolveLLMTool-PacletToolNotFound"
]

VerificationTest[
    ResolveLLMTool[ "NoSuchMockPaclet/SomeTool" ],
    Failure[ "ResolveLLMTool::PacletNotInstalled", _ ],
    { ResolveLLMTool::PacletNotInstalled },
    SameTest -> MatchQ,
    TestID   -> "ResolveLLMTool-PacletNotInstalled"
]

(* A declared paclet tool without a definition file: *)
VerificationTest[
    ResolveLLMTool[ "MockMCPPacletMissingFiles/MissingTool" ],
    Failure[ "ResolveLLMTool::ToolNameNotFound", KeyValuePattern[ "MessageParameters" :> { "MockMCPPacletMissingFiles/MissingTool" } ] ],
    { ResolveLLMTool::ToolNameNotFound },
    SameTest -> MatchQ,
    TestID   -> "ResolveLLMTool-MissingDefinition"
]

(* Unknown names that are not paclet-qualified are also looked up in the Wolfram LLM Tool Repository: *)
VerificationTest[
    ResolveLLMTool[ "NoSuchToolForResolveLLMToolTests" ],
    Failure[ "ResolveLLMTool::ToolNameNotFound", KeyValuePattern[ "MessageParameters" :> { "NoSuchToolForResolveLLMToolTests" } ] ],
    { ResolveLLMTool::ToolNameNotFound },
    SameTest -> MatchQ,
    TestID   -> "ResolveLLMTool-ToolNameNotFound"
]

VerificationTest[
    ResolveLLMTool[ 1 ],
    _Failure,
    { ResolveLLMTool::InvalidArguments },
    SameTest -> MatchQ,
    TestID   -> "ResolveLLMTool-InvalidArguments"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*ResolveLLMSkill*)

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Built-in Skills*)
VerificationTest[
    ResolveLLMSkill[ "wolfram-language" ],
    HoldPattern[ LLMSkill ][ KeyValuePattern[ "Name" -> "wolfram-language" ] ],
    SameTest -> MatchQ,
    TestID   -> "ResolveLLMSkill-BuiltIn"
]

(* Skill names resolve to the same skills as the agent skills of an AgentToolsObject: *)
VerificationTest[
    With[ { tools = $DefaultAgentTools[ "Wolfram" ] },
        ResolveLLMSkill /@ tools[ "AgentSkillNames" ] === tools[ "AgentSkills" ]
    ],
    True,
    TestID -> "ResolveLLMSkill-BuiltIn-SameAsAgentToolsObject"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Paclet Skills*)
VerificationTest[
    With[ { tools = AgentToolsObject[ "MockMCPPacletSkills/SkillsBundle" ] },
        ResolveLLMSkill /@ tools[ "AgentSkillNames" ] === tools[ "AgentSkills" ]
    ],
    True,
    TestID -> "ResolveLLMSkill-Paclet-SameAsAgentToolsObject"
]

(* A skill declared by the paclet's second "AgentTools" entry: *)
VerificationTest[
    ResolveLLMSkill[ "MockMCPPacletSkills/dev-skill" ],
    HoldPattern[ LLMSkill ][ KeyValuePattern[ "Name" -> "dev-skill" ] ],
    SameTest -> MatchQ,
    TestID   -> "ResolveLLMSkill-Paclet-SecondEntry"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Errors*)
VerificationTest[
    ResolveLLMSkill[ "no-such-built-in-skill" ],
    Failure[ "ResolveLLMSkill::AgentSkillNotFound", KeyValuePattern[ "MessageParameters" :> { "no-such-built-in-skill" } ] ],
    { ResolveLLMSkill::AgentSkillNotFound },
    SameTest -> MatchQ,
    TestID   -> "ResolveLLMSkill-AgentSkillNotFound"
]

VerificationTest[
    ResolveLLMSkill[ "MockMCPPacletSkills/no-such-skill" ],
    Failure[ "ResolveLLMSkill::PacletSkillNotFound", KeyValuePattern[ "MessageParameters" :> { "no-such-skill", "MockMCPPacletSkills" } ] ],
    { ResolveLLMSkill::PacletSkillNotFound },
    SameTest -> MatchQ,
    TestID   -> "ResolveLLMSkill-PacletSkillNotFound"
]

VerificationTest[
    ResolveLLMSkill[ "NoSuchMockPaclet/some-skill" ],
    Failure[ "ResolveLLMSkill::PacletNotInstalled", _ ],
    { ResolveLLMSkill::PacletNotInstalled },
    SameTest -> MatchQ,
    TestID   -> "ResolveLLMSkill-PacletNotInstalled"
]

VerificationTest[
    ResolveLLMSkill[ 1 ],
    _Failure,
    { ResolveLLMSkill::InvalidArguments },
    SameTest -> MatchQ,
    TestID   -> "ResolveLLMSkill-InvalidArguments"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Cleanup*)
(* :!CodeAnalysis::BeginBlock:: *)
(* :!CodeAnalysis::Disable::PrivateContextSymbol:: *)
VerificationTest[
    PacletDirectoryUnload /@ $mockPacletDirectories;
    Wolfram`AgentTools`Common`clearPacletDefinitionCache[ ],
    <| |>,
    SameTest -> MatchQ,
    TestID   -> "Cleanup"
]
(* :!CodeAnalysis::EndBlock:: *)

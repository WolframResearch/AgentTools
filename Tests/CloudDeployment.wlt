(* :!CodeAnalysis::BeginBlock:: *)
(* :!CodeAnalysis::Disable::PrivateContextSymbol:: *)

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

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Protocol Version Negotiation*)

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Configuration*)

(* Newest first, so the modern version is the one a client picks first from server/discover: *)
VerificationTest[
    Wolfram`AgentTools`Common`$supportedProtocolVersions,
    { "2026-07-28", "2025-11-25", "2025-06-18", "2025-03-26", "2024-11-05" },
    SameTest -> MatchQ,
    TestID   -> "SupportedProtocolVersions-Value"
]

VerificationTest[
    {
        Wolfram`AgentTools`Common`$modernProtocolVersions,
        Wolfram`AgentTools`Common`$legacyProtocolVersions
    },
    { { "2026-07-28" }, { "2025-11-25", "2025-06-18", "2025-03-26", "2024-11-05" } },
    SameTest -> MatchQ,
    TestID   -> "ProtocolVersionEras-Value"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*negotiateProtocolVersion (string form)*)

(* A supported version is echoed back verbatim (oldest supported). *)
VerificationTest[
    Wolfram`AgentTools`Server`Shared`Private`negotiateProtocolVersion[ "2024-11-05" ],
    "2024-11-05",
    SameTest -> MatchQ,
    TestID   -> "NegotiateProtocolVersion-EchoOld"
]

(* A supported version is echoed back verbatim (latest legacy version). *)
VerificationTest[
    Wolfram`AgentTools`Server`Shared`Private`negotiateProtocolVersion[ "2025-11-25" ],
    "2025-11-25",
    SameTest -> MatchQ,
    TestID   -> "NegotiateProtocolVersion-EchoNew"
]

(* Intermediate supported versions are echoed too. *)
VerificationTest[
    Wolfram`AgentTools`Server`Shared`Private`negotiateProtocolVersion /@ { "2025-06-18", "2025-03-26" },
    { "2025-06-18", "2025-03-26" },
    SameTest -> MatchQ,
    TestID   -> "NegotiateProtocolVersion-EchoIntermediate"
]

(* An unsupported version falls back to the latest legacy version. *)
VerificationTest[
    Wolfram`AgentTools`Server`Shared`Private`negotiateProtocolVersion[ "1999-01-01" ],
    "2025-11-25",
    SameTest -> MatchQ,
    TestID   -> "NegotiateProtocolVersion-UnknownFallsBack"
]

(* A modern version can't be negotiated with the legacy initialize handshake, so it also falls back. *)
VerificationTest[
    Wolfram`AgentTools`Server`Shared`Private`negotiateProtocolVersion[ "2026-07-28" ],
    "2025-11-25",
    SameTest -> MatchQ,
    TestID   -> "NegotiateProtocolVersion-ModernFallsBack"
]

(* Non-string junk falls back to the latest legacy version rather than erroring. *)
VerificationTest[
    Wolfram`AgentTools`Server`Shared`Private`negotiateProtocolVersion[ 12345 ],
    "2025-11-25",
    SameTest -> MatchQ,
    TestID   -> "NegotiateProtocolVersion-NonStringFallsBack"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*negotiateProtocolVersion (client message form)*)

(* Reads params.protocolVersion out of a full client message. *)
VerificationTest[
    Wolfram`AgentTools`Server`Shared`Private`negotiateProtocolVersion @ <|
        "method" -> "initialize",
        "params" -> <| "protocolVersion" -> "2025-06-18" |>
    |>,
    "2025-06-18",
    SameTest -> MatchQ,
    TestID   -> "NegotiateProtocolVersion-MessageSupported"
]

VerificationTest[
    Wolfram`AgentTools`Server`Shared`Private`negotiateProtocolVersion @ <|
        "method" -> "initialize",
        "params" -> <| "protocolVersion" -> "1999-01-01" |>
    |>,
    "2025-11-25",
    SameTest -> MatchQ,
    TestID   -> "NegotiateProtocolVersion-MessageUnknown"
]

(* A message with no protocolVersion falls back to the latest legacy version. *)
VerificationTest[
    Wolfram`AgentTools`Server`Shared`Private`negotiateProtocolVersion @ <|
        "method" -> "initialize",
        "params" -> <| "clientInfo" -> <| "name" -> "test-client" |> |>
    |>,
    "2025-11-25",
    SameTest -> MatchQ,
    TestID   -> "NegotiateProtocolVersion-MessageMissingVersion"
]

(* An empty message falls back to the latest legacy version. *)
VerificationTest[
    Wolfram`AgentTools`Server`Shared`Private`negotiateProtocolVersion @ <| |>,
    "2025-11-25",
    SameTest -> MatchQ,
    TestID   -> "NegotiateProtocolVersion-EmptyMessage"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*initResponse negotiation*)

(* The full init response echoes a supported requested version. *)
VerificationTest[
    Wolfram`AgentTools`Server`Shared`Private`initResponse[
        "TestServer", "1.0.0", { }, { },
        <| "params" -> <| "protocolVersion" -> "2024-11-05" |> |>
    ][ "protocolVersion" ],
    "2024-11-05",
    SameTest -> MatchQ,
    TestID   -> "InitResponse-EchoSupportedVersion"
]

VerificationTest[
    Wolfram`AgentTools`Server`Shared`Private`initResponse[
        "TestServer", "1.0.0", { }, { },
        <| "params" -> <| "protocolVersion" -> "2025-11-25" |> |>
    ][ "protocolVersion" ],
    "2025-11-25",
    SameTest -> MatchQ,
    TestID   -> "InitResponse-EchoPreferredVersion"
]

(* An unsupported requested version falls back to the latest legacy version. *)
VerificationTest[
    Wolfram`AgentTools`Server`Shared`Private`initResponse[
        "TestServer", "1.0.0", { }, { },
        <| "params" -> <| "protocolVersion" -> "1999-01-01" |> |>
    ][ "protocolVersion" ],
    "2025-11-25",
    SameTest -> MatchQ,
    TestID   -> "InitResponse-UnknownVersionFallsBack"
]

(* No client message at all (4-arg form) yields the latest legacy version. *)
VerificationTest[
    Wolfram`AgentTools`Server`Shared`Private`initResponse[
        "TestServer", "1.0.0", { }, { }
    ][ "protocolVersion" ],
    "2025-11-25",
    SameTest -> MatchQ,
    TestID   -> "InitResponse-NoClientMessageUsesPreferred"
]

(* An empty client message yields the latest legacy version. *)
VerificationTest[
    Wolfram`AgentTools`Server`Shared`Private`initResponse[
        "TestServer", "1.0.0", { }, { }, <| |>
    ][ "protocolVersion" ],
    "2025-11-25",
    SameTest -> MatchQ,
    TestID   -> "InitResponse-EmptyClientMessageUsesPreferred"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Session-ID Capability Codec*)

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Configuration*)

VerificationTest[
    Wolfram`AgentTools`Server`Cloud`Private`$trackedFeatureList,
    { "MCPApps" },
    SameTest -> MatchQ,
    TestID   -> "TrackedFeatureList-Value"
]

VerificationTest[
    Wolfram`AgentTools`Server`Cloud`Private`$idVersion,
    "1",
    SameTest -> MatchQ,
    TestID   -> "IdVersion-Value"
]

(* The single v1 tracked feature maps to bit position 0. *)
VerificationTest[
    Wolfram`AgentTools`Server`Cloud`Private`$trackedFeatureIDs === <| "MCPApps" -> 0 |>,
    True,
    SameTest -> MatchQ,
    TestID   -> "TrackedFeatureIDs-Value"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*makeSessionIDFromFeatureList*)

(* A single tracked feature encodes to its bit: "MCPApps" (bit 0) -> "1:1:<uuid>". *)
VerificationTest[
    StringMatchQ[
        Wolfram`AgentTools`Server`Cloud`Private`makeSessionIDFromFeatureList[ { "MCPApps" } ],
        "1:1:" ~~ __
    ],
    True,
    SameTest -> MatchQ,
    TestID   -> "MakeSessionID-SingleFeature"
]

(* The empty feature set totals to 0 and encodes as "1:0:<uuid>". *)
VerificationTest[
    StringMatchQ[
        Wolfram`AgentTools`Server`Cloud`Private`makeSessionIDFromFeatureList[ { } ],
        "1:0:" ~~ __
    ],
    True,
    SameTest -> MatchQ,
    TestID   -> "MakeSessionID-EmptySet"
]

(* The Intersection guard drops an untracked feature before it can reach the bitfield, so a purely
   untracked feature set encodes identically to the empty set (bitfield 0). *)
VerificationTest[
    StringMatchQ[
        Wolfram`AgentTools`Server`Cloud`Private`makeSessionIDFromFeatureList[ { "NotATrackedFeature" } ],
        "1:0:" ~~ __
    ],
    True,
    SameTest -> MatchQ,
    TestID   -> "MakeSessionID-IntersectionGuardDropsUntracked"
]

(* The trailing component looks like a UUID (hexadecimal characters and hyphens). *)
VerificationTest[
    StringMatchQ[
        Wolfram`AgentTools`Server`Cloud`Private`makeSessionIDFromFeatureList[ { "MCPApps" } ],
        "1:1:" ~~ Repeated[ HexadecimalCharacter | "-" ]
    ],
    True,
    SameTest -> MatchQ,
    TestID   -> "MakeSessionID-TrailingUUID"
]

(* The trailing UUID is fresh each call, so two encodings of the same feature set are not identical. *)
VerificationTest[
    SameQ @@ Table[
        Wolfram`AgentTools`Server`Cloud`Private`makeSessionIDFromFeatureList[ { "MCPApps" } ],
        2
    ],
    False,
    SameTest -> MatchQ,
    TestID   -> "MakeSessionID-UUIDMakesIDsUnique"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*getFeaturesFromSessionID*)

(* Decoding inverts encoding for a single feature. *)
VerificationTest[
    Wolfram`AgentTools`Server`Cloud`Private`getFeaturesFromSessionID[ "1:1:" <> CreateUUID[ ] ],
    { "MCPApps" },
    SameTest -> MatchQ,
    TestID   -> "GetFeatures-SingleFeature"
]

(* Bitfield 0 decodes to no features. *)
VerificationTest[
    Wolfram`AgentTools`Server`Cloud`Private`getFeaturesFromSessionID[ "1:0:" <> CreateUUID[ ] ],
    { },
    SameTest -> MatchQ,
    TestID   -> "GetFeatures-EmptySet"
]

(* The Intersection guard drops only the untracked feature, keeping the tracked one. *)
VerificationTest[
    Wolfram`AgentTools`Server`Cloud`Private`getFeaturesFromSessionID @
        Wolfram`AgentTools`Server`Cloud`Private`makeSessionIDFromFeatureList[
            { "MCPApps", "NotATrackedFeature" }
        ],
    { "MCPApps" },
    SameTest -> MatchQ,
    TestID   -> "GetFeatures-IntersectionGuardKeepsTracked"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Round-trip*)

(* getFeaturesFromSessionID @ makeSessionIDFromFeatureList[f] === f for EVERY subset of the tracked
   feature list (Select returns the subsets that fail to round-trip exactly; expect none). *)
VerificationTest[
    Select[
        Subsets @ Wolfram`AgentTools`Server`Cloud`Private`$trackedFeatureList,
        Wolfram`AgentTools`Server`Cloud`Private`getFeaturesFromSessionID @
            Wolfram`AgentTools`Server`Cloud`Private`makeSessionIDFromFeatureList @ # =!= # &
    ],
    { },
    SameTest -> MatchQ,
    TestID   -> "SessionID-RoundTripAllSubsets"
]

(* v1 tracks a single feature, but the codec is list-based so features can be appended later. These
   two tests exercise that generality directly by Block-ing a HYPOTHETICAL multi-feature list (not the
   real v1 list): every subset must still round-trip, and multi-bit packing must hold -- bits 0 + 2 + 3
   = 1 + 4 + 8 = 13, which is "d" in base 36. *)
VerificationTest[
    Block[
        {
            Wolfram`AgentTools`Server`Cloud`Private`$trackedFeatureList = { "A", "B", "C", "D" },
            Wolfram`AgentTools`Server`Cloud`Private`$trackedFeatureIDs  = <| "A" -> 0, "B" -> 1, "C" -> 2, "D" -> 3 |>
        },
        Select[
            Subsets @ { "A", "B", "C", "D" },
            Wolfram`AgentTools`Server`Cloud`Private`getFeaturesFromSessionID @
                Wolfram`AgentTools`Server`Cloud`Private`makeSessionIDFromFeatureList @ # =!= # &
        ]
    ],
    { },
    SameTest -> MatchQ,
    TestID   -> "SessionID-GenericMultiBitRoundTrip"
]

VerificationTest[
    Block[
        {
            Wolfram`AgentTools`Server`Cloud`Private`$trackedFeatureList = { "A", "B", "C", "D" },
            Wolfram`AgentTools`Server`Cloud`Private`$trackedFeatureIDs  = <| "A" -> 0, "B" -> 1, "C" -> 2, "D" -> 3 |>
        },
        StringMatchQ[
            Wolfram`AgentTools`Server`Cloud`Private`makeSessionIDFromFeatureList @ { "A", "C", "D" },
            "1:d:" ~~ __
        ]
    ],
    True,
    SameTest -> MatchQ,
    TestID   -> "SessionID-GenericMultiBitPacking"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Fail-closed decode*)

(* A future/unknown version decodes to no features (the $idVersion bump story): an ID minted by an
   older deployment with a different bit layout must not misfire, even with a valid-looking bitfield. *)
VerificationTest[
    Wolfram`AgentTools`Server`Cloud`Private`getFeaturesFromSessionID[ "2:1:" <> CreateUUID[ ] ],
    { },
    SameTest -> MatchQ,
    TestID   -> "GetFeatures-WrongVersionFailsClosed"
]

(* A malformed ID with no colon delimiters decodes to no features. *)
VerificationTest[
    Wolfram`AgentTools`Server`Cloud`Private`getFeaturesFromSessionID[ "garbage" ],
    { },
    SameTest -> MatchQ,
    TestID   -> "GetFeatures-MalformedFailsClosed"
]

(* An ID with too few colon-separated parts decodes to no features. *)
VerificationTest[
    Wolfram`AgentTools`Server`Cloud`Private`getFeaturesFromSessionID[ "1:1" ],
    { },
    SameTest -> MatchQ,
    TestID   -> "GetFeatures-TooFewPartsFailsClosed"
]

(* The empty string decodes to no features. *)
VerificationTest[
    Wolfram`AgentTools`Server`Cloud`Private`getFeaturesFromSessionID[ "" ],
    { },
    SameTest -> MatchQ,
    TestID   -> "GetFeatures-EmptyStringFailsClosed"
]

(* A non-base-36 bitfield segment decodes to no features rather than reaching FromDigits, which
   would emit messages and return unevaluated instead of failing closed. (VerificationTest fails on
   unexpected messages, so this also asserts the decode is silent.) *)
VerificationTest[
    Wolfram`AgentTools`Server`Cloud`Private`getFeaturesFromSessionID[ "1:!:" <> CreateUUID[ ] ],
    { },
    SameTest -> MatchQ,
    TestID   -> "GetFeatures-NonBase36BitfieldFailsClosed"
]

(* An uppercase bitfield segment decodes to no features: the server only ever mints lowercase base
   36 (IntegerString), so anything else is not an ID this server issued. *)
VerificationTest[
    Wolfram`AgentTools`Server`Cloud`Private`getFeaturesFromSessionID[ "1:Z:" <> CreateUUID[ ] ],
    { },
    SameTest -> MatchQ,
    TestID   -> "GetFeatures-UppercaseBitfieldFailsClosed"
]

(* A numeric-looking but non-integer bitfield segment decodes to no features. *)
VerificationTest[
    Wolfram`AgentTools`Server`Cloud`Private`getFeaturesFromSessionID[ "1:1.5:" <> CreateUUID[ ] ],
    { },
    SameTest -> MatchQ,
    TestID   -> "GetFeatures-NonIntegerBitfieldFailsClosed"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*RunCloudMCPServer (stateless HTTP handler)*)

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Fixtures*)

(* An in-memory server (no disk persistence -- Location "BuiltIn" satisfies mcpServerExistsQ) carrying a
   plain tool (PrimeFinder) and a tool whose name matches a UI resource association (MCPAppsTest). *)
cloudTestServer = Wolfram`AgentTools`MCPServerObject[ <|
    "Location"     -> "BuiltIn",
    "LLMEvaluator" -> <| "Tools" -> {
        LLMTool[ "PrimeFinder", { "n" -> "Integer" }, Prime[ #n ] & ],
        LLMTool[ "MCPAppsTest", { "x" -> "String" }, #x & ]
    } |>
|> ];

(* A mock request shaped like HTTPRequestData[]: Method, lowercased Headers rules, UTF-8 BodyByteArray.
   Providing a "Headers" key replaces the default Accept, so a header-less request can be simulated. *)
cloudMockRequest[ opts_Association ] := <|
    "Method"        -> Lookup[ opts, "Method", "POST" ],
    "Headers"       -> Normal @ KeyMap[ ToLowerCase, Lookup[ opts, "Headers", <| "Accept" -> "application/json" |> ] ],
    "BodyByteArray" -> Replace[ Lookup[ opts, "Body", Missing[ ] ], s_String :> StringToByteArray @ s ]
|>;

(* Drive the internal handler with a mock request and read back the HTTPResponse. *)
cloudRun[ opts_Association ] := Wolfram`AgentTools`Server`Cloud`Private`runCloudMCPServer[
    cloudTestServer,
    cloudMockRequest @ opts
];

cloudStatus[ opts_Association ]  := cloudRun[ opts ][ "StatusCode" ];
cloudSessionID[ resp_ ]          := Lookup[ KeyMap[ ToLowerCase, Association @ resp[ "Headers" ] ], "mcp-session-id", Missing[ "Absent" ] ];
cloudBodyJSON[ resp_ ]           := Quiet @ Developer`ReadRawJSONString @ resp[ "Body" ];
cloudDecode[ id_ ]               := Wolfram`AgentTools`Server`Cloud`Private`getFeaturesFromSessionID @ id;

(* Build a JSON-RPC message body; omit id (None) for notifications, pass Null for an explicit null id. *)
cloudBody[ method_, id_: None, params_: <| |> ] := Developer`WriteRawJSONString @ Association[
    "jsonrpc" -> "2.0",
    If[ id === None, Nothing, "id" -> id ],
    "method"  -> method,
    "params"  -> params
];

cloudInitBodyUI = cloudBody[ "initialize", 0, <|
    "protocolVersion" -> "2025-06-18",
    "capabilities"    -> <| "extensions" -> <| "io.modelcontextprotocol/ui" -> <| "mimeTypes" -> { "text/html;profile=mcp-app" } |> |> |>,
    "clientInfo"      -> <| "name" -> "test-client" |>
|> ];

cloudInitBodyNoUI = cloudBody[ "initialize", 0, <|
    "protocolVersion" -> "2025-06-18",
    "capabilities"    -> <| |>,
    "clientInfo"      -> <| "name" -> "test-client" |>
|> ];

(* Fixture sanity check: the in-memory server is valid without touching disk. *)
VerificationTest[
    Wolfram`AgentTools`MCPServerObjectQ @ cloudTestServer,
    True,
    SameTest -> MatchQ,
    TestID   -> "CloudHandler-Fixture-ServerValid"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Export*)

VerificationTest[
    MemberQ[ Wolfram`AgentTools`$AgentToolsProtectedNames, "Wolfram`AgentTools`RunCloudMCPServer" ],
    True,
    SameTest -> MatchQ,
    TestID   -> "CloudHandler-Export-Protected"
]

VerificationTest[
    MatchQ[ DownValues @ Wolfram`AgentTools`RunCloudMCPServer, { __ } ],
    True,
    SameTest -> MatchQ,
    TestID   -> "CloudHandler-Export-HasDefinition"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Transport: HTTP method*)

VerificationTest[
    cloudStatus @ <| "Body" -> cloudInitBodyUI |>,
    200,
    SameTest -> MatchQ,
    TestID   -> "CloudHandler-Method-POST-200"
]

VerificationTest[
    cloudStatus @ <| "Method" -> "GET" |>,
    405,
    SameTest -> MatchQ,
    TestID   -> "CloudHandler-Method-GET-405"
]

VerificationTest[
    cloudStatus @ <| "Method" -> "DELETE" |>,
    405,
    SameTest -> MatchQ,
    TestID   -> "CloudHandler-Method-DELETE-405"
]

(* A 405 response names the allowed method. *)
VerificationTest[
    Lookup[ KeyMap[ ToLowerCase, Association @ cloudRun[ <| "Method" -> "GET" |> ][ "Headers" ] ], "allow" ],
    "POST",
    SameTest -> MatchQ,
    TestID   -> "CloudHandler-Method-405-Allow"
]

(* The GET and DELETE 405s ask Wolfram Cloud to cache them, keyed on the request method so that the cache never
   answers a POST. Other methods are not cached. *)
VerificationTest[
    FilterRules[ Options @ cloudRun @ <| "Method" -> # |>, CachePersistence ] & /@ { "GET", "DELETE", "PUT" },
    {
        { CachePersistence -> { 604800, <| Method -> "GET" |> } },
        { CachePersistence -> { 604800, <| Method -> "DELETE" |> } },
        { }
    },
    SameTest -> MatchQ,
    TestID   -> "CloudHandler-Method-405-CachePersistence"
]

(* A POST response must never carry a cache hint: its result depends on the request body. *)
VerificationTest[
    With[ { resp = cloudRun @ <| "Body" -> cloudBody[ "tools/list", 1 ] |> },
        { resp[ "StatusCode" ], FilterRules[ Options @ resp, CachePersistence ] }
    ],
    { 200, { } },
    SameTest -> MatchQ,
    TestID   -> "CloudHandler-Method-POST-NoCachePersistence"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Transport: Origin validation*)

(* Absent Origin (typical for server-to-server LLM providers) is allowed. *)
VerificationTest[
    cloudStatus @ <| "Body" -> cloudBody[ "ping", 1 ] |>,
    200,
    SameTest -> MatchQ,
    TestID   -> "CloudHandler-Origin-Absent-Allowed"
]

(* A trusted Wolfram Cloud Origin is allowed. *)
VerificationTest[
    cloudStatus @ <|
        "Body"    -> cloudBody[ "ping", 1 ],
        "Headers" -> <| "Accept" -> "application/json", "Origin" -> "https://www.wolframcloud.com" |>
    |>,
    200,
    SameTest -> MatchQ,
    TestID   -> "CloudHandler-Origin-Trusted-Allowed"
]

(* A cross-site Origin is rejected (DNS-rebinding protection). *)
VerificationTest[
    cloudStatus @ <|
        "Body"    -> cloudBody[ "ping", 1 ],
        "Headers" -> <| "Accept" -> "application/json", "Origin" -> "https://evil.example" |>
    |>,
    403,
    SameTest -> MatchQ,
    TestID   -> "CloudHandler-Origin-CrossSite-403"
]

(* A look-alike host is not treated as a subdomain of the trusted suffix. *)
VerificationTest[
    cloudStatus @ <|
        "Body"    -> cloudBody[ "ping", 1 ],
        "Headers" -> <| "Accept" -> "application/json", "Origin" -> "https://evilwolframcloud.com" |>
    |>,
    403,
    SameTest -> MatchQ,
    TestID   -> "CloudHandler-Origin-LookAlike-403"
]

(* A present Origin in an unrecognized representation (e.g. a duplicated header surfacing as a list)
   fails closed. *)
VerificationTest[
    cloudStatus @ <|
        "Body"    -> cloudBody[ "ping", 1 ],
        "Headers" -> <| "Accept" -> "application/json", "Origin" -> { "https://www.wolframcloud.com", "https://evil.example" } |>
    |>,
    403,
    SameTest -> MatchQ,
    TestID   -> "CloudHandler-Origin-NonString-403"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Transport: Accept negotiation*)

VerificationTest[
    With[ { resp = cloudRun @ <| "Body" -> cloudBody[ "ping", 1 ], "Headers" -> <| "Accept" -> "application/json" |> |> },
        { resp[ "StatusCode" ], resp[ "ContentType" ] }
    ],
    { 200, "application/json" },
    SameTest -> MatchQ,
    TestID   -> "CloudHandler-Accept-JSON"
]

(* An absent Accept header defaults to application/json (client accepts anything). *)
VerificationTest[
    With[ { resp = cloudRun @ <| "Body" -> cloudBody[ "ping", 1 ], "Headers" -> <| |> |> },
        { resp[ "StatusCode" ], resp[ "ContentType" ] }
    ],
    { 200, "application/json" },
    SameTest -> MatchQ,
    TestID   -> "CloudHandler-Accept-Absent-DefaultsJSON"
]

(* text/event-stream yields a single SSE data frame; the content type is text/event-stream (with a
   charset parameter that must reflect the UTF-8 body). *)
VerificationTest[
    With[ { resp = cloudRun @ <| "Body" -> cloudBody[ "ping", 1 ], "Headers" -> <| "Accept" -> "text/event-stream" |> |> },
        {
            resp[ "StatusCode" ],
            StringStartsQ[ resp[ "ContentType" ], "text/event-stream" ],
            ! StringContainsQ[ resp[ "ContentType" ], "iso-8859-1" ],
            StringStartsQ[ resp[ "Body" ], "data: " ] && StringEndsQ[ resp[ "Body" ], "\n\n" ]
        }
    ],
    { 200, True, True, True },
    SameTest -> MatchQ,
    TestID   -> "CloudHandler-Accept-SSE"
]

(* An Accept listing neither supported type -> 406. *)
VerificationTest[
    cloudStatus @ <| "Body" -> cloudBody[ "ping", 1 ], "Headers" -> <| "Accept" -> "text/plain" |> |>,
    406,
    SameTest -> MatchQ,
    TestID   -> "CloudHandler-Accept-Unacceptable-406"
]

(* Serialized responses are sanitized before JSON encoding, so PUA characters never reach the wire
   (matching the stdio transport's write path -- see sanitizeResponse in Shared.wl). *)
VerificationTest[
    Module[ { response, json },
        response = <| "result" -> <| "_meta" -> <| FromCharacterCode @ { 107, 57345 } -> FromCharacterCode @ { 97, 32, 57345, 32, 98 } |> |> |>;
        json = Wolfram`AgentTools`Server`makeResponseString[ "application/json", response ];
        {
            StringQ @ json,
            Max @ ToCharacterCode @ json < 57344,
            AssociationQ @ Developer`ReadRawJSONString @ json
        }
    ],
    { True, True, True },
    SameTest -> MatchQ,
    TestID   -> "CloudHandler-MakeResponseString-PUASanitized"
]

VerificationTest[
    Module[ { frame },
        frame = Wolfram`AgentTools`Server`makeResponseString[
            "text/event-stream",
            <| "result" -> FromCharacterCode @ { 97, 32, 57345, 32, 98 } |>
        ];
        {
            StringStartsQ[ frame, "data: " ] && StringEndsQ[ frame, "\n\n" ],
            Max @ ToCharacterCode @ frame < 57344
        }
    ],
    { True, True },
    SameTest -> MatchQ,
    TestID   -> "CloudHandler-MakeResponseString-SSE-PUASanitized"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Transport: MCP-Protocol-Version header*)

(* Absent header on a non-initialize request is allowed (assume 2025-03-26). *)
VerificationTest[
    cloudStatus @ <| "Body" -> cloudBody[ "ping", 1 ], "Headers" -> <| "Accept" -> "application/json" |> |>,
    200,
    SameTest -> MatchQ,
    TestID   -> "CloudHandler-Protocol-Absent-Allowed"
]

(* A supported version is accepted. *)
VerificationTest[
    cloudStatus @ <|
        "Body"    -> cloudBody[ "ping", 1 ],
        "Headers" -> <| "Accept" -> "application/json", "MCP-Protocol-Version" -> "2025-06-18" |>
    |>,
    200,
    SameTest -> MatchQ,
    TestID   -> "CloudHandler-Protocol-Supported-Allowed"
]

(* An unsupported version on a non-initialize request -> 400 with UnsupportedProtocolVersionError, which lists the
   supported versions. *)
VerificationTest[
    With[
        {
            resp = cloudRun @ <|
                "Body"    -> cloudBody[ "ping", 1 ],
                "Headers" -> <| "Accept" -> "application/json", "MCP-Protocol-Version" -> "1999-01-01" |>
            |>
        },
        { resp[ "StatusCode" ], cloudBodyJSON[ resp ][ "error" ] }
    ],
    {
        400,
        KeyValuePattern @ {
            "code" -> -32022,
            "data" -> KeyValuePattern @ { "supported" -> { "2026-07-28", __String }, "requested" -> "1999-01-01" }
        }
    },
    SameTest -> MatchQ,
    TestID   -> "CloudHandler-Protocol-Unsupported-400"
]

(* The initialize request itself is exempt from the header check (version is negotiated in the body). *)
VerificationTest[
    cloudStatus @ <|
        "Body"    -> cloudInitBodyUI,
        "Headers" -> <| "Accept" -> "application/json", "MCP-Protocol-Version" -> "1999-01-01" |>
    |>,
    200,
    SameTest -> MatchQ,
    TestID   -> "CloudHandler-Protocol-InitializeExempt"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Transport: request body*)

(* A non-JSON body -> 400. *)
VerificationTest[
    cloudStatus @ <| "Body" -> "this is not json" |>,
    400,
    SameTest -> MatchQ,
    TestID   -> "CloudHandler-Body-Malformed-400"
]

(* A well-formed but non-object JSON body (an array) -> 400. *)
VerificationTest[
    cloudStatus @ <| "Body" -> "[1,2,3]" |>,
    400,
    SameTest -> MatchQ,
    TestID   -> "CloudHandler-Body-NonObject-400"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Dispatch*)

(* initialize echoes a supported requested protocol version and reports the server name. *)
VerificationTest[
    With[ { body = cloudBodyJSON @ cloudRun @ <| "Body" -> cloudBody[ "initialize", 0, <| "protocolVersion" -> "2024-11-05" |> ] |> },
        { body[ "result", "protocolVersion" ], body[ "result", "serverInfo", "name" ] }
    ],
    { "2024-11-05", cloudTestServer[ "Name" ] },
    SameTest -> MatchQ,
    TestID   -> "CloudHandler-Initialize-Negotiates"
]

(* An unknown requested version falls back to the latest legacy version. *)
VerificationTest[
    cloudBodyJSON[ cloudRun @ <| "Body" -> cloudBody[ "initialize", 0, <| "protocolVersion" -> "1999-01-01" |> ] |> ][ "result", "protocolVersion" ],
    "2025-11-25",
    SameTest -> MatchQ,
    TestID   -> "CloudHandler-Initialize-UnknownVersionFallsBack"
]

(* initialize leaves the kernel's globals alone: it used to switch off all messages ($Messages = {}) for clients that
   cannot handle stderr, and the client name it records leaked out of the request. *)
VerificationTest[
    Block[ { $Messages = Streams[ "stdout" ], Wolfram`AgentTools`Server`$clientName = "before" },
        cloudRun @ <| "Body" -> cloudInitBodyNoUI |>;
        { $Messages, Wolfram`AgentTools`Server`$clientName }
    ],
    { Streams[ "stdout" ], "before" },
    SameTest -> MatchQ,
    TestID   -> "CloudHandler-Initialize-NoGlobalLeak"
]

(* tools/list returns the server object's tools. *)
VerificationTest[
    Lookup[ cloudBodyJSON[ cloudRun @ <| "Body" -> cloudBody[ "tools/list", 1 ] |> ][ "result", "tools" ], "name" ],
    { "PrimeFinder", "MCPAppsTest" },
    SameTest -> MatchQ,
    TestID   -> "CloudHandler-ToolsList-Tools"
]

(* tools/call evaluates a tool and returns its content. *)
VerificationTest[
    With[ { result = cloudBodyJSON[ cloudRun @ <| "Body" -> cloudBody[ "tools/call", 2, <| "name" -> "PrimeFinder", "arguments" -> <| "n" -> 5 |> |> ] |> ][ "result" ] },
        { result[ "content" ], result[ "isError" ] }
    ],
    { { KeyValuePattern[ { "type" -> "text", "text" -> "11" } ] }, False },
    SameTest -> MatchQ,
    TestID   -> "CloudHandler-ToolsCall-Result"
]

(* ping returns an empty result. *)
VerificationTest[
    cloudBodyJSON[ cloudRun @ <| "Body" -> cloudBody[ "ping", 3 ] |> ][ "result" ],
    <| |>,
    SameTest -> MatchQ,
    TestID   -> "CloudHandler-Ping-Result"
]

(* An unknown method is reported in-band as JSON-RPC -32601 within a 200. *)
VerificationTest[
    With[ { resp = Quiet @ cloudRun @ <| "Body" -> cloudBody[ "no/suchMethod", 4 ] |> },
        { resp[ "StatusCode" ], cloudBodyJSON[ resp ][ "error", "code" ] }
    ],
    { 200, -32601 },
    SameTest -> MatchQ,
    TestID   -> "CloudHandler-UnknownMethod-32601"
]

(* A notification owes no reply: 202 with an empty body. *)
VerificationTest[
    With[ { resp = cloudRun @ <| "Body" -> cloudBody[ "notifications/initialized" ] |> },
        { resp[ "StatusCode" ], resp[ "Body" ] }
    ],
    { 202, "" },
    SameTest -> MatchQ,
    TestID   -> "CloudHandler-Notification-202"
]

(* A message with an explicit null id owes no reply: 202 with an empty body. *)
VerificationTest[
    With[ { resp = cloudRun @ <| "Body" -> cloudBody[ "ping", Null ] |> },
        { resp[ "StatusCode" ], resp[ "Body" ] }
    ],
    { 202, "" },
    SameTest -> MatchQ,
    TestID   -> "CloudHandler-NullId-202"
]

(* A request without an id (or with a null id) owes no reply, and it is not evaluated either: only notifications are
   dispatched. *)
VerificationTest[
    Module[ { ran = { }, server, run },
        server = Wolfram`AgentTools`MCPServerObject[ <|
            "Location"     -> "BuiltIn",
            "LLMEvaluator" -> <| "Tools" -> { LLMTool[ "Record", { "x" -> "String" }, (AppendTo[ ran, #x ]; #x) & ] } |>
        |> ];
        run = Function[ id,
            Wolfram`AgentTools`Server`Cloud`Private`runCloudMCPServer[
                server,
                cloudMockRequest @ <| "Body" -> cloudBody[ "tools/call", id, <| "name" -> "Record", "arguments" -> <| "x" -> ToString @ id |> |> ] |>
            ][ "StatusCode" ]
        ];
        { run @ None, run @ Null, run @ 1, ran }
    ],
    { 202, 202, 200, { "1" } },
    SameTest -> MatchQ,
    TestID   -> "CloudHandler-RequestWithoutId-NotEvaluated"
]

(* A message that is neither a request, a notification nor a response gets a 400. *)
VerificationTest[
    cloudStatus /@ {
        <| "Body" -> "{\"jsonrpc\":\"2.0\",\"id\":7,\"method\":null}" |>,
        <| "Body" -> "{\"jsonrpc\":\"2.0\",\"id\":8,\"method\":[\"ping\"]}" |>,
        <| "Body" -> "{\"jsonrpc\":\"2.0\",\"id\":9}" |>,
        <| "Body" -> "{\"jsonrpc\":\"2.0\",\"id\":\"r\",\"result\":{}}" |>
    },
    { 400, 400, 400, 202 },
    SameTest -> MatchQ,
    TestID   -> "CloudHandler-InvalidMessage-400"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*MCP-Apps capability round-trip*)

(* initialize with the UI extension advertises the same extension back. *)
VerificationTest[
    cloudBodyJSON[ cloudRun @ <| "Body" -> cloudInitBodyUI |> ][ "result", "capabilities", "extensions" ],
    KeyValuePattern[ "io.modelcontextprotocol/ui" -> _ ],
    SameTest -> MatchQ,
    TestID   -> "CloudHandler-InitUI-AdvertisesExtension"
]

(* ...and returns an Mcp-Session-Id whose feature bitfield decodes to {"MCPApps"}. Captures the session
   ID for the tools/resources tests below. *)
VerificationTest[
    uiInitResp  = cloudRun @ <| "Body" -> cloudInitBodyUI |>;
    uiSessionID = cloudSessionID @ uiInitResp;
    cloudDecode @ uiSessionID,
    { "MCPApps" },
    SameTest -> MatchQ,
    TestID   -> "CloudHandler-InitUI-SessionIDDecodesMCPApps"
]

(* initialize without the UI extension yields a session ID decoding to no features. *)
VerificationTest[
    noUiInitResp  = cloudRun @ <| "Body" -> cloudInitBodyNoUI |>;
    noUiSessionID = cloudSessionID @ noUiInitResp;
    cloudDecode @ noUiSessionID,
    { },
    SameTest -> MatchQ,
    TestID   -> "CloudHandler-InitNoUI-SessionIDDecodesEmpty"
]

(* With the UI session ID, tools/list attaches _meta.ui to the UI-associated tool. *)
VerificationTest[
    SelectFirst[
        cloudBodyJSON[
            cloudRun @ <|
                "Body"    -> cloudBody[ "tools/list", 1 ],
                "Headers" -> <| "Accept" -> "application/json", "Mcp-Session-Id" -> uiSessionID |>
            |>
        ][ "result", "tools" ],
        #[ "name" ] === "MCPAppsTest" &
    ],
    KeyValuePattern[ "_meta" -> KeyValuePattern[ "ui" -> KeyValuePattern[ "resourceUri" -> "ui://wolfram/mcp-apps-test" ] ] ],
    SameTest -> MatchQ,
    TestID   -> "CloudHandler-ToolsList-UISessionHasMeta"
]

(* With the no-feature session ID, tools/list carries no _meta. *)
VerificationTest[
    KeyExistsQ[
        SelectFirst[
            cloudBodyJSON[
                cloudRun @ <|
                    "Body"    -> cloudBody[ "tools/list", 1 ],
                    "Headers" -> <| "Accept" -> "application/json", "Mcp-Session-Id" -> noUiSessionID |>
                |>
            ][ "result", "tools" ],
            #[ "name" ] === "MCPAppsTest" &
        ],
        "_meta"
    ],
    False,
    SameTest -> MatchQ,
    TestID   -> "CloudHandler-ToolsList-NoFeatureSessionNoMeta"
]

(* With no Mcp-Session-Id header at all, UI is off (no _meta). *)
VerificationTest[
    KeyExistsQ[
        SelectFirst[
            cloudBodyJSON[ cloudRun @ <| "Body" -> cloudBody[ "tools/list", 1 ] |> ][ "result", "tools" ],
            #[ "name" ] === "MCPAppsTest" &
        ],
        "_meta"
    ],
    False,
    SameTest -> MatchQ,
    TestID   -> "CloudHandler-ToolsList-NoSessionNoMeta"
]

(* A malformed / wrong-version session ID fails closed: UI stays off. *)
VerificationTest[
    KeyExistsQ[
        SelectFirst[
            cloudBodyJSON[
                cloudRun @ <|
                    "Body"    -> cloudBody[ "tools/list", 1 ],
                    "Headers" -> <| "Accept" -> "application/json", "Mcp-Session-Id" -> "2:1:whatever" |>
                |>
            ][ "result", "tools" ],
            #[ "name" ] === "MCPAppsTest" &
        ],
        "_meta"
    ],
    False,
    SameTest -> MatchQ,
    TestID   -> "CloudHandler-ToolsList-MalformedSessionUIOff"
]

(* With the UI session ID, resources/list enumerates the UI registry. *)
VerificationTest[
    cloudBodyJSON[
        cloudRun @ <|
            "Body"    -> cloudBody[ "resources/list", 2 ],
            "Headers" -> <| "Accept" -> "application/json", "Mcp-Session-Id" -> uiSessionID |>
        |>
    ][ "result", "resources" ],
    { __Association },
    SameTest -> MatchQ,
    TestID   -> "CloudHandler-ResourcesList-UISessionEnumerates"
]

(* Without UI, resources/list is empty. *)
VerificationTest[
    cloudBodyJSON[ cloudRun @ <| "Body" -> cloudBody[ "resources/list", 2 ] |> ][ "result", "resources" ],
    { },
    SameTest -> MatchQ,
    TestID   -> "CloudHandler-ResourcesList-NoSessionEmpty"
]

(* With the UI session ID, resources/read returns the app HTML for a registered URI. *)
VerificationTest[
    cloudBodyJSON[
        cloudRun @ <|
            "Body"    -> cloudBody[ "resources/read", 3, <| "uri" -> "ui://wolfram/mcp-apps-test" |> ],
            "Headers" -> <| "Accept" -> "application/json", "Mcp-Session-Id" -> uiSessionID |>
        |>
    ][ "result", "contents" ],
    { KeyValuePattern[ { "uri" -> "ui://wolfram/mcp-apps-test", "text" -> _String } ] },
    SameTest -> MatchQ,
    TestID   -> "CloudHandler-ResourcesRead-UISessionReturnsHTML"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Modern protocol (2026-07-28)*)

$cloudUICapabilities = <| "extensions" -> <| "io.modelcontextprotocol/ui" -> <| "mimeTypes" -> { "text/html;profile=mcp-app" } |> |> |>;

(* A modern request: the per-request _meta fields in the body, and the standard headers that mirror the body. The
   header overrides replace headers, or remove them when Missing[ ]. *)
cloudModernRequest[ method_, params_: <| |>, headerOverrides_: <| |>, caps_: <| |> ] := <|
    "Body" -> cloudBody[
        method,
        1,
        <|
            params,
            "_meta" -> <|
                "io.modelcontextprotocol/protocolVersion"    -> "2026-07-28",
                "io.modelcontextprotocol/clientCapabilities" -> caps,
                "io.modelcontextprotocol/clientInfo"         -> <| "name" -> "test-client", "version" -> "1.0.0" |>
            |>
        |>
    ],
    "Headers" -> DeleteMissing @ <|
        "Accept"               -> "application/json, text/event-stream",
        "MCP-Protocol-Version" -> "2026-07-28",
        "Mcp-Method"           -> method,
        Replace[ params, { KeyValuePattern[ "name" -> n_ ] :> ("Mcp-Name" -> n), KeyValuePattern[ "uri" -> u_ ] :> ("Mcp-Name" -> u), _ :> Nothing } ],
        headerOverrides
    |>
|>;

cloudModernRun[ args___ ] := cloudRun @ cloudModernRequest @ args;

cloudModernError[ args___ ] := With[ { resp = cloudModernRun @ args }, { resp[ "StatusCode" ], cloudBodyJSON[ resp ][ "error", "code" ] } ];

(* server/discover needs no initialize: it reports the supported versions (modern first), the server's capabilities
   (no listChanged, since no list-changed notifications are sent, and the MCP Apps extension, which is enabled by
   default, even though this request doesn't declare it), and the server's identity in _meta, with caching hints. *)
VerificationTest[
    With[ { resp = cloudModernRun[ "server/discover" ] },
        { resp[ "StatusCode" ], cloudBodyJSON[ resp ][ "result" ], cloudSessionID @ resp }
    ],
    {
        200,
        KeyValuePattern @ {
            "resultType"        -> "complete",
            "supportedVersions" -> { "2026-07-28", "2025-11-25", "2025-06-18", "2025-03-26", "2024-11-05" },
            "capabilities"      -> <| "prompts" -> <| |>, "tools" -> <| |>, "extensions" -> <| "io.modelcontextprotocol/ui" -> _ |> |>,
            "ttlMs"             -> _Integer? NonNegative,
            "cacheScope"        -> "private",
            "_meta"             -> <| "io.modelcontextprotocol/serverInfo" -> KeyValuePattern[ "name" -> cloudTestServer[ "Name" ] ] |>
        },
        _Missing
    },
    SameTest -> MatchQ,
    TestID   -> "CloudHandler-Modern-Discover"
]

VerificationTest[
    With[ { result = cloudBodyJSON[ cloudModernRun[ "tools/list" ] ][ "result" ] },
        { Lookup[ result[ "tools" ], "name" ], KeyTake[ result, { "resultType", "ttlMs", "cacheScope" } ] }
    ],
    { { "PrimeFinder", "MCPAppsTest" }, <| "resultType" -> "complete", "ttlMs" -> _Integer, "cacheScope" -> "private" |> },
    SameTest -> MatchQ,
    TestID   -> "CloudHandler-Modern-ToolsList"
]

(* A tools/call result is complete but not cacheable. *)
VerificationTest[
    cloudBodyJSON[ cloudModernRun[ "tools/call", <| "name" -> "PrimeFinder", "arguments" -> <| "n" -> 5 |> |> ] ][ "result" ],
    (KeyValuePattern @ {
        "resultType" -> "complete",
        "content"    -> { KeyValuePattern[ "text" -> "11" ] },
        "isError"    -> False,
        "_meta"      -> KeyValuePattern[ "io.modelcontextprotocol/serverInfo" -> _Association ]
    })? (FreeQ[ #, "ttlMs" ] &),
    SameTest -> MatchQ,
    TestID   -> "CloudHandler-Modern-ToolsCall"
]

(* An Mcp-Name value can be Base64-encoded. *)
VerificationTest[
    cloudModernRun[
        "tools/call",
        <| "name" -> "PrimeFinder", "arguments" -> <| "n" -> 5 |> |>,
        <| "Mcp-Name" -> "=?base64?" <> BaseEncode @ StringToByteArray[ "PrimeFinder" ] <> "?=" |>
    ][ "StatusCode" ],
    200,
    SameTest -> MatchQ,
    TestID   -> "CloudHandler-Modern-MCPNameBase64"
]

(* With the UI extension in the request's client capabilities, UI support is on for that request only, without a
   session ID. *)
VerificationTest[
    {
        SelectFirst[ cloudBodyJSON[ cloudModernRun[ "tools/list", <| |>, <| |>, $cloudUICapabilities ] ][ "result", "tools" ], #[ "name" ] === "MCPAppsTest" & ],
        KeyExistsQ[ SelectFirst[ cloudBodyJSON[ cloudModernRun[ "tools/list" ] ][ "result", "tools" ], #[ "name" ] === "MCPAppsTest" & ], "_meta" ]
    },
    {
        KeyValuePattern[ "_meta" -> KeyValuePattern[ "ui" -> KeyValuePattern[ "resourceUri" -> "ui://wolfram/mcp-apps-test" ] ] ],
        False
    },
    SameTest -> MatchQ,
    TestID   -> "CloudHandler-Modern-UIFromCapabilities"
]

(* A session ID sent with a modern request is ignored. *)
VerificationTest[
    KeyExistsQ[
        SelectFirst[
            cloudBodyJSON[ cloudModernRun[ "tools/list", <| |>, <| "Mcp-Session-Id" -> uiSessionID |> ] ][ "result", "tools" ],
            #[ "name" ] === "MCPAppsTest" &
        ],
        "_meta"
    ],
    False,
    SameTest -> MatchQ,
    TestID   -> "CloudHandler-Modern-SessionIDIgnored"
]

VerificationTest[
    cloudBodyJSON[
        cloudModernRun[ "resources/read", <| "uri" -> "ui://wolfram/mcp-apps-test" |>, <| |>, $cloudUICapabilities ]
    ][ "result" ],
    KeyValuePattern @ { "resultType" -> "complete", "contents" -> { KeyValuePattern[ "text" -> _String ] }, "cacheScope" -> "private" },
    SameTest -> MatchQ,
    TestID   -> "CloudHandler-Modern-ResourcesRead"
]

(* The standard headers must be present and match the body -> otherwise 400 with HeaderMismatch. *)
VerificationTest[
    {
        cloudModernError[ "tools/list", <| |>, <| "Mcp-Method" -> Missing[ ] |> ],
        cloudModernError[ "tools/list", <| |>, <| "Mcp-Method" -> "prompts/list" |> ],
        cloudModernError[ "tools/list", <| |>, <| "MCP-Protocol-Version" -> Missing[ ] |> ],
        cloudModernError[ "tools/list", <| |>, <| "MCP-Protocol-Version" -> "2025-11-25" |> ],
        cloudModernError[ "tools/call", <| "name" -> "PrimeFinder" |>, <| "Mcp-Name" -> Missing[ ] |> ],
        cloudModernError[ "tools/call", <| "name" -> "PrimeFinder" |>, <| "Mcp-Name" -> "MCPAppsTest" |> ],
        cloudModernError[ "tools/call", <| "name" -> "PrimeFinder" |>, <| "Mcp-Name" -> "=?base64?not base64?=" |> ],
        (* Only Mcp-Name may be Base64-encoded: *)
        cloudModernError[ "tools/list", <| |>, <| "Mcp-Method" -> "=?base64?" <> BaseEncode @ StringToByteArray[ "tools/list" ] <> "?=" |> ]
    },
    ConstantArray[ { 400, -32020 }, 8 ],
    SameTest -> MatchQ,
    TestID   -> "CloudHandler-Modern-HeaderMismatch"
]

(* A modern header with a legacy version in the body's _meta is a header mismatch (not an unsupported version). *)
VerificationTest[
    With[ { resp = cloudRun @ <|
            "Body"    -> cloudBody[ "tools/list", 1, <| "_meta" -> <|
                "io.modelcontextprotocol/protocolVersion"    -> "2025-11-25",
                "io.modelcontextprotocol/clientCapabilities" -> <| |>
            |> |> ],
            "Headers" -> <| "Accept" -> "application/json", "MCP-Protocol-Version" -> "2026-07-28", "Mcp-Method" -> "tools/list" |>
        |> },
        { resp[ "StatusCode" ], cloudBodyJSON[ resp ][ "error", "code" ] }
    ],
    { 400, -32020 },
    SameTest -> MatchQ,
    TestID   -> "CloudHandler-Modern-LegacyBodyVersionMismatch"
]

(* Missing required _meta fields -> 400 with Invalid params, including a modern header with no _meta in the body. *)
VerificationTest[
    {
        With[ { resp = cloudRun @ <|
                "Body"    -> cloudBody[ "tools/list", 1 ],
                "Headers" -> <| "Accept" -> "application/json", "MCP-Protocol-Version" -> "2026-07-28", "Mcp-Method" -> "tools/list" |>
            |> },
            { resp[ "StatusCode" ], cloudBodyJSON[ resp ][ "error", "code" ] }
        ],
        With[ { resp = cloudRun @ <|
                "Body"    -> cloudBody[ "tools/list", 1, <| "_meta" -> <| "io.modelcontextprotocol/protocolVersion" -> "2026-07-28" |> |> ],
                "Headers" -> <| "Accept" -> "application/json", "MCP-Protocol-Version" -> "2026-07-28", "Mcp-Method" -> "tools/list" |>
            |> },
            { resp[ "StatusCode" ], cloudBodyJSON[ resp ][ "error", "code" ] }
        ]
    },
    { { 400, -32602 }, { 400, -32602 } },
    SameTest -> MatchQ,
    TestID   -> "CloudHandler-Modern-MissingMeta"
]

(* A version the server does not support -> 400 with UnsupportedProtocolVersionError. *)
VerificationTest[
    With[ { resp = cloudRun @ <|
            "Body"    -> cloudBody[ "tools/list", 1, <| "_meta" -> <|
                "io.modelcontextprotocol/protocolVersion"    -> "2099-01-01",
                "io.modelcontextprotocol/clientCapabilities" -> <| |>
            |> |> ],
            "Headers" -> <| "Accept" -> "application/json", "MCP-Protocol-Version" -> "2099-01-01", "Mcp-Method" -> "tools/list" |>
        |> },
        { resp[ "StatusCode" ], cloudBodyJSON[ resp ][ "error" ] }
    ],
    { 400, KeyValuePattern @ { "code" -> -32022, "data" -> KeyValuePattern[ "requested" -> "2099-01-01" ] } },
    SameTest -> MatchQ,
    TestID   -> "CloudHandler-Modern-UnsupportedVersion"
]

(* A method the server does not implement -> 404 with Method not found (legacy requests keep getting a 200). *)
VerificationTest[
    Quiet @ cloudModernError[ "no/suchMethod" ],
    { 404, -32601 },
    SameTest -> MatchQ,
    TestID   -> "CloudHandler-Modern-UnknownMethod-404"
]

(* Notifications carry no per-request _meta fields and are accepted with a modern header. *)
VerificationTest[
    cloudStatus @ <|
        "Body"    -> cloudBody[ "notifications/cancelled", None, <| "requestId" -> 1 |> ],
        "Headers" -> <| "Accept" -> "application/json", "MCP-Protocol-Version" -> "2026-07-28", "Mcp-Method" -> "notifications/cancelled" |>
    |>,
    202,
    SameTest -> MatchQ,
    TestID   -> "CloudHandler-Modern-Notification-202"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Error handling*)

(* A dispatch/tool failure is reported in-band as JSON-RPC -32603 within a 200 (not a raw Failure and
   not a 500). A tools/call with no tool name makes evaluateTool throw an internal failure, which the
   inner catchAlways converts to the -32603 response. *)
VerificationTest[
    With[ { resp = Quiet @ cloudRun @ <| "Body" -> cloudBody[ "tools/call", 5, <| "arguments" -> <| |> |> ] |> },
        { resp[ "StatusCode" ], cloudBodyJSON[ resp ][ "error", "code" ] }
    ],
    { 200, -32603 },
    SameTest -> MatchQ,
    TestID   -> "CloudHandler-ToolFailure-32603In200"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*CloudDeployMCPServer (server embedding & deployment)*)

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Export & message wiring*)

VerificationTest[
    MemberQ[ Wolfram`AgentTools`$AgentToolsProtectedNames, "Wolfram`AgentTools`CloudDeployMCPServer" ],
    True,
    SameTest -> MatchQ,
    TestID   -> "CloudDeploy-Export-Protected"
]

VerificationTest[
    MatchQ[ DownValues @ Wolfram`AgentTools`CloudDeployMCPServer, { __ } ],
    True,
    SameTest -> MatchQ,
    TestID   -> "CloudDeploy-Export-HasDefinition"
]

(* The CloudDeployFailed message tag is registered (throwFailure requires it to exist). *)
VerificationTest[
    StringQ @ MessageName[ Wolfram`AgentTools`AgentTools, "CloudDeployFailed" ],
    True,
    SameTest -> MatchQ,
    TestID   -> "CloudDeploy-Message-CloudDeployFailedExists"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Fixtures*)

(* A helper referenced INSIDE the tool function, i.e. hidden behind LLMTool's NOENTRY flag. Its definition
   is only reconstructible in a bare cloud kernel if the NOENTRY-aware capture picks it up. *)
cloudEmbedHelper[ n_ ] := Prime[ n ] + 1000;

(* A fully self-contained custom server: an anonymous pure-function tool closing over cloudEmbedHelper,
   with no built-in/paclet/Chatbook dependency. *)
cloudEmbedServer = Wolfram`AgentTools`MCPServerObject[ <|
    "Location"     -> "BuiltIn",
    "LLMEvaluator" -> <| "Tools" -> {
        LLMTool[ "PrimePlus", { "n" -> "Integer" }, cloudEmbedHelper[ #n ] & ]
    } |>
|> ];

(* The definition-bearing Delayed[...] payloads the deploy helper produces. The second argument pins the
   cloud-paclet availability explicitly (False -> heavy dev-bundling payload, True -> light payload that
   relies on a cloud-installed paclet), so these fixtures are deterministic regardless of the test
   session's cloud connection state. Building the heavy one runs the full NOENTRY-aware /
   internal-contexts capture over the RunCloudMCPServer dependency tree. *)
cloudEmbedPayload      = Wolfram`AgentTools`Server`Cloud`Private`cloudMCPServerPayload[ cloudEmbedServer, False ];
cloudEmbedPayloadLight = Wolfram`AgentTools`Server`Cloud`Private`cloudMCPServerPayload[ cloudEmbedServer, True ];

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Cloud paclet availability detection*)
(* The payload builders skip the heavy definition bundling when the connected cloud account has
   Wolfram/AgentTools >= $cloudSupportPacletVersion installed. These tests exercise the detection layer
   offline: the CloudEvaluate lookup is isolated in fetchAgentToolsCloudVersion, which is Blocked with
   mock results, so no test here requires (or touches) a cloud connection. *)

(* The compatibility floor is a well-formed version string. *)
VerificationTest[
    StringMatchQ[
        Wolfram`AgentTools`Server`Cloud`Private`$cloudSupportPacletVersion,
        (DigitCharacter.. ~~ ".").. ~~ DigitCharacter..
    ],
    True,
    SameTest -> MatchQ,
    TestID   -> "CloudSupportPacletVersion-IsVersionString"
]

(* Invariant: the floor must not exceed the local paclet version -- otherwise no released paclet could
   ever satisfy it and the light path would reference entry points that exist nowhere. *)
VerificationTest[
    With[ { v = Wolfram`AgentTools`Server`Cloud`Private`$cloudSupportPacletVersion },
        v === Wolfram`AgentTools`Common`$pacletVersion ||
            TrueQ @ PacletNewerQ[ Wolfram`AgentTools`Common`$pacletVersion, v ]
    ],
    True,
    SameTest -> MatchQ,
    TestID   -> "CloudSupportPacletVersion-NotAheadOfLocal"
]

(* Not connected: no cloud lookup is attempted (fetch is Blocked to a counter that must stay 0). *)
VerificationTest[
    Module[ { count = 0 },
        Block[ { Wolfram`AgentTools`Server`Cloud`Private`fetchAgentToolsCloudVersion },
            Wolfram`AgentTools`Server`Cloud`Private`fetchAgentToolsCloudVersion[ ] := ( count++; "9.9.9" );
            {
                Wolfram`AgentTools`Server`Cloud`Private`agentToolsCloudVersion[ False, None, "test-base" ],
                count
            }
        ]
    ],
    { Missing[ "NotConnected" ], 0 },
    SameTest -> MatchQ,
    TestID   -> "AgentToolsCloudVersion-NotConnected"
]

(* A successful lookup is memoized on the (connected, user, cloud base) identity: the second call returns
   the cached version even though the mock now yields something else. The memo lands on
   agentToolsCloudVersion itself (not the Blocked fetch), so it is explicitly unset afterwards. *)
VerificationTest[
    WithCleanup[
        Block[ { Wolfram`AgentTools`Server`Cloud`Private`fetchAgentToolsCloudVersion },
            Wolfram`AgentTools`Server`Cloud`Private`fetchAgentToolsCloudVersion[ ] = "9.9.9";
            { Wolfram`AgentTools`Server`Cloud`Private`agentToolsCloudVersion[ True, "test-user", "test-base" ],
              Wolfram`AgentTools`Server`Cloud`Private`fetchAgentToolsCloudVersion[ ] = "8.8.8";
              Wolfram`AgentTools`Server`Cloud`Private`agentToolsCloudVersion[ True, "test-user", "test-base" ] }
        ],
        Quiet[ Wolfram`AgentTools`Server`Cloud`Private`agentToolsCloudVersion[ True, "test-user", "test-base" ] =. ]
    ],
    { "9.9.9", "9.9.9" },
    SameTest -> MatchQ,
    TestID   -> "AgentToolsCloudVersion-MemoizesSuccess"
]

(* An unsuccessful lookup is NOT cached: both calls hit the (failing) fetch, so a paclet installed
   mid-session is picked up by the next deploy. *)
VerificationTest[
    Module[ { count = 0 },
        Block[ { Wolfram`AgentTools`Server`Cloud`Private`fetchAgentToolsCloudVersion },
            Wolfram`AgentTools`Server`Cloud`Private`fetchAgentToolsCloudVersion[ ] := ( count++; $Failed );
            {
                Wolfram`AgentTools`Server`Cloud`Private`agentToolsCloudVersion[ True, "test-user-2", "test-base-2" ],
                Wolfram`AgentTools`Server`Cloud`Private`agentToolsCloudVersion[ True, "test-user-2", "test-base-2" ],
                count
            }
        ]
    ],
    { Missing[ "NotFound" ], Missing[ "NotFound" ], 2 },
    SameTest -> MatchQ,
    TestID   -> "AgentToolsCloudVersion-NoCacheOnFailure"
]

(* A version that is too old for the light payloads is returned but NOT cached, so updating the paclet in the
   cloud account mid-session is picked up by the next deploy. *)
VerificationTest[
    Module[ { count = 0 },
        Block[ { Wolfram`AgentTools`Server`Cloud`Private`fetchAgentToolsCloudVersion },
            Wolfram`AgentTools`Server`Cloud`Private`fetchAgentToolsCloudVersion[ ] := ( count++; "0.0.1" );
            {
                Wolfram`AgentTools`Server`Cloud`Private`agentToolsCloudVersion[ True, "test-user-3", "test-base-3" ],
                Wolfram`AgentTools`Server`Cloud`Private`agentToolsCloudVersion[ True, "test-user-3", "test-base-3" ],
                count
            }
        ]
    ],
    { "0.0.1", "0.0.1", 2 },
    SameTest -> MatchQ,
    TestID   -> "AgentToolsCloudVersion-NoCacheWhenTooOld"
]

(* Version gate: the floor itself and anything newer pass; anything older or Missing fails closed. The
   "2.1.8" case guards the numeric (not lexicographic) component compare: 40 > 8. *)
VerificationTest[
    Wolfram`AgentTools`Server`Cloud`Private`cloudAgentToolsAvailableQ /@ {
        Wolfram`AgentTools`Server`Cloud`Private`$cloudSupportPacletVersion,
        "99.0.0",
        "2.1.8",
        "0.0.1",
        Missing[ "NotConnected" ],
        Missing[ "NotFound" ]
    },
    { True, True, False, False, False, False },
    SameTest -> MatchQ,
    TestID   -> "CloudAgentToolsAvailableQ-VersionGate"
]

(* The no-argument form feeds the detected version through the gate. *)
VerificationTest[
    Block[ { Wolfram`AgentTools`Server`Cloud`Private`agentToolsCloudVersion },
        Wolfram`AgentTools`Server`Cloud`Private`agentToolsCloudVersion[ ] = "99.0.0";
        Wolfram`AgentTools`Server`Cloud`Private`cloudAgentToolsAvailableQ[ ]
    ],
    True,
    SameTest -> MatchQ,
    TestID   -> "CloudAgentToolsAvailableQ-UsesDetectedVersion"
]

VerificationTest[
    Block[ { Wolfram`AgentTools`Server`Cloud`Private`agentToolsCloudVersion },
        Wolfram`AgentTools`Server`Cloud`Private`agentToolsCloudVersion[ ] = Missing[ "NotFound" ];
        Wolfram`AgentTools`Server`Cloud`Private`cloudAgentToolsAvailableQ[ ]
    ],
    False,
    SameTest -> MatchQ,
    TestID   -> "CloudAgentToolsAvailableQ-FailsClosedOnMissing"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*deAgentToolsInternalContexts (dev-bundling bridge)*)

(* Removes every Wolfram`AgentTools`* entry so those definitions can be captured rather than stripped. *)
VerificationTest[
    FreeQ[
        Wolfram`AgentTools`Server`Cloud`Private`deAgentToolsInternalContexts[ ],
        _String? (StringStartsQ[ "Wolfram`AgentTools`" ])
    ],
    True,
    SameTest -> MatchQ,
    TestID   -> "DeAgentToolsInternalContexts-RemovesAgentTools"
]

(* Leaves the other internal contexts (e.g. Wolfram`Chatbook`*, which stays internal and is installed at
   cold start rather than bundled) intact -- only the AgentTools entries are dropped. *)
VerificationTest[
    With[
        {
            stripped  = Wolfram`AgentTools`Server`Cloud`Private`deAgentToolsInternalContexts[ ],
            agentToolEntries = Select[ Language`$InternalContexts, StringQ[ # ] && StringStartsQ[ #, "Wolfram`AgentTools`" ] & ]
        },
        {
            Complement[ Language`$InternalContexts, stripped ] === agentToolEntries,
            SubsetQ[ Language`$InternalContexts, stripped ]
        }
    ],
    { True, True },
    SameTest -> MatchQ,
    TestID   -> "DeAgentToolsInternalContexts-KeepsOthers"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*cloudMCPServerPayload (definition-bearing payload)*)

(* The payload is a held Delayed[...] -- the handler is NOT evaluated at build time. *)
VerificationTest[
    Head @ cloudEmbedPayload,
    Delayed,
    SameTest -> MatchQ,
    TestID   -> "CloudMCPServerPayload-IsDelayed"
]

(* The NOENTRY-hidden helper's definition is captured (flag-based blocking overcome). *)
VerificationTest[
    ! FreeQ[ cloudEmbedPayload, cloudEmbedHelper ],
    True,
    SameTest -> MatchQ,
    TestID   -> "CloudMCPServerPayload-CapturesNoEntryHelper"
]

(* The AgentTools handler tree is captured (context-based stripping overcome by the dev bridge). *)
VerificationTest[
    ! FreeQ[ cloudEmbedPayload, Wolfram`AgentTools`Server`Cloud`Private`runCloudMCPServer ],
    True,
    SameTest -> MatchQ,
    TestID   -> "CloudMCPServerPayload-CapturesHandler"
]

(* The gathered definitions are injected via Language`ExtendedFullDefinition[ ] = defs, so the cloud
   kernel restores them on each request. *)
VerificationTest[
    ! FreeQ[ cloudEmbedPayload, HoldPattern[ Language`ExtendedFullDefinition[ ] = _ ] ],
    True,
    SameTest -> MatchQ,
    TestID   -> "CloudMCPServerPayload-HasEFDInjection"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*cloudMCPServerPayload (light payload, cloud paclet available)*)
(* When the cloud account has a usable AgentTools paclet, the payload skips the dev-bundling bridge:
   AgentTools's own definitions stay stripped and are resolved in the cloud by loading the installed
   paclet, while the user's NOENTRY-hidden tool functions are still captured. *)

VerificationTest[
    Head @ cloudEmbedPayloadLight,
    Delayed,
    SameTest -> MatchQ,
    TestID   -> "CloudMCPServerPayloadLight-IsDelayed"
]

(* The NOENTRY-hidden helper is still captured -- mechanism 2 applies to user functions regardless of
   where AgentTools comes from. *)
VerificationTest[
    ! FreeQ[ cloudEmbedPayloadLight, cloudEmbedHelper ],
    True,
    SameTest -> MatchQ,
    TestID   -> "CloudMCPServerPayloadLight-CapturesNoEntryHelper"
]

(* AgentTools's own definition tree is NOT bundled (the private handler symbol only occurs in the payload
   via captured definitions, never as a call). *)
VerificationTest[
    FreeQ[ cloudEmbedPayloadLight, Wolfram`AgentTools`Server`Cloud`Private`runCloudMCPServer ],
    True,
    SameTest -> MatchQ,
    TestID   -> "CloudMCPServerPayloadLight-DoesNotBundleAgentTools"
]

(* The deployed expression loads the installed paclet before running the handler. *)
VerificationTest[
    ! FreeQ[ cloudEmbedPayloadLight, HoldPattern @ Needs[ "Wolfram`AgentTools`" -> None ] ],
    True,
    SameTest -> MatchQ,
    TestID   -> "CloudMCPServerPayloadLight-LoadsPaclet"
]

(* The user definitions still ride along via the ExtendedFullDefinition injection. *)
VerificationTest[
    ! FreeQ[ cloudEmbedPayloadLight, HoldPattern[ Language`ExtendedFullDefinition[ ] = _ ] ],
    True,
    SameTest -> MatchQ,
    TestID   -> "CloudMCPServerPayloadLight-HasEFDInjection"
]

(* The point of the light path: the payload is orders of magnitude smaller than the bundled one. *)
VerificationTest[
    ByteCount @ cloudEmbedPayloadLight < ByteCount @ cloudEmbedPayload / 100,
    True,
    SameTest -> MatchQ,
    TestID   -> "CloudMCPServerPayloadLight-IsSmall"
]

(* The single-argument form dispatches on the detected availability. *)
VerificationTest[
    Block[ { Wolfram`AgentTools`Server`Cloud`Private`cloudAgentToolsAvailableQ },
        Wolfram`AgentTools`Server`Cloud`Private`cloudAgentToolsAvailableQ[ ] = True;
        FreeQ[
            Wolfram`AgentTools`Server`Cloud`Private`cloudMCPServerPayload @ cloudEmbedServer,
            Wolfram`AgentTools`Server`Cloud`Private`runCloudMCPServer
        ]
    ],
    True,
    SameTest -> MatchQ,
    TestID   -> "CloudMCPServerPayload-DispatchesLightWhenAvailable"
]

VerificationTest[
    Block[ { Wolfram`AgentTools`Server`Cloud`Private`cloudAgentToolsAvailableQ },
        Wolfram`AgentTools`Server`Cloud`Private`cloudAgentToolsAvailableQ[ ] = False;
        ! FreeQ[
            Wolfram`AgentTools`Server`Cloud`Private`cloudMCPServerPayload @ cloudEmbedServer,
            Wolfram`AgentTools`Server`Cloud`Private`runCloudMCPServer
        ]
    ],
    True,
    SameTest -> MatchQ,
    TestID   -> "CloudMCPServerPayload-DispatchesHeavyWhenUnavailable"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*withCapturableAgentToolsDefinitions (MX-load parity)*)
(* When the paclet is loaded from its MX file, every top-level Wolfram`AgentTools` symbol carries
   ReadProtected, which makes Language`ExtendedFullDefinition silently skip its definitions. These tests
   simulate that state in a source-loaded kernel (and are no-ops on the attributes when running against
   an MX build, where ReadProtected is already set) to verify the capture still works. *)

(* The handler tree is captured even when RunCloudMCPServer is ReadProtected (the MX-load condition
   that previously produced an empty AgentTools capture and a broken deployed endpoint). *)
VerificationTest[
    Module[ { attrs, payload },
        attrs = Attributes @ Wolfram`AgentTools`RunCloudMCPServer;
        WithCleanup[
            Unprotect[ "Wolfram`AgentTools`RunCloudMCPServer" ];
            SetAttributes[ "Wolfram`AgentTools`RunCloudMCPServer", ReadProtected ]
            ,
            payload = Wolfram`AgentTools`Server`Cloud`Private`cloudMCPServerPayload[ cloudEmbedServer, False ];
            ! FreeQ[ payload, Wolfram`AgentTools`Server`Cloud`Private`runCloudMCPServer ]
            ,
            ClearAttributes[ "Wolfram`AgentTools`RunCloudMCPServer", { Protected, ReadProtected } ];
            SetAttributes[ "Wolfram`AgentTools`RunCloudMCPServer", attrs ]
        ]
    ],
    True,
    SameTest -> MatchQ,
    TestID   -> "CloudMCPServerPayload-CapturesHandlerWhenReadProtected"
]

(* The temporary attribute changes are restored after the payload is built. *)
VerificationTest[
    Module[ { before, after },
        before = Attributes @ Wolfram`AgentTools`RunCloudMCPServer;
        Wolfram`AgentTools`Server`Cloud`Private`cloudMCPServerPayload[ cloudEmbedServer, False ];
        after = Attributes @ Wolfram`AgentTools`RunCloudMCPServer;
        after === before
    ],
    True,
    SameTest -> MatchQ,
    TestID   -> "CloudMCPServerPayload-RestoresAttributes"
]

(* Unit-level check on a subcontext symbol: ReadProtected blocks the gather outside the wrapper, the
   wrapper makes it capturable, and afterwards the symbol is ReadProtected again but NOT Protected
   (the restore re-protects only the previously protected subset). *)
Wolfram`AgentTools`TestScratch`readProtectedProbe[ n_ ] := n + 1;
SetAttributes[ Wolfram`AgentTools`TestScratch`readProtectedProbe, ReadProtected ];

VerificationTest[
    {
        Length @ Language`ExtendedFullDefinition @ Hold @ Wolfram`AgentTools`TestScratch`readProtectedProbe,
        Wolfram`AgentTools`Server`Cloud`Private`withCapturableAgentToolsDefinitions[
            Length @ Language`ExtendedFullDefinition @ Hold @ Wolfram`AgentTools`TestScratch`readProtectedProbe
        ],
        Attributes @ Wolfram`AgentTools`TestScratch`readProtectedProbe
    },
    { 0, _Integer? Positive, { ReadProtected } },
    SameTest -> MatchQ,
    TestID   -> "WithCapturableAgentToolsDefinitions-SubcontextProbe"
]

(* Cleanup: remove the probe so it does not leak into other tests. *)
VerificationTest[
    (
        ClearAttributes[ Wolfram`AgentTools`TestScratch`readProtectedProbe, ReadProtected ];
        Remove[ Wolfram`AgentTools`TestScratch`readProtectedProbe ];
        Names[ "Wolfram`AgentTools`TestScratch`*" ]
    ),
    { },
    SameTest -> MatchQ,
    TestID   -> "WithCapturableAgentToolsDefinitions-ProbeCleanup"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*removeLocalServerLocation (file-backed custom server -> in-memory)*)

(* A real file-backed custom server: CreateMCPServer persists it to disk, so its metadata carries
   "Location" -> File[...] pointing at the local deployment. This is the case the cloud deploy path must
   neutralize, since that file is absent in the (fresh, stateless) cloud kernel -- where it would be
   treated as a deleted server and fail validation. *)
cloudFileServerName = CreateUUID[ ];
cloudFileServer     = CreateMCPServer[
    cloudFileServerName,
    LLMConfiguration @ <| "Tools" -> { LLMTool[ "PrimePlusF", { "n" -> "Integer" }, Prime[ #n ] + 1000 & ] } |>
];

(* Sanity: the server really is file-backed (its Location is a File[...]). *)
VerificationTest[
    MatchQ[ cloudFileServer[ "Location" ], _File ],
    True,
    SameTest -> MatchQ,
    TestID   -> "CloudFileServer-IsFileBacked"
]

(* removeLocalServerLocation rebuilds it as a purely in-memory server: Location -> None, with the name and
   tools preserved (its "Data" is read locally, where the file still exists). *)
VerificationTest[
    With[ { m = Wolfram`AgentTools`Server`Cloud`Private`removeLocalServerLocation @ cloudFileServer },
        { m[ "Location" ], m[ "Name" ], MatchQ[ m[ "Tools" ], { _LLMTool } ] }
    ],
    { None, cloudFileServerName, True },
    SameTest -> MatchQ,
    TestID   -> "RemoveLocalServerLocation-StripsToNone"
]

(* The strip lives in cloudMCPServerPayload's guard clause, so BOTH deploy paths (CloudDeployMCPServer and
   the CloudDeploy directory bundle) route through it: the server embedded in the payload carries
   "Location" -> None, never the local File[...]. Detection is pinned (Block) so the single-argument form
   stays offline and deterministic here; the guard re-dispatches through it on both availability values,
   so exercising the heavy one suffices for the location strip. *)
VerificationTest[
    DeleteDuplicates @ Cases[
        Block[ { Wolfram`AgentTools`Server`Cloud`Private`cloudAgentToolsAvailableQ },
            Wolfram`AgentTools`Server`Cloud`Private`cloudAgentToolsAvailableQ[ ] = False;
            Wolfram`AgentTools`Server`Cloud`Private`cloudMCPServerPayload @ cloudFileServer
        ],
        HoldPattern[ Wolfram`AgentTools`RunCloudMCPServer[ Wolfram`AgentTools`MCPServerObject[ as_Association ] ] ] :>
            Lookup[ as, "Location" ],
        Infinity
    ],
    { None },
    SameTest -> MatchQ,
    TestID   -> "CloudMCPServerPayload-StripsFileLocation"
]

(* Clean up the on-disk server. *)
VerificationTest[
    DeleteObject @ cloudFileServer,
    Null,
    SameTest -> MatchQ,
    TestID   -> "CloudFileServer-Cleanup"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*injectServerDefinitions*)

(* An empty DefinitionList needs no injection: just the held handler call, no EFD assignment. *)
VerificationTest[
    With[
        { payload = Wolfram`AgentTools`Server`Cloud`Private`injectServerDefinitions[
            Language`DefinitionList[ ], cloudEmbedServer ] },
        { Head @ payload, FreeQ[ payload, Language`ExtendedFullDefinition ] }
    ],
    { Delayed, True },
    SameTest -> MatchQ,
    TestID   -> "InjectServerDefinitions-EmptyNoInjection"
]

(* A non-empty DefinitionList is injected ahead of the held handler call. *)
VerificationTest[
    With[
        { payload = Wolfram`AgentTools`Server`Cloud`Private`injectServerDefinitions[
            Language`DefinitionList[ HoldForm[ Global`someSym ] -> { } ], cloudEmbedServer ] },
        { Head @ payload, ! FreeQ[ payload, HoldPattern[ Language`ExtendedFullDefinition[ ] = _ ] ] }
    ],
    { Delayed, True },
    SameTest -> MatchQ,
    TestID   -> "InjectServerDefinitions-NonEmptyInjects"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*injectLightServerDefinitions*)

(* An empty DefinitionList (no custom tool functions) still loads the paclet, but injects nothing. *)
VerificationTest[
    With[
        { payload = Wolfram`AgentTools`Server`Cloud`Private`injectLightServerDefinitions[
            Language`DefinitionList[ ], cloudEmbedServer ] },
        {
            Head @ payload,
            FreeQ[ payload, Language`ExtendedFullDefinition ],
            ! FreeQ[ payload, HoldPattern @ Needs[ "Wolfram`AgentTools`" -> None ] ]
        }
    ],
    { Delayed, True, True },
    SameTest -> MatchQ,
    TestID   -> "InjectLightServerDefinitions-EmptyNoInjection"
]

(* A non-empty DefinitionList is injected after the paclet load and ahead of the held handler call. *)
VerificationTest[
    With[
        { payload = Wolfram`AgentTools`Server`Cloud`Private`injectLightServerDefinitions[
            Language`DefinitionList[ HoldForm[ Global`someSym ] -> { } ], cloudEmbedServer ] },
        {
            Head @ payload,
            ! FreeQ[ payload, HoldPattern[ Language`ExtendedFullDefinition[ ] = _ ] ],
            ! FreeQ[ payload, HoldPattern @ Needs[ "Wolfram`AgentTools`" -> None ] ]
        }
    ],
    { Delayed, True, True },
    SameTest -> MatchQ,
    TestID   -> "InjectLightServerDefinitions-NonEmptyInjects"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*End-to-end deployment (cloud-gated)*)

(* Deploy the self-contained custom server to the real cloud and exercise it. Gated on $CloudConnected:
   when there is no cloud session (the usual CI case) the probe returns "no-cloud" and the test passes
   trivially; when connected it deploys via CloudDeployMCPServer, authenticates with a PermissionsKey via
   the ?_key= URL form, calls the NOENTRY-hidden tool (Prime[5] + 1000 = 1011), and cleans up. The deploy
   goes through the live cloud-paclet detection, so this confirms whichever payload it selects end to
   end: the heavy dev bundle when the account has no usable AgentTools paclet, or the light payload
   (installed paclet + captured custom tool function) when it does. *)
cloudDeployEndToEndProbe[ ] := If[ ! TrueQ @ $CloudConnected,
    "no-cloud",
    Module[ { key, obj, content },
        key = CreateUUID[ ];
        obj = Wolfram`AgentTools`CloudDeployMCPServer[
            cloudEmbedServer,
            "Claude/agenttools-cloud-test",
            Permissions -> { PermissionsKey[ key ] -> "Execute" }
        ];
        content = If[ MatchQ[ obj, _CloudObject ],
            Module[ { resp },
                resp = URLRead @ HTTPRequest[
                    First[ obj ] <> "?_key=" <> key,
                    <|
                        "Method"  -> "POST",
                        "Headers" -> <| "Content-Type" -> "application/json", "Accept" -> "application/json" |>,
                        "Body"    -> Developer`WriteRawJSONString @ <|
                            "jsonrpc" -> "2.0", "id" -> 1, "method" -> "tools/call",
                            "params"  -> <| "name" -> "PrimePlus", "arguments" -> <| "n" -> 5 |> |>
                        |>
                    |>
                ];
                Quiet @ Developer`ReadRawJSONString[ resp[ "Body" ] ][ "result", "content" ]
            ],
            obj
        ];
        Quiet[ DeleteObject @ obj; DeleteObject @ PermissionsKey @ key ];
        content
    ]
];

VerificationTest[
    cloudDeployEndToEndProbe[ ],
    "no-cloud" | { KeyValuePattern[ { "type" -> "text", "text" -> "1011" } ] },
    SameTest -> MatchQ,
    TestID   -> "CloudDeploy-Endpoint-EndToEnd"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Landing Page & Server Info (/api/info)*)

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Fixtures*)

(* A tool with an explicit DisplayName and Description, so the info projection's title/description fields
   are exercised (the plain 3-argument LLMTool below has neither). *)
cloudInfoGammaTool = LLMTool[ <|
    "Name"        -> "Gamma",
    "DisplayName" -> "Gamma Tool",
    "Description" -> "Computes a gamma value.",
    "Parameters"  -> { "n" -> <| "Interpreter" -> "Integer", "Help" -> "an integer", "Required" -> True |> },
    "Function"    -> Function[ Gamma[ #n ] ]
|> ];

(* An in-memory server (no disk persistence) with an explicit name and two tools -- one rich, one plain. *)
cloudInfoServer = Wolfram`AgentTools`MCPServerObject[ <|
    "Name"         -> "InfoRich",
    "Location"     -> "BuiltIn",
    "LLMEvaluator" -> <| "Tools" -> { cloudInfoGammaTool, LLMTool[ "Plain", { "x" -> "String" }, #x & ] } |>
|> ];

cloudInfoURL    = "https://www.wolframcloud.com/obj/user/dir/mcp";
cloudInfoResult = Wolfram`AgentTools`Server`Cloud`Private`cloudMCPServerInfo[ cloudInfoServer, cloudInfoURL ];

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*serverToolListData (shared tool-list construction)*)

(* An empty tool list yields no data (no side effects). *)
VerificationTest[
    Wolfram`AgentTools`Server`serverToolListData[ { } ],
    { },
    SameTest -> MatchQ,
    TestID   -> "ServerToolListData-Empty"
]

(* Builds the same disambiguated name set tools/list produces, from the server object directly. *)
VerificationTest[
    #[ "name" ] & /@ Wolfram`AgentTools`Server`serverToolListData[ cloudInfoServer ],
    { "Gamma", "Plain" },
    SameTest -> MatchQ,
    TestID   -> "ServerToolListData-Names"
]

(* Each entry is the full $toolList-shape association (carries inputSchema), i.e. the same construction
   tools/list uses -- not the trimmed public projection. *)
VerificationTest[
    With[ { data = Wolfram`AgentTools`Server`serverToolListData[ cloudInfoServer ] },
        MatchQ[ data, { __Association } ] && AllTrue[ data, KeyExistsQ[ #, "inputSchema" ] & ]
    ],
    True,
    SameTest -> MatchQ,
    TestID   -> "ServerToolListData-HasInputSchema"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*cloudInfoTool (public tool projection)*)

(* Projects a $toolList entry down to name/title/description, dropping inputSchema and annotations. *)
VerificationTest[
    Wolfram`AgentTools`Server`Cloud`Private`cloudInfoTool[
        <| "name" -> "X", "title" -> "T", "description" -> "D", "inputSchema" -> <| |>, "annotations" -> <| |> |>
    ],
    <| "name" -> "X", "title" -> "T", "description" -> "D" |>,
    SameTest -> MatchQ,
    TestID   -> "CloudInfoTool-Projects"
]

(* A tool with no title (DisplayName) omits the title field entirely. *)
VerificationTest[
    KeyExistsQ[
        Wolfram`AgentTools`Server`Cloud`Private`cloudInfoTool[
            <| "name" -> "X", "description" -> "D", "inputSchema" -> <| |> |>
        ],
        "title"
    ],
    False,
    SameTest -> MatchQ,
    TestID   -> "CloudInfoTool-NoTitle"
]

(* A missing description defaults to the empty string (never Missing in the JSON). *)
VerificationTest[
    Wolfram`AgentTools`Server`Cloud`Private`cloudInfoTool[ <| "name" -> "X" |> ],
    <| "name" -> "X", "description" -> "" |>,
    SameTest -> MatchQ,
    TestID   -> "CloudInfoTool-DescriptionDefault"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*cloudMCPServerInfo (/api/info payload)*)

(* The payload carries exactly name/version/url/tools -- no keys, permissions, or usage data leak. *)
VerificationTest[
    Sort @ Keys @ cloudInfoResult,
    { "name", "tools", "url", "version" },
    SameTest -> MatchQ,
    TestID   -> "CloudMCPServerInfo-Keys"
]

(* Name, version, and the deployer-supplied endpoint URL are carried through. *)
VerificationTest[
    { cloudInfoResult[ "name" ], cloudInfoResult[ "version" ], cloudInfoResult[ "url" ] },
    { "InfoRich", "1.0.0", cloudInfoURL },
    SameTest -> MatchQ,
    TestID   -> "CloudMCPServerInfo-NameVersionURL"
]

(* The tools list is the projected shape: the rich tool carries title + description, the plain tool
   carries only name + description. *)
VerificationTest[
    MatchQ[
        cloudInfoResult[ "tools" ],
        {
            KeyValuePattern[ { "name" -> "Gamma", "title" -> "Gamma Tool", "description" -> "Computes a gamma value." } ],
            KeyValuePattern[ { "name" -> "Plain" } ]
        }
    ],
    True,
    SameTest -> MatchQ,
    TestID   -> "CloudMCPServerInfo-Tools"
]

(* The plain tool has no title field. *)
VerificationTest[
    KeyExistsQ[ cloudInfoResult[ "tools" ][[ 2 ]], "title" ],
    False,
    SameTest -> MatchQ,
    TestID   -> "CloudMCPServerInfo-PlainToolNoTitle"
]

(* The public tool projection drops inputSchema -- /api/info advertises what tools are, not their schema. *)
VerificationTest[
    AnyTrue[ cloudInfoResult[ "tools" ], KeyExistsQ[ #, "inputSchema" ] & ],
    False,
    SameTest -> MatchQ,
    TestID   -> "CloudMCPServerInfo-NoInputSchema"
]

(* The whole payload is JSON-serializable (it is plain-data: strings, associations, and lists). *)
VerificationTest[
    StringQ @ Developer`WriteRawJSONString @ cloudInfoResult,
    True,
    SameTest -> MatchQ,
    TestID   -> "CloudMCPServerInfo-JSONSerializable"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Cloud assets (PacletInfo extension + landing page)*)

(* The Cloud asset directory is registered in PacletInfo.wl and resolves to a real directory. *)
VerificationTest[
    DirectoryQ @ PacletObject[ "Wolfram/AgentTools" ][ "AssetLocation", "Cloud" ],
    True,
    SameTest -> MatchQ,
    TestID   -> "CloudAssets-AssetLocationResolves"
]

(* The landing-page shell and its CSS/JS are all present under the asset directory. *)
VerificationTest[
    With[ { dir = PacletObject[ "Wolfram/AgentTools" ][ "AssetLocation", "Cloud" ] },
        AllTrue[
            { "index.html", FileNameJoin @ { "assets", "landing.css" }, FileNameJoin @ { "assets", "landing.js" } },
            FileExistsQ @ FileNameJoin @ { dir, # } &
        ]
    ],
    True,
    SameTest -> MatchQ,
    TestID   -> "CloudAssets-FilesExist"
]

(* index.html links its stylesheet/script and carries the containers the JS fills. *)
VerificationTest[
    With[ { html = Import[ FileNameJoin @ { PacletObject[ "Wolfram/AgentTools" ][ "AssetLocation", "Cloud" ], "index.html" }, "Text" ] },
        AllTrue[
            { "assets/landing.css", "assets/landing.js", "endpoint-url", "snippet-openai", "snippet-anthropic", "tools" },
            StringContainsQ[ html, # ] &
        ]
    ],
    True,
    SameTest -> MatchQ,
    TestID   -> "CloudAssets-IndexHTML-Content"
]

(* landing.js fetches /api/info, uses the <YOUR_KEY> placeholder, and builds the generic/OpenAI/Anthropic
   config shapes (bearer header, server_url, and the ?_key= URL form). *)
VerificationTest[
    With[ { js = Import[ FileNameJoin @ { PacletObject[ "Wolfram/AgentTools" ][ "AssetLocation", "Cloud" ], "assets", "landing.js" }, "Text" ] },
        AllTrue[
            { "api/info", "<YOUR_KEY>", "Bearer ", "server_url", "?_key=" },
            StringContainsQ[ js, # ] &
        ]
    ],
    True,
    SameTest -> MatchQ,
    TestID   -> "CloudAssets-LandingJS-Content"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Admin Page & Key Management (/api/admin)*)

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Fixtures*)

(* A fake (undeployed) deployment directory. Constructing a CloudObject from a URL touches no network, and
   FileNameJoin resolves siblings purely by string manipulation, so the sibling-resolution / dispatch /
   transport tests below run fully in-process. Actions that hit the cloud (Information / SetPermissions /
   DeleteObject) are exercised only by the cloud-gated end-to-end probe. *)
adminFakeBase = CloudObject[ "https://www.wolframcloud.com/obj/user/dir" ];

(* A mock request shaped like the association RunCloudAdminAPI reads: Method + UTF-8 BodyByteArray. *)
adminMockRequest[ opts_Association ] := <|
    "Method"        -> Lookup[ opts, "Method", "POST" ],
    "BodyByteArray" -> Replace[ Lookup[ opts, "Body", Missing[ ] ], s_String :> StringToByteArray @ s ]
|>;

adminRun[ opts_Association ] :=
    Wolfram`AgentTools`Server`Cloud`Private`runCloudAdminAPI[ adminFakeBase, adminMockRequest @ opts ];

adminStatus[ opts_Association ] := adminRun[ opts ][ "StatusCode" ];
adminBodyJSON[ resp_ ]          := Quiet @ Developer`ReadRawJSONString @ resp[ "Body" ];
adminActionBody[ assoc_ ]       := Developer`WriteRawJSONString @ assoc;

(* Directly dispatch an action against the fake base (only safe for actions that do not reach the cloud). *)
adminAction[ action_, params_: <| |> ] :=
    Wolfram`AgentTools`Server`Cloud`Private`cloudAdminAction[ adminFakeBase, action, params ];

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Deployment sibling resolution*)

(* /mcp and the key-label store resolve as siblings of the captured deployment base. *)
VerificationTest[
    First @ Wolfram`AgentTools`Server`Cloud`Private`adminMCPObject @ adminFakeBase,
    "https://www.wolframcloud.com/obj/user/dir/mcp",
    SameTest -> MatchQ,
    TestID   -> "Admin-MCPObject-Sibling"
]

VerificationTest[
    First @ Wolfram`AgentTools`Server`Cloud`Private`adminKeyLabelStore @ adminFakeBase,
    "https://www.wolframcloud.com/obj/user/dir/admin/keys.wxf",
    SameTest -> MatchQ,
    TestID   -> "Admin-KeyLabelStore-Sibling"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*validKeyStringQ*)

(* A well-formed UUID (as CreateUUID mints) is a revocable key. *)
VerificationTest[
    Wolfram`AgentTools`Server`Cloud`Private`validKeyStringQ @ CreateUUID[ ],
    True,
    SameTest -> MatchQ,
    TestID   -> "Admin-ValidKey-UUID"
]

(* A non-UUID string, a non-string, and a missing value are all rejected (guarding DeleteObject). *)
VerificationTest[
    Wolfram`AgentTools`Server`Cloud`Private`validKeyStringQ /@ { "not-a-uuid", "", 12345, Null },
    { False, False, False, False },
    SameTest -> MatchQ,
    TestID   -> "Admin-ValidKey-Rejects"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Action dispatch (no cloud)*)

(* An unrecognized action fails closed with ok -> False. *)
VerificationTest[
    adminAction[ "bogus", <| |> ],
    <| "ok" -> False, "error" -> "Unknown action: bogus" |>,
    SameTest -> MatchQ,
    TestID   -> "Admin-Action-Unknown"
]

(* A missing action (no "action" key) also fails closed. *)
VerificationTest[
    adminAction[ None, <| |> ],
    <| "ok" -> False, "error" -> "Unknown action: (none)" |>,
    SameTest -> MatchQ,
    TestID   -> "Admin-Action-NoAction"
]

(* revokeKey validates its key before any cloud call: a missing or malformed key is rejected in-process. *)
VerificationTest[
    { adminAction[ "revokeKey", <| |> ], adminAction[ "revokeKey", <| "key" -> "not-a-uuid" |> ] },
    { <| "ok" -> False, "error" -> "Missing or invalid key." |>, <| "ok" -> False, "error" -> "Missing or invalid key." |> },
    SameTest -> MatchQ,
    TestID   -> "Admin-Action-RevokeInvalidKey"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Response construction*)

(* A successful action is a 200; a client-side (ok -> False) result is a 400. *)
VerificationTest[
    {
        Wolfram`AgentTools`Server`Cloud`Private`adminActionResponse[ <| "ok" -> True, "keys" -> { } |> ][ "StatusCode" ],
        Wolfram`AgentTools`Server`Cloud`Private`adminActionResponse[ <| "ok" -> False, "error" -> "x" |> ][ "StatusCode" ]
    },
    { 200, 400 },
    SameTest -> MatchQ,
    TestID   -> "Admin-ActionResponse-StatusCodes"
]

(* The response is application/json and its body round-trips the data. *)
VerificationTest[
    With[ { resp = Wolfram`AgentTools`Server`Cloud`Private`adminJSONResponse[ <| "ok" -> True, "keys" -> { } |>, 200 ] },
        { resp[ "StatusCode" ], resp[ "ContentType" ], adminBodyJSON @ resp }
    ],
    { 200, "application/json", <| "ok" -> True, "keys" -> { } |> },
    SameTest -> MatchQ,
    TestID   -> "Admin-JSONResponse-Shape"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Transport (via the handler)*)

(* Only POST is dispatched; GET and DELETE are 405. *)
VerificationTest[
    { adminStatus @ <| "Method" -> "GET" |>, adminStatus @ <| "Method" -> "DELETE" |> },
    { 405, 405 },
    SameTest -> MatchQ,
    TestID   -> "Admin-Transport-MethodNotAllowed"
]

(* A non-JSON body is a 400. *)
VerificationTest[
    adminStatus @ <| "Body" -> "not json" |>,
    400,
    SameTest -> MatchQ,
    TestID   -> "Admin-Transport-MalformedBody"
]

(* A well-formed POST with an unrecognized action dispatches to a 400 JSON error (no cloud call). *)
VerificationTest[
    With[ { resp = adminRun @ <| "Body" -> adminActionBody @ <| "action" -> "bogus" |> |> },
        { resp[ "StatusCode" ], TrueQ @ adminBodyJSON[ resp ][ "ok" ] }
    ],
    { 400, False },
    SameTest -> MatchQ,
    TestID   -> "Admin-Transport-UnknownActionDispatch"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Cloud-file helpers*)

(* The generic cloud-WXF helpers are declared (Files.wl) and defined. *)
VerificationTest[
    {
        MatchQ[ DownValues @ Wolfram`AgentTools`Common`readCloudWXF, { __ } ],
        MatchQ[ DownValues @ Wolfram`AgentTools`Common`writeCloudWXF, { __ } ]
    },
    { True, True },
    SameTest -> MatchQ,
    TestID   -> "Admin-CloudWXFHelpers-Defined"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*cloudAdminAPIPayload (definition-bearing payload)*)

(* Availability pinned to False: the heavy, self-contained payload (see the /mcp payload fixtures). *)
adminPayload = Wolfram`AgentTools`Server`Cloud`Private`cloudAdminAPIPayload[ adminFakeBase, False ];

(* The payload is a held Delayed[...] -- the handler is NOT evaluated at build time. *)
VerificationTest[
    Head @ adminPayload,
    Delayed,
    SameTest -> MatchQ,
    TestID   -> "Admin-Payload-IsDelayed"
]

(* The AgentTools handler tree is captured (context-based stripping overcome by the dev bridge). *)
VerificationTest[
    ! FreeQ[ adminPayload, Wolfram`AgentTools`Server`Cloud`Private`runCloudAdminAPI ],
    True,
    SameTest -> MatchQ,
    TestID   -> "Admin-Payload-CapturesHandler"
]

(* The gathered definitions are injected via Language`ExtendedFullDefinition[ ] = defs. *)
VerificationTest[
    ! FreeQ[ adminPayload, HoldPattern[ Language`ExtendedFullDefinition[ ] = _ ] ],
    True,
    SameTest -> MatchQ,
    TestID   -> "Admin-Payload-HasEFDInjection"
]

(* The captured deployment base is embedded, so the deployed handler resolves its own /mcp sibling. *)
VerificationTest[
    ! FreeQ[ adminPayload, "https://www.wolframcloud.com/obj/user/dir" ],
    True,
    SameTest -> MatchQ,
    TestID   -> "Admin-Payload-EmbedsBase"
]

(* An empty DefinitionList needs no injection: just the held handler call, no EFD assignment. *)
VerificationTest[
    With[
        { payload = Wolfram`AgentTools`Server`Cloud`Private`injectAdminDefinitions[
            Language`DefinitionList[ ], adminFakeBase ] },
        { Head @ payload, FreeQ[ payload, Language`ExtendedFullDefinition ] }
    ],
    { Delayed, True },
    SameTest -> MatchQ,
    TestID   -> "Admin-InjectDefinitions-EmptyNoInjection"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*cloudAdminAPIPayload (light payload, cloud paclet available)*)
(* The admin handler's closure is pure AgentTools, so the light payload carries no definitions at all:
   it loads the installed paclet, then calls the (file-private) handler with the embedded base. *)

VerificationTest[
    With[ { payload = Wolfram`AgentTools`Server`Cloud`Private`cloudAdminAPIPayload[ adminFakeBase, True ] },
        {
            Head @ payload,
            FreeQ[ payload, Language`ExtendedFullDefinition ],
            ! FreeQ[ payload, HoldPattern @ Needs[ "Wolfram`AgentTools`" -> None ] ],
            ! FreeQ[ payload, "https://www.wolframcloud.com/obj/user/dir" ]
        }
    ],
    { Delayed, True, True, True },
    SameTest -> MatchQ,
    TestID   -> "Admin-PayloadLight-LoadsPacletNoBundle"
]

(* The light payload is orders of magnitude smaller than the bundled one. *)
VerificationTest[
    ByteCount @ Wolfram`AgentTools`Server`Cloud`Private`cloudAdminAPIPayload[ adminFakeBase, True ] <
        ByteCount @ adminPayload / 100,
    True,
    SameTest -> MatchQ,
    TestID   -> "Admin-PayloadLight-IsSmall"
]

(* The single-argument form dispatches on the detected availability. *)
VerificationTest[
    Block[ { Wolfram`AgentTools`Server`Cloud`Private`cloudAgentToolsAvailableQ },
        Wolfram`AgentTools`Server`Cloud`Private`cloudAgentToolsAvailableQ[ ] = True;
        FreeQ[
            Wolfram`AgentTools`Server`Cloud`Private`cloudAdminAPIPayload @ adminFakeBase,
            Language`ExtendedFullDefinition
        ]
    ],
    True,
    SameTest -> MatchQ,
    TestID   -> "Admin-Payload-DispatchesLightWhenAvailable"
]

VerificationTest[
    Block[ { Wolfram`AgentTools`Server`Cloud`Private`cloudAgentToolsAvailableQ },
        Wolfram`AgentTools`Server`Cloud`Private`cloudAgentToolsAvailableQ[ ] = False;
        ! FreeQ[
            Wolfram`AgentTools`Server`Cloud`Private`cloudAdminAPIPayload @ adminFakeBase,
            HoldPattern[ Language`ExtendedFullDefinition[ ] = _ ]
        ]
    ],
    True,
    SameTest -> MatchQ,
    TestID   -> "Admin-Payload-DispatchesHeavyWhenUnavailable"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Admin assets (admin page)*)

(* The self-contained admin page is present under the Cloud asset directory. *)
VerificationTest[
    FileExistsQ @ FileNameJoin @ { PacletObject[ "Wolfram/AgentTools" ][ "AssetLocation", "Cloud" ], "admin.html" },
    True,
    SameTest -> MatchQ,
    TestID   -> "Admin-Assets-FileExists"
]

(* admin.html is self-contained (inline style/script, no external /assets references), resolves the sibling
   api/admin endpoint, and drives the three key-management actions. *)
VerificationTest[
    With[ { html = Import[ FileNameJoin @ { PacletObject[ "Wolfram/AgentTools" ][ "AssetLocation", "Cloud" ], "admin.html" }, "Text" ] },
        {
            AllTrue[ { "api/admin", "listKeys", "createKey", "revokeKey", "<style>", "<script>" }, StringContainsQ[ html, # ] & ],
            StringContainsQ[ html, "assets/landing" ]
        }
    ],
    { True, False },
    SameTest -> MatchQ,
    TestID   -> "Admin-Assets-Content"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*End-to-end key management (cloud-gated)*)

(* Deploy a private /mcp placeholder in a deployment directory and exercise the full key lifecycle through
   the real admin dispatch. Gated on $CloudConnected: with no cloud session the probe returns "no-cloud"
   and the test passes trivially. When connected it verifies both Task-7 requirements: createKey mints a key
   that appears in Information[mcp,"Permissions"] AND is usable against /mcp (HTTP 200 via ?_key=), listKeys
   reflects it with its label, and revokeKey removes it from the permissions AND stops it working (HTTP 401). *)
adminKeyMgmtProbe[ ] := If[ ! TrueQ @ $CloudConnected,
    "no-cloud",
    Module[
        {
            base, mcp, mcpURL, label, permKeys, created, key, listed,
            inPermsAfterCreate, usableAfterCreate, revoked, inPermsAfterRevoke, usableAfterRevoke
        },
        label    = "probe-label";
        base     = CloudObject[ "Claude/agenttools-admin-test", Permissions -> "Private" ];
        mcp      = CloudDeploy[ Delayed[ 42 ], FileNameJoin @ { base, "mcp" }, Permissions -> "Private" ];
        mcpURL   = First @ mcp;
        permKeys = Cases[ Information[ mcp, "Permissions" ], HoldPattern[ PermissionsKey[ u_String ] -> _ ] :> u ] &;

        created = Wolfram`AgentTools`Server`Cloud`Private`cloudAdminAction[ base, "createKey", <| "label" -> label |> ];
        key     = created[ "created", "key" ];
        If[ ! StringQ @ key, key = "" ];

        inPermsAfterCreate = MemberQ[ permKeys[ ], key ];
        usableAfterCreate  = URLRead[ mcpURL <> "?_key=" <> key ][ "StatusCode" ];

        listed = Wolfram`AgentTools`Server`Cloud`Private`cloudAdminAction[ base, "listKeys", <| |> ];

        revoked            = Wolfram`AgentTools`Server`Cloud`Private`cloudAdminAction[ base, "revokeKey", <| "key" -> key |> ];
        inPermsAfterRevoke = MemberQ[ permKeys[ ], key ];
        usableAfterRevoke  = URLRead[ mcpURL <> "?_key=" <> key ][ "StatusCode" ];

        Quiet[
            DeleteObject @ PermissionsKey @ key;
            DeleteObject @ mcp;
            DeleteObject @ FileNameJoin @ { base, "admin", "keys.wxf" };
            DeleteObject @ base
        ];

        <|
            "createdOk"          -> TrueQ @ created[ "ok" ],
            "keyIsUUID"          -> Wolfram`AgentTools`Server`Cloud`Private`validKeyStringQ @ key,
            "inPermsAfterCreate" -> inPermsAfterCreate,
            "usableAfterCreate"  -> usableAfterCreate,
            "listedWithLabel"    -> MemberQ[ listed[ "keys" ], KeyValuePattern @ { "key" -> key, "label" -> label } ],
            "revokedOk"          -> TrueQ @ revoked[ "ok" ],
            "inPermsAfterRevoke" -> inPermsAfterRevoke,
            "usableAfterRevoke"  -> usableAfterRevoke
        |>
    ]
];

VerificationTest[
    adminKeyMgmtProbe[ ],
    "no-cloud" | KeyValuePattern @ {
        "createdOk"          -> True,
        "keyIsUUID"          -> True,
        "inPermsAfterCreate" -> True,
        "usableAfterCreate"  -> 200,
        "listedWithLabel"    -> True,
        "revokedOk"          -> True,
        "inPermsAfterRevoke" -> False,
        "usableAfterRevoke"  -> 401
    },
    SameTest -> MatchQ,
    TestID   -> "Admin-KeyManagement-EndToEnd"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*CloudDeploy (Full Directory Bundle)*)

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Fixtures*)

(* A self-contained custom server (anonymous pure-function tool, no built-in/paclet dependency) used for the
   directory-bundle tests. Prime[5] + 1000 = 1011 is the tool's answer, checked in the end-to-end probe. *)
cloudDirServer = Wolfram`AgentTools`MCPServerObject[ <|
    "Name"         -> "DirProbe",
    "Location"     -> "BuiltIn",
    "LLMEvaluator" -> <| "Tools" -> { LLMTool[ "PrimePlus", { "n" -> "Integer" }, Prime[ #n ] + 1000 & ] } |>
|> ];

(* A fake (undeployed) directory CloudObject. FileNameJoin resolves children purely by string manipulation,
   so the sub-object path tests run fully in-process. *)
cloudDirFakeDir = CloudObject[ "https://www.wolframcloud.com/obj/user/deploydir" ];

cloudDirCallBody = Developer`WriteRawJSONString @ <|
    "jsonrpc" -> "2.0", "id" -> 1, "method" -> "tools/call",
    "params"  -> <| "name" -> "PrimePlus", "arguments" -> <| "n" -> 5 |> |>
|>;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*UpValue & message wiring*)

(* CloudDeploy of an MCPServerObject is intercepted by an UpValue on MCPServerObject. *)
VerificationTest[
    ! FreeQ[ UpValues @ Wolfram`AgentTools`MCPServerObject, CloudDeploy ],
    True,
    SameTest -> MatchQ,
    TestID   -> "CloudDeploy-Directory-UpValueRegistered"
]

(* The NotCloudConnected and InvalidCloudTarget message tags are registered (throwFailure requires them). *)
VerificationTest[
    AllTrue[ { "NotCloudConnected", "InvalidCloudTarget" }, StringQ @ MessageName[ Wolfram`AgentTools`AgentTools, # ] & ],
    True,
    SameTest -> MatchQ,
    TestID   -> "CloudDeploy-Directory-MessageTagsExist"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Deployment path resolution (no cloud)*)

(* Each deployment sub-object resolves as a child of the directory, joining the relative parts onto it. *)
VerificationTest[
    First /@ (
        Wolfram`AgentTools`Server`Cloud`Private`cloudDeploymentSubObject[ cloudDirFakeDir, # ] & /@
            { { "mcp" }, { "api", "info" }, { "index.html" }, { "admin", "index.html" }, { "api", "admin" } }
    ),
    {
        "https://www.wolframcloud.com/obj/user/deploydir/mcp",
        "https://www.wolframcloud.com/obj/user/deploydir/api/info",
        "https://www.wolframcloud.com/obj/user/deploydir/index.html",
        "https://www.wolframcloud.com/obj/user/deploydir/admin/index.html",
        "https://www.wolframcloud.com/obj/user/deploydir/api/admin"
    },
    SameTest -> MatchQ,
    TestID   -> "CloudDeploy-Directory-SubObjectPaths"
]

(* An explicit CloudObject target is used as the directory as given. *)
VerificationTest[
    Wolfram`AgentTools`Server`Cloud`Private`resolveDeploymentDirectory[ cloudDirFakeDir, "Private" ],
    cloudDirFakeDir,
    SameTest -> MatchQ,
    TestID   -> "CloudDeploy-Directory-ResolveCloudObjectPassthrough"
]

(* The resolved directory is stripped to a bare CloudObject: plain CloudDeploy returns an option-free
   CloudObject, so the directory deploy must too (and the base embedded in the admin payload stays bare
   rather than carrying the Permissions attached during resolution). *)
VerificationTest[
    Wolfram`AgentTools`Server`Cloud`Private`bareCloudObject @
        CloudObject[ "https://www.wolframcloud.com/obj/user/deploydir", Permissions -> "Private" ],
    cloudDirFakeDir,
    SameTest -> SameQ,
    TestID   -> "CloudDeploy-Directory-BareDirectoryObject"
]

(* An explicit (String or CloudObject) target is cleared with DeleteObject before deploying, restoring
   CloudDeploy's overwrite default (a pre-existing leaf object otherwise blocks the child deploys); an
   Automatic target is the freshly created anonymous directory and is left alone. *)
VerificationTest[
    Module[ { deleted = { } },
        Block[ { DeleteObject = Function[ obj, AppendTo[ deleted, obj ]; Null ] },
            Wolfram`AgentTools`Server`Cloud`Private`clearExistingCloudTarget[ "user/deploydir", cloudDirFakeDir ];
            Wolfram`AgentTools`Server`Cloud`Private`clearExistingCloudTarget[ cloudDirFakeDir, cloudDirFakeDir ];
            Wolfram`AgentTools`Server`Cloud`Private`clearExistingCloudTarget[ Automatic, cloudDirFakeDir ]
        ];
        deleted
    ],
    { cloudDirFakeDir, cloudDirFakeDir },
    SameTest -> MatchQ,
    TestID   -> "CloudDeploy-Directory-ClearsExplicitTarget"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Validation & dispatch (no cloud)*)

(* A second argument that is neither a valid target nor an option -> InvalidCloudTarget (not an opaque
   internal failure). *)
VerificationTest[
    Quiet @ CloudDeploy[ cloudDirServer, 42 ],
    Failure[ tag_String /; StringEndsQ[ tag, "InvalidCloudTarget" ], _Association ],
    SameTest -> MatchQ,
    TestID   -> "CloudDeploy-Directory-InvalidTarget"
]

(* A disconnected session fails fast with NotCloudConnected rather than emitting an opaque cloud error. *)
VerificationTest[
    Quiet @ Block[ { $CloudConnected = False }, CloudDeploy[ cloudDirServer ] ],
    Failure[ tag_String /; StringEndsQ[ tag, "NotCloudConnected" ], _Association ],
    SameTest -> MatchQ,
    TestID   -> "CloudDeploy-Directory-NotCloudConnected"
]

(* A bare Permissions rule as the second argument is an option, not a target: it routes to the anonymous
   form (and here hits the cloud guard), confirming it is NOT mistaken for an InvalidCloudTarget. *)
VerificationTest[
    Quiet @ Block[ { $CloudConnected = False }, CloudDeploy[ cloudDirServer, Permissions -> "Private" ] ],
    Failure[ tag_String /; StringEndsQ[ tag, "NotCloudConnected" ], _Association ],
    SameTest -> MatchQ,
    TestID   -> "CloudDeploy-Directory-OptionsNotTarget"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*CloudDeployMCPServerBundle (exported entry point)*)

(* The exported wrapper is declared and protected alongside the other exported symbols. *)
VerificationTest[
    MemberQ[ Wolfram`AgentTools`$AgentToolsProtectedNames, "Wolfram`AgentTools`CloudDeployMCPServerBundle" ],
    True,
    SameTest -> MatchQ,
    TestID   -> "CloudDeploy-Bundle-Export-Protected"
]

VerificationTest[
    MatchQ[ DownValues @ Wolfram`AgentTools`CloudDeployMCPServerBundle, { __ } ],
    True,
    SameTest -> MatchQ,
    TestID   -> "CloudDeploy-Bundle-Export-HasDefinition"
]

(* The wrapper routes to the same directory-bundle implementation as the CloudDeploy UpValue: a
   disconnected session fails fast with NotCloudConnected. *)
VerificationTest[
    Quiet @ Block[ { $CloudConnected = False }, Wolfram`AgentTools`CloudDeployMCPServerBundle @ cloudDirServer ],
    Failure[ tag_String /; StringEndsQ[ tag, "NotCloudConnected" ], _Association ],
    SameTest -> MatchQ,
    TestID   -> "CloudDeploy-Bundle-NotCloudConnected"
]

(* Argument validation also matches the UpValue path: an invalid second argument -> InvalidCloudTarget. *)
VerificationTest[
    Quiet @ Wolfram`AgentTools`CloudDeployMCPServerBundle[ cloudDirServer, 42 ],
    Failure[ tag_String /; StringEndsQ[ tag, "InvalidCloudTarget" ], _Association ],
    SameTest -> MatchQ,
    TestID   -> "CloudDeploy-Bundle-InvalidTarget"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*End-to-end directory bundle (cloud-gated)*)

(* Deploy the full directory bundle via the CloudDeploy UpValue and verify every spec requirement. Gated on
   $CloudConnected: with no cloud session the probe returns "no-cloud" and the test passes trivially. When
   connected it deploys with a PermissionsKey, then confirms: the returned object is a directory CloudObject;
   /mcp, /index.html, /api/info, /admin/index.html, /api/admin all exist; /mcp, /index.html, /api/info carry
   the resolved key permission while /admin/index.html and /api/admin are Private (no key); and /mcp answers
   the tool call (Prime[5] + 1000 = 1011). Everything is deleted afterward. *)
cloudDirProbeExercise[ dir_, key_ ] := Module[
    { mcp, idx, info, adminPg, adminApi, css, js, permsOf, hasKey, isPrivate, call, obs },
    mcp     = FileNameJoin @ { dir, "mcp" };
    idx     = FileNameJoin @ { dir, "index.html" };
    info    = FileNameJoin @ { dir, "api", "info" };
    adminPg = FileNameJoin @ { dir, "admin", "index.html" };
    adminApi = FileNameJoin @ { dir, "api", "admin" };
    css     = FileNameJoin @ { dir, "assets", "landing.css" };
    js      = FileNameJoin @ { dir, "assets", "landing.js" };
    permsOf[ o_ ]   := Quiet @ Information[ o, "Permissions" ];
    hasKey[ o_ ]    := MatchQ[ permsOf @ o, _List ] && ! FreeQ[ permsOf @ o, PermissionsKey[ key ] ];
    isPrivate[ o_ ] := MatchQ[ permsOf @ o, _List ] && FreeQ[ permsOf @ o, _PermissionsKey ];
    call = URLRead @ HTTPRequest[
        First[ mcp ] <> "?_key=" <> key,
        <| "Method" -> "POST", "Headers" -> <| "Content-Type" -> "application/json", "Accept" -> "application/json" |>, "Body" -> cloudDirCallBody |>
    ];
    obs = <|
        "dirIsCloudObject" -> True,
        "allExist"         -> AllTrue[ { mcp, idx, info, adminPg, adminApi }, MatchQ[ permsOf @ #, _List ] & ],
        "mcpHasKey"        -> hasKey @ mcp,
        "indexHasKey"      -> hasKey @ idx,
        "infoHasKey"       -> hasKey @ info,
        "adminPagePrivate" -> isPrivate @ adminPg,
        "adminAPIPrivate"  -> isPrivate @ adminApi,
        "mcpCall"          -> Quiet @ Developer`ReadRawJSONString[ call[ "Body" ] ][[ "result", "content", 1, "text" ]]
    |>;
    Quiet[ DeleteObject /@ { mcp, idx, info, adminPg, adminApi, css, js }; DeleteObject @ dir; DeleteObject @ PermissionsKey @ key ];
    obs
];

cloudDirProbe[ ] := If[ ! TrueQ @ $CloudConnected,
    "no-cloud",
    Module[ { key, perms, dir },
        key   = CreateUUID[ ];
        perms = { PermissionsKey[ key ] -> { "Read", "Execute" } };
        dir   = CloudDeploy[ cloudDirServer, Permissions -> perms ];
        If[ ! MatchQ[ dir, _CloudObject ],
            <| "dirIsCloudObject" -> False, "result" -> dir |>,
            cloudDirProbeExercise[ dir, key ]
        ]
    ]
];

VerificationTest[
    cloudDirProbe[ ],
    "no-cloud" | KeyValuePattern @ {
        "dirIsCloudObject" -> True,
        "allExist"         -> True,
        "mcpHasKey"        -> True,
        "indexHasKey"      -> True,
        "infoHasKey"       -> True,
        "adminPagePrivate" -> True,
        "adminAPIPrivate"  -> True,
        "mcpCall"          -> "1011"
    },
    SameTest -> MatchQ,
    TestID   -> "CloudDeploy-Directory-EndToEnd"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Explicit-target overwrite (cloud-gated)*)

(* Deploying to an explicit target already occupied by an ordinary cloud object overwrites it (matching
   CloudDeploy's default for ordinary expressions) instead of failing with CloudDeployFailed, and the
   returned directory is a bare, option-free CloudObject at the requested path. Gated on $CloudConnected:
   with no cloud session the probe returns "no-cloud" and the test passes trivially. The target lives inside
   an anonymous parent directory so a single recursive DeleteObject removes everything afterward. *)
cloudDirOverwriteProbe[ ] := If[ ! TrueQ @ $CloudConnected,
    "no-cloud",
    Module[ { parent, path, leaf, dir, obs },
        parent = CreateDirectory @ CloudObject[ ];
        path   = CloudObject @ First @ FileNameJoin @ { parent, "server" };
        leaf   = CloudDeploy[ 123, path ];
        dir    = CloudDeploy[ cloudDirServer, path ];
        obs    = <|
            "overwroteLeaf" -> MatchQ[ dir, _CloudObject ],
            "bareObject"    -> MatchQ[ dir, CloudObject[ _String ] ],
            "atTargetPath"  -> MatchQ[ dir, _CloudObject ] && First @ dir === First @ leaf,
            "mcpDeployed"   -> MatchQ[ Quiet @ Information[ FileNameJoin @ { path, "mcp" }, "Permissions" ], _List ]
        |>;
        Quiet @ DeleteObject @ parent;
        obs
    ]
];

VerificationTest[
    cloudDirOverwriteProbe[ ],
    "no-cloud" | KeyValuePattern @ {
        "overwroteLeaf" -> True,
        "bareObject"    -> True,
        "atTargetPath"  -> True,
        "mcpDeployed"   -> True
    },
    SameTest -> MatchQ,
    TestID   -> "CloudDeploy-Directory-OverwritesExplicitTarget"
]

(* :!CodeAnalysis::EndBlock:: *)

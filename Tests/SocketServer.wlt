(* :!CodeAnalysis::BeginBlock:: *)
(* :!CodeAnalysis::Disable::PrivateContextSymbol:: *)
(* Some tests give the server functions that Throw on purpose: *)
(* :!CodeAnalysis::Disable::NoSurroundingCatch:: *)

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
(*Fixtures*)
(* These tests drive real servers with loopback TCP clients from this kernel: the SocketListen handlers fire while a
   test waits for a response (Pause, SocketReadyQ). *)

(* An in-memory server, as Chatbook builds one: a few tools, a prompt and instructions. *)
$socketTestServerObject = MCPServerObject @ <|
    "Name"         -> "SocketServerTest",
    "Location"     -> None,
    "LLMEvaluator" -> <|
        "Tools" -> {
            LLMTool[ "Echo"   , { "text" -> "String" }, #text & ],
            LLMTool[ "Aborter", { }, (Abort[ ]; "unreachable") & ],
            LLMTool[ "Sleep"  , { "seconds" -> "Number" }, (Pause[ #seconds ]; "done") & ]
        },
        "MCPPrompts" -> { <| "Name" -> "Greeting", "Description" -> "A greeting", "Content" -> "Hello!" |> },
        "Prompts"    -> "Instructions for the socket server test."
    |>
|>;

(* A tool whose result cannot be encoded as JSON (Missing[] has no JSON representation). *)
$socketEncodingTestServerObject = MCPServerObject @ <|
    "Name"         -> "SocketServerEncodingTest",
    "Location"     -> None,
    "LLMEvaluator" -> <| "Tools" -> {
        LLMTool[ "BadContent", { }, <| "Content" -> { <| "type" -> "text", "text" -> "x", "annotations" -> Missing[ ] |> } |> & ]
    } |>
|>;

$socketEncodingFailedResult = <|
    "content" -> { <| "type" -> "text", "text" -> "The result of this call could not be encoded as JSON." |> },
    "isError" -> True
|>;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Requests*)
socketTestBody[ method_String, id_: None, params_: <| |> ] := Developer`WriteRawJSONString[
    Association[ "jsonrpc" -> "2.0", If[ id === None, Nothing, "id" -> id ], "method" -> method, "params" -> params ],
    "Compact" -> True
];

(* The bytes of an HTTP request. The default headers are those of an MCP client (OpenCode); "Headers" replaces
   or removes (value None) them by name. *)
Options[ socketTestRequest ] = {
    "Method"  -> "POST",
    "Target"  -> Automatic,
    "Version" -> "HTTP/1.1",
    "Headers" -> { }
};

socketTestRequest[ server_, body_String, opts: OptionsPattern[ ] ] :=
    Module[ { bytes, defaults, headers, head },
        bytes    = StringToByteArray[ body, "UTF-8" ];
        defaults = <|
            "Host"           -> "127.0.0.1:" <> ToString @ server[ "Port" ],
            "Authorization"  -> If[ StringQ @ server[ "Token" ], "Bearer " <> server[ "Token" ], None ],
            "Accept"         -> "application/json, text/event-stream",
            "Content-Type"   -> "application/json",
            "Content-Length" -> ToString @ Length @ bytes
        |>;
        headers = DeleteCases[ <| defaults, Association @ OptionValue[ "Headers" ] |>, None ];
        head    = StringJoin[
            OptionValue[ "Method" ], " ",
            Replace[ OptionValue[ "Target" ], Automatic :> server[ "Path" ] <> "?codemode=false" ], " ",
            OptionValue[ "Version" ], "\r\n",
            KeyValueMap[ #1 <> ": " <> #2 <> "\r\n" &, headers ],
            "\r\n"
        ];
        Join[ StringToByteArray[ head, "ISO8859-1" ], bytes ]
    ];

(* A modern (2026-07-28) request: its body carries the protocol version and the client's capabilities in _meta, and its
   headers mirror the body (see docs/protocol-versions.md). *)
socketTestModernBody[ method_String, id_, params_: <| |> ] := socketTestBody[
    method,
    id,
    <|
        params,
        "_meta" -> <|
            "io.modelcontextprotocol/protocolVersion"    -> "2026-07-28",
            "io.modelcontextprotocol/clientCapabilities" -> <| |>
        |>
    |>
];

socketTestModernHeaders[ method_String, name_: None ] := DeleteCases[
    { "MCP-Protocol-Version" -> "2026-07-28", "Mcp-Method" -> method, "Mcp-Name" -> name },
    _ -> None
];

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Clients*)
$socketTestBuffers = <| |>;

socketTestConnect[ server_ ] :=
    With[ { client = SocketConnect[ { "127.0.0.1", server[ "Port" ] }, "TCP" ] },
        $socketTestBuffers[ client ] = ByteArray[ { } ];
        client
    ];

socketTestClose[ client_ ] := (KeyDropFrom[ $socketTestBuffers, client ]; Quiet @ Close @ client; Null);

socketTestSend[ client_, bytes_ByteArray ] := BinaryWrite[ client, bytes ];

(* Moves the bytes that have arrived into the client's buffer, or waits a little. *)
socketTestPump[ client_ ] :=
    If[ SocketReadyQ @ client,
        With[ { bytes = Quiet @ SocketReadMessage @ client },
            If[ ByteArrayQ @ bytes, $socketTestBuffers[ client ] = Join[ $socketTestBuffers[ client ], bytes ] ]
        ],
        Pause[ 0.01 ]
    ];

socketTestBufferString[ client_ ] := ByteArrayToString[ $socketTestBuffers[ client ], "ISO8859-1" ];

(* Waits until the client has received a string (without consuming it). *)
socketTestWaitFor[ client_, text_String, timeout_: 5 ] :=
    Module[ { t0 = AbsoluteTime[ ] },
        While[ ! StringContainsQ[ socketTestBufferString @ client, text ] && AbsoluteTime[ ] - t0 < timeout,
            socketTestPump @ client
        ];
        StringContainsQ[ socketTestBufferString @ client, text ]
    ];

(* Waits for nothing to arrive for a while; gives the bytes that did arrive (without consuming them). *)
socketTestQuiet[ client_, seconds_ ] :=
    Module[ { t0 = AbsoluteTime[ ] },
        While[ AbsoluteTime[ ] - t0 < seconds, socketTestPump @ client ];
        socketTestBufferString @ client
    ];

(* Reads one complete response (consuming it), or gives $TimedOut. *)
socketTestRead[ client_, timeout_: 5 ] :=
    Module[ { t0 = AbsoluteTime[ ], parsed },
        While[ ! AssociationQ[ parsed = socketTestParse @ $socketTestBuffers @ client ] && AbsoluteTime[ ] - t0 < timeout,
            socketTestPump @ client
        ];
        If[ AssociationQ @ parsed,
            $socketTestBuffers[ client ] = Drop[ $socketTestBuffers[ client ], parsed[ "Length" ] ];
            parsed,
            $TimedOut
        ]
    ];

(* Sends a request on a new connection and reads the response. *)
socketTestExchange[ server_, body_String, opts: OptionsPattern[ socketTestRequest ] ] :=
    Module[ { client, response },
        client = socketTestConnect @ server;
        socketTestSend[ client, socketTestRequest[ server, body, opts ] ];
        response = socketTestRead @ client;
        socketTestClose @ client;
        response
    ];

socketTestStatus[ server_, body_String, opts: OptionsPattern[ socketTestRequest ] ] :=
    Replace[ socketTestExchange[ server, body, opts ], r_Association :> r[ "Status" ] ];

socketTestJSON[ server_, body_String, opts: OptionsPattern[ socketTestRequest ] ] :=
    Replace[ socketTestExchange[ server, body, opts ], r_Association :> r[ "JSON" ] ];

(* What the default evaluation function does, for the tests whose evaluation function only stores the calls: evaluates
   a call's expression here and answers the call with its value. *)
socketTestRun[ info_Association ] :=
    info[ "ResponseFunction" ][ CheckAbort[ ReleaseHold @ info[ "EvaluationExpression" ], $Aborted ] ];

(* Polls a condition while handlers and tasks run. *)
socketTestEventually[ condition_, timeout_: 5 ] :=
    Module[ { t0 = AbsoluteTime[ ] },
        While[ ! TrueQ @ condition && AbsoluteTime[ ] - t0 < timeout, Pause[ 0.02 ] ];
        TrueQ @ condition
    ];

SetAttributes[ socketTestEventually, HoldFirst ];

(* Runs a server's maintenance pass now, with a shortened request timeout and the given end of the kernel's last stall,
   as a pass on time: the server's own task cannot run in between, and a late pass would itself find a stall (see
   recordMaintenancePass). *)
socketTestMaintenance[ server_, timeout_, stallEnded_: 0 ] :=
    PreemptProtect[
        Wolfram`AgentToolsState`SocketServer`$servers[ server[ "ID" ], "LastMaintenance" ] = AbsoluteTime[ ];
        Wolfram`AgentToolsState`SocketServer`$servers[ server[ "ID" ], "StallEnded"      ] = stallEnded;
        Block[ { Wolfram`AgentTools`Server`Socket`Private`$requestTimeout = timeout },
            Wolfram`AgentTools`Server`Socket`Private`socketMaintenance @ server[ "ID" ]
        ]
    ];

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Response Parsing*)
(* Parses one HTTP response from the start of the bytes, or gives None if it is not complete. "Length" is the number
   of bytes it used, "JSON" the JSON-RPC message (the body, or the data of the event stream's message event). *)
socketTestParse[ bytes_ByteArray ] :=
    Catch @ Module[ { text, end, lines, status, headers, rest, body, length, events },
        text = ByteArrayToString[ bytes, "ISO8859-1" ];
        end  = StringPosition[ text, "\r\n\r\n", 1 ];
        If[ end === { }, Throw @ None ];
        end     = end[[ 1, 2 ]];
        lines   = StringSplit[ StringTake[ text, end - 4 ], "\r\n" ];
        status  = ToExpression @ StringSplit[ First @ lines ][[ 2 ]];
        headers = Association @ Map[ ToLowerCase @ StringTrim @ #[[ 1 ]] -> StringTrim @ #[[ 2 ]] &, StringSplit[ Rest @ lines, ":", 2 ] ];
        rest    = Drop[ bytes, end ];
        Which[
            KeyExistsQ[ headers, "content-length" ],
                length = ToExpression @ headers[ "content-length" ];
                If[ Length @ rest < length, Throw @ None ];
                body = Take[ rest, length ];
                length = end + length,
            ToLowerCase @ Lookup[ headers, "transfer-encoding", "" ] === "chunked",
                { body, length } = Replace[ socketTestDechunk @ rest, None :> Throw @ None ];
                length = end + length,
            True,
                body = ByteArray[ { } ];
                length = end
        ];
        body   = ByteArrayToString[ body, "UTF-8" ];
        events = If[ StringStartsQ[ Lookup[ headers, "content-type", "" ], "text/event-stream" ], socketTestEvents @ body, None ];
        <|
            "Status"  -> status,
            "Headers" -> headers,
            "Body"    -> body,
            "Events"  -> events,
            "JSON"    -> socketTestMessage[ body, events ],
            "Length"  -> length
        |>
    ];

(* Decodes a chunked body: { body bytes, bytes used }, or None if the terminal chunk has not arrived. *)
socketTestDechunk[ bytes_ByteArray ] :=
    Catch @ Module[ { pos = 0, chunks = { }, text, lineEnd, size },
        While[ True,
            text    = ByteArrayToString[ Drop[ bytes, pos ], "ISO8859-1" ];
            lineEnd = StringPosition[ text, "\r\n", 1 ];
            If[ lineEnd === { }, Throw @ None ];
            size = FromDigits[ StringTake[ text, lineEnd[[ 1, 1 ]] - 1 ], 16 ];
            pos  = pos + lineEnd[[ 1, 2 ]];
            If[ Length @ bytes < pos + size + 2, Throw @ None ];
            If[ size === 0, Throw @ { Join[ ByteArray[ { } ], Sequence @@ chunks ], pos + 2 } ];
            AppendTo[ chunks, Take[ bytes, { pos + 1, pos + size } ] ];
            pos = pos + size + 2
        ]
    ];

(* The events of an event stream: comments as "Comment" events, the rest with their "event" and "data" fields. *)
socketTestEvents[ body_String ] :=
    Map[
        Function[ block,
            If[ StringStartsQ[ block, ":" ],
                <| "Comment" -> StringTrim @ StringDrop[ block, 1 ] |>,
                Association @ Map[ StringTrim /@ Rule @@ StringSplit[ #, ":", 2 ] &, StringSplit[ block, "\n" ] ]
            ]
        ],
        StringSplit[ body, "\n\n" ]
    ];

socketTestMessage[ body_String, None ] := Quiet @ Developer`ReadRawJSONString @ body;

socketTestMessage[ _, events_List ] :=
    Replace[
        Cases[ events, KeyValuePattern[ "data" -> data_String ] :> data ],
        { { ___, data_ } :> Quiet @ Developer`ReadRawJSONString @ data, _ :> None }
    ];

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Global State*)
(* The kernel state that a request must leave alone. *)
socketTestGlobals[ ] := {
    $Messages,
    $Line,
    $MCPTransport,
    $MCPEvaluationEnvironment,
    Wolfram`AgentTools`Server`$clientName,
    Wolfram`AgentTools`Server`$currentMCPServer,
    Wolfram`AgentTools`Common`$clientSupportsUI,
    Wolfram`AgentTools`Common`$clientSupportsRoots,
    Wolfram`AgentTools`Common`$mcpEvaluation,
    Wolfram`AgentTools`Common`$toolOptions
};

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Exports*)
VerificationTest[
    AllTrue[
        { "Wolfram`AgentTools`StartMCPSocketServer", "Wolfram`AgentTools`MCPSocketServerObject" },
        MemberQ[ Wolfram`AgentTools`$AgentToolsProtectedNames, # ] &
    ],
    True,
    SameTest -> MatchQ,
    TestID   -> "Exports-Protected"
]

VerificationTest[
    MatchQ[ DownValues @ StartMCPSocketServer, { __ } ],
    True,
    SameTest -> MatchQ,
    TestID   -> "Exports-HasDefinition"
]

VerificationTest[
    Options @ StartMCPSocketServer,
    {
        "Authentication"     -> Automatic,
        "EvaluationFunction" -> Automatic,
        "KeepAliveInterval"  -> 15,
        "Path"               -> "/mcp",
        "Port"               -> Automatic,
        "ToolOptions"        -> Automatic
    },
    SameTest -> MatchQ,
    TestID   -> "Exports-Options"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Pure Functions*)

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*promptContentExpression*)
(* The evaluation expression of prompts/get (see Shared.wl): a function prompt's function applied to the arguments, a
   template applied to them, or the static content; promptCallResult makes the result from its value. *)
VerificationTest[
    With[ { f = StringJoin[ "Hi ", #name ] &, template = StringTemplate[ "Hi `name`" ], args = <| "name" -> "you" |> },
        {
            Wolfram`AgentTools`Server`promptContentExpression[ <| "Type" -> "Function", "Content" -> f |>, args ],
            Wolfram`AgentTools`Server`promptContentExpression[ <| "Type" -> "Text", "Content" -> template |>, args ],
            Wolfram`AgentTools`Server`promptContentExpression[ <| "Type" -> "Text", "Content" -> "Hello!" |>, args ],
            Wolfram`AgentTools`Server`promptCallResult[
                ReleaseHold @ Wolfram`AgentTools`Server`promptContentExpression[ <| "Type" -> "Function", "Content" -> f |>, args ],
                args
            ],
            Wolfram`AgentTools`Server`promptCallResult[ Failure[ "Oops", <| "MessageTemplate" -> "No." |> ], args ]
        }
    ],
    {
        HoldCompleteForm[ (StringJoin[ "Hi ", #name ] &)[ KeyValuePattern[ "name" -> "you" ] ] ],
        HoldCompleteForm[ TemplateApply[ _TemplateObject, KeyValuePattern[ "name" -> "you" ] ] ],
        HoldCompleteForm[ "Hello!" ],
        <| "messages" -> { <| "role" -> "user", "content" -> <| "type" -> "text", "text" -> "Hi you" |> |> } |>,
        <| "messages" -> { <| "role" -> "user", "content" -> <| "type" -> "text", "text" -> "[Error] No." |> |> } |>
    },
    SameTest -> MatchQ,
    TestID   -> "PromptContentExpression"
]

(* The default evaluation function evaluates prompts quietly, as the stdio server does (catchPromptFunction). *)
VerificationTest[
    With[ { server = <| "Server" -> None, "State" -> <| |> |>, noisy = HoldCompleteForm[ Message[ General::socketTestNoisy ]; "ok" ] },
        Wolfram`AgentTools`Server`Socket`Private`evaluateSocketExpression[ server, "prompts/get", noisy ]
    ],
    "ok",
    TestID -> "DefaultEvaluation-QuietPrompts"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*parseRequestHead*)
VerificationTest[
    Wolfram`AgentTools`Server`Socket`Private`parseRequestHead[
        "POST /mcp?codemode=false HTTP/1.1\r\nHost: 127.0.0.1:1234\r\nContent-Length: 12\r\nX-Twice: a\r\nx-twice: b"
    ],
    KeyValuePattern @ {
        "Method"        -> "POST",
        "Target"        -> "/mcp?codemode=false",
        "Path"          -> "/mcp",
        "Version"       -> "HTTP/1.1",
        "Headers"       -> <| "host" -> "127.0.0.1:1234", "content-length" -> "12", "x-twice" -> "a, b" |>,
        "ContentLength" -> 12,
        "KeepAlive"     -> True
    },
    SameTest -> MatchQ,
    TestID   -> "ParseRequestHead-Valid"
]

VerificationTest[
    Lookup[
        Wolfram`AgentTools`Server`Socket`Private`parseRequestHead /@ {
            "POST /mcp HTTP/1.1\r\nConnection: close",
            "POST /mcp HTTP/1.1\r\nConnection: keep-alive, Upgrade",
            "POST /mcp HTTP/1.0",
            "POST /mcp HTTP/1.0\r\nConnection: Keep-Alive"
        },
        "KeepAlive"
    ],
    { False, True, False, True },
    SameTest -> MatchQ,
    TestID   -> "ParseRequestHead-KeepAlive"
]

VerificationTest[
    Wolfram`AgentTools`Server`Socket`Private`parseRequestHead /@ {
        "",
        "GARBAGE",
        "POST /mcp HTTP/2.0",
        "POST /mcp HTTP/1.1\r\nContent-Length: -1",
        "POST /mcp HTTP/1.1\r\nContent-Length: 5\r\nContent-Length: 5",
        "POST /mcp HTTP/1.1\r\nTransfer-Encoding: chunked"
    },
    { 400, 400, 400, 400, 400, 501 },
    SameTest -> MatchQ,
    TestID   -> "ParseRequestHead-Errors"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*headEnd*)
VerificationTest[
    Wolfram`AgentTools`Server`Socket`Private`headEnd /@ StringToByteArray /@ { "GET / HTTP/1.1\r\n\r\nbody", "GET / HTTP/1.1\r\n" },
    { 18, None },
    SameTest -> MatchQ,
    TestID   -> "HeadEnd"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Authentication*)
VerificationTest[
    Wolfram`AgentTools`Server`Socket`Private`bearerToken /@ { "Bearer abc", "bearer  abc ", "Basic abc", "Bearer", "Bearer a b", None },
    { "abc", "abc", None, None, None, None },
    SameTest -> MatchQ,
    TestID   -> "BearerToken"
]

VerificationTest[
    {
        Wolfram`AgentTools`Server`Socket`Private`tokenMatchQ[ "secret", "secret" ],
        Wolfram`AgentTools`Server`Socket`Private`tokenMatchQ[ "secret", "secreT" ],
        Wolfram`AgentTools`Server`Socket`Private`tokenMatchQ[ "secret", "secret2" ],
        Wolfram`AgentTools`Server`Socket`Private`tokenMatchQ[ "", "secret" ]
    },
    { True, False, False, False },
    SameTest -> MatchQ,
    TestID   -> "TokenMatchQ"
]

VerificationTest[
    With[ { tokens = Table[ Wolfram`AgentTools`Server`Socket`Private`generateSocketToken[ ], 3 ] },
        { AllTrue[ tokens, StringMatchQ[ #, Repeated[ HexadecimalCharacter, { 64 } ] ] & ], DuplicateFreeQ @ tokens }
    ],
    { True, True },
    SameTest -> MatchQ,
    TestID   -> "GenerateSocketToken"
]

VerificationTest[
    With[ { server = <| "Port" -> 4321 |> },
        {
            Wolfram`AgentTools`Server`Socket`Private`hostAllowedQ[ server, <| "host" -> "127.0.0.1:4321" |> ],
            Wolfram`AgentTools`Server`Socket`Private`hostAllowedQ[ server, <| "host" -> "LOCALHOST:4321" |> ],
            Wolfram`AgentTools`Server`Socket`Private`hostAllowedQ[ server, <| "host" -> "127.0.0.1:1234" |> ],
            Wolfram`AgentTools`Server`Socket`Private`hostAllowedQ[ server, <| "host" -> "evil.example:4321" |> ],
            Wolfram`AgentTools`Server`Socket`Private`hostAllowedQ[ server, <| |> ]
        }
    ],
    { True, True, False, False, False },
    SameTest -> MatchQ,
    TestID   -> "HostAllowedQ"
]

VerificationTest[
    With[ { server = <| "Port" -> 4321 |> },
        Wolfram`AgentTools`Server`Socket`Private`originAllowedQ[ server, # ] & /@ {
            <| |>,
            <| "origin" -> "http://127.0.0.1:4321" |>,
            <| "origin" -> "http://localhost:4321" |>,
            <| "origin" -> "http://127.0.0.1:1234" |>,
            <| "origin" -> "https://127.0.0.1:4321" |>,
            <| "origin" -> "null" |>,
            <| "origin" -> "http://evil.example" |>
        }
    ],
    { True, True, True, False, False, False, False },
    SameTest -> MatchQ,
    TestID   -> "OriginAllowedQ"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Shared HTTP Helpers*)
VerificationTest[
    {
        Wolfram`AgentTools`Server`acceptsEventStreamQ @ <| "accept" -> "application/json, text/event-stream" |>,
        Wolfram`AgentTools`Server`acceptsEventStreamQ @ <| "accept" -> "Text/Event-Stream;q=0.5" |>,
        Wolfram`AgentTools`Server`acceptsEventStreamQ @ <| "accept" -> "*/*" |>,
        Wolfram`AgentTools`Server`acceptsEventStreamQ @ <| |>
    },
    { True, True, False, False },
    SameTest -> MatchQ,
    TestID   -> "AcceptsEventStreamQ"
]

(* An empty media range in the Accept header is ignored rather than failing. *)
VerificationTest[
    Wolfram`AgentTools`Server`responseContentType /@ {
        <| "accept" -> "text/event-stream,,application/json" |>,
        <| "accept" -> "text/event-stream" |>,
        <| "accept" -> "text/plain" |>,
        <| |>
    },
    { "application/json", "text/event-stream", None, "application/json" },
    SameTest -> MatchQ,
    TestID   -> "ResponseContentType-EmptyMediaRange"
]

(* A media type with q=0 is refused by the client, so it does not count. *)
VerificationTest[
    {
        Wolfram`AgentTools`Server`acceptsEventStreamQ @ <| "accept" -> "application/json, text/event-stream;q=0" |>,
        Wolfram`AgentTools`Server`acceptsEventStreamQ @ <| "accept" -> "application/json, text/event-stream; Q = 0.000" |>,
        Wolfram`AgentTools`Server`acceptsEventStreamQ @ <| "accept" -> "application/json, text/event-stream;q=0.05" |>,
        Wolfram`AgentTools`Server`responseContentType @ <| "accept" -> "application/json;q=0, text/event-stream" |>,
        Wolfram`AgentTools`Server`responseContentType @ <| "accept" -> "*/*;q=0" |>
    },
    { False, False, True, "text/event-stream", None },
    SameTest -> MatchQ,
    TestID   -> "AcceptedMediaTypes-ZeroQuality"
]

VerificationTest[
    Wolfram`AgentTools`Server`requestBodyJSON /@ {
        <| "BodyByteArray" -> StringToByteArray[ "{\"a\":1}" ] |>,
        <| "BodyByteArray" -> StringToByteArray[ "[1,2]" ] |>,
        <| "BodyByteArray" -> StringToByteArray[ "{nope" ] |>,
        <| "BodyByteArray" -> ByteArray[ { 255, 254 } ] |>
    },
    { <| "a" -> 1 |>, { 1, 2 }, $Failed, $Failed },
    SameTest -> MatchQ,
    TestID   -> "RequestBodyJSON"
]

VerificationTest[
    Wolfram`AgentTools`Server`jsonRPCMessageType /@ {
        <| "jsonrpc" -> "2.0", "id" -> 1, "method" -> "ping" |>,
        <| "jsonrpc" -> "2.0", "id" -> "a", "method" -> "tools/call" |>,
        <| "jsonrpc" -> "2.0", "id" -> 1.5, "method" -> "ping" |>,
        <| "jsonrpc" -> "2.0", "method" -> "notifications/initialized" |>,
        <| "jsonrpc" -> "2.0", "id" -> 1, "method" -> "notifications/cancelled" |>,
        <| "jsonrpc" -> "2.0", "method" -> "tools/call" |>,
        <| "jsonrpc" -> "2.0", "id" -> Null, "method" -> "tools/call" |>,
        <| "jsonrpc" -> "2.0", "id" -> "x", "result" -> <| |> |>,
        <| "jsonrpc" -> "2.0", "id" -> Null, "error" -> <| "code" -> -32700 |> |>,
        <| "jsonrpc" -> "2.0", "id" -> 7, "method" -> Null |>,
        <| "jsonrpc" -> "2.0", "id" -> 8, "method" -> { "tools/list" } |>,
        <| "jsonrpc" -> "2.0", "id" -> <| |>, "method" -> "ping" |>,
        <| "jsonrpc" -> "2.0", "id" -> 9, "result" -> <| |>, "error" -> <| |> |>,
        <| "jsonrpc" -> "2.0", "id" -> 10 |>
    },
    {
        "Request", "Request", "Request",
        "Notification", "Notification", "Notification", "Notification",
        "Response", "Response",
        "Invalid", "Invalid", "Invalid", "Invalid", "Invalid"
    },
    SameTest -> MatchQ,
    TestID   -> "JSONRPCMessageType"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Secrets*)
(* Values that can be tokens are redacted from what messages show, also inside held expressions (redactSecrets, which
   Tests/InternalFailureFormatting.wlt tests further). *)
VerificationTest[
    With[
        {
            text = ToString[
                Wolfram`AgentTools`Common`redactSecrets @ {
                    HoldForm @ f[
                        "Authentication" -> "secret1",
                        Authentication :> "secret2",
                        { "Token" -> "secret3" },
                        <| "x" -> <| "authorization" -> "secret4" |>, "keep" -> 1 |>
                    ],
                    <| "ID" -> "keep", "Token" -> "secret5", "Authentication" -> <| "Token" -> "secret6" |> |>
                },
                InputForm
            ]
        },
        { StringFreeQ[ text, "secret" ], StringCount[ text, "keep" ], StringCount[ text, "<redacted>" ] }
    ],
    { True, 2, 6 },
    SameTest -> MatchQ,
    TestID   -> "RedactSecrets"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Starting and Stopping*)
VerificationTest[
    $socketServer = StartMCPSocketServer[ $socketTestServerObject, "KeepAliveInterval" -> 0.5 ],
    _MCPSocketServerObject,
    SameTest -> MatchQ,
    TestID   -> "Start"
]

VerificationTest[
    $socketServer[ { "Name", "Path", "Running", "PendingRequests", "Server" } ],
    <|
        "Name"            -> "SocketServerTest",
        "Path"            -> "/mcp",
        "Running"         -> True,
        "PendingRequests" -> 0,
        "Server"          -> _MCPServerObject
    |>,
    SameTest -> MatchQ,
    TestID   -> "Properties"
]

VerificationTest[
    With[ { port = $socketServer[ "Port" ] },
        {
            IntegerQ @ port,
            $socketServer[ "URL" ] === "http://127.0.0.1:" <> ToString @ port <> "/mcp",
            StringMatchQ[ $socketServer[ "Token" ], Repeated[ HexadecimalCharacter, { 64 } ] ],
            StringMatchQ[ $socketServer[ "ID" ], Repeated[ HexadecimalCharacter | "-", { 36 } ] ],
            MatchQ[ $socketServer[ "Listener" ], _SocketListener ]
        }
    ],
    { True, True, True, True, True },
    SameTest -> MatchQ,
    TestID   -> "Properties-Values"
]

VerificationTest[
    {
        Sort @ $socketServer[ "Properties" ],
        AllTrue[ $socketServer[ "Properties" ], ! MissingQ @ $socketServer[ # ] & ],
        $socketServer[ "NoSuchProperty" ]
    },
    {
        {
            "ID", "JSONConfiguration", "Listener", "Name", "Path", "PendingRequests", "Port", "Properties", "Running",
            "Server", "Token", "URL"
        },
        True,
        Missing[ "UnknownProperty", "NoSuchProperty" ]
    },
    SameTest -> MatchQ,
    TestID   -> "Properties-List"
]

VerificationTest[
    Developer`ReadRawJSONString @ $socketServer[ "JSONConfiguration" ],
    <|
        "type"    -> "http",
        "url"     -> $socketServer[ "URL" ],
        "headers" -> <| "Authorization" -> "Bearer " <> $socketServer[ "Token" ] |>
    |>,
    SameTest -> MatchQ,
    TestID   -> "Properties-JSONConfiguration"
]

(* The listener binds 127.0.0.1 only *)
VerificationTest[
    $socketServer[ "Listener" ][ "Socket" ][ "DestinationIPAddress" ],
    { IPAddress[ "127.0.0.1" ] } | IPAddress[ "127.0.0.1" ] | "127.0.0.1" | { "127.0.0.1" },
    SameTest -> MatchQ,
    TestID   -> "Listener-Loopback"
]

VerificationTest[
    ToBoxes @ $socketServer,
    _InterpretationBox,
    SameTest -> MatchQ,
    TestID   -> "Formatting"
]

VerificationTest[
    StartMCPSocketServer[ $socketTestServerObject, "Port" -> $socketServer[ "Port" ] ],
    _Failure,
    { StartMCPSocketServer::SocketServerListenFailed },
    SameTest -> MatchQ,
    TestID   -> "Start-PortInUse"
]

VerificationTest[
    {
        StartMCPSocketServer[ $socketTestServerObject, "Port" -> 0 ],
        StartMCPSocketServer[ $socketTestServerObject, "Path" -> "mcp" ],
        StartMCPSocketServer[ $socketTestServerObject, "Authentication" -> "has space" ],
        StartMCPSocketServer[ $socketTestServerObject, "KeepAliveInterval" -> -1 ],
        StartMCPSocketServer[ $socketTestServerObject, "ToolOptions" -> { } ],
        StartMCPSocketServer[ $socketTestServerObject, "EvaluationFunction" -> "notAFunction" ],
        StartMCPSocketServer[ $socketTestServerObject, "EvaluationFunction" -> None ]
    },
    { _Failure, _Failure, _Failure, _Failure, _Failure, _Failure, _Failure },
    {
        StartMCPSocketServer::InvalidSocketServerPort,
        StartMCPSocketServer::InvalidSocketServerPath,
        StartMCPSocketServer::InvalidSocketServerAuthentication,
        StartMCPSocketServer::InvalidKeepAliveInterval,
        StartMCPSocketServer::InvalidToolOptions,
        StartMCPSocketServer::InvalidSocketServerEvaluationFunction,
        StartMCPSocketServer::InvalidSocketServerEvaluationFunction
    },
    SameTest -> MatchQ,
    TestID   -> "Start-InvalidOptions"
]

(* Values that cannot be authentication functions are rejected, rather than starting a server that refuses every
   request (False was meant to switch authentication off). *)
VerificationTest[
    StartMCPSocketServer[ $socketTestServerObject, "Authentication" -> # ] & /@ { False, { "token" } },
    { _Failure, _Failure },
    { StartMCPSocketServer::InvalidSocketServerAuthentication, StartMCPSocketServer::InvalidSocketServerAuthentication },
    SameTest -> MatchQ,
    TestID   -> "Start-InvalidAuthentication"
]

(* A maintenance task that cannot be submitted fails the start, which stops the server again: it would otherwise run
   without keep-alives, time-outs, or the cleanup of calls whose clients left. *)
VerificationTest[
    Module[ { servers, sockets, logs, result },
        servers = Keys @ Wolfram`AgentToolsState`SocketServer`$servers;
        sockets = Length @ Sockets[ ];
        logs    = CreateDirectory[ ];
        result  = Block[
            { SessionSubmit = $Failed &, Wolfram`AgentTools`Common`Private`$internalFailureLogDirectory = logs },
            StartMCPSocketServer @ $socketTestServerObject
        ];
        DeleteDirectory[ logs, DeleteContents -> True ];
        { result, Complement[ Keys @ Wolfram`AgentToolsState`SocketServer`$servers, servers ], Length @ Sockets[ ] === sockets }
    ],
    { Failure[ "AgentTools::Internal", _ ], { }, True },
    { General::AgentToolsInternal },
    SameTest -> MatchQ,
    TestID   -> "Start-TaskNotSubmitted"
]

VerificationTest[
    StartMCPSocketServer[ "NoSuchServer" <> CreateUUID[ ] ],
    _Failure,
    { StartMCPSocketServer::MCPServerNotFound },
    SameTest -> MatchQ,
    TestID   -> "Start-UnknownServerName"
]

VerificationTest[
    StartMCPSocketServer[ 123 ],
    _Failure,
    { StartMCPSocketServer::InvalidArguments },
    SameTest -> MatchQ,
    TestID   -> "Start-InvalidArguments"
]

(* Messages and failures never show an authentication token: not an invalid one, not one among invalid arguments. *)
VerificationTest[
    Module[ { failures },
        failures = Quiet @ {
            StartMCPSocketServer[ $socketTestServerObject, "Authentication" -> "secret-token-1\n" ],
            StartMCPSocketServer[ $Failed, "Authentication" -> "secret-token-2" ],
            StartMCPSocketServer[ $socketTestServerObject, 5, Authentication -> "secret-token-3" ],
            MCPSocketServerObject @ <| "ID" -> "x", "Token" -> "secret-token-4" |>
        };
        {
            failures,
            AllTrue[ failures, StringQ @ #[ "Message" ] & ],
            StringFreeQ[ ToString[ { failures, #[ "Message" ] & /@ failures }, InputForm ], "secret-token" ]
        }
    ],
    { { _Failure, _Failure, _Failure, _Failure }, True, True },
    SameTest -> MatchQ,
    TestID   -> "Secrets-NotInMessages"
]

(* A server on a chosen port with a chosen path, stopped with DeleteObject. *)
VerificationTest[
    Module[ { first, port, server, result },
        first = StartMCPSocketServer[ $socketTestServerObject ];
        port  = first[ "Port" ];
        DeleteObject @ first;
        server = StartMCPSocketServer[ $socketTestServerObject, "Port" -> port, "Path" -> "/other" ];
        result = {
            server[ "Port" ] === port,
            server[ "URL" ] === "http://127.0.0.1:" <> ToString @ port <> "/other",
            socketTestJSON[ server, socketTestBody[ "ping", 1 ] ],
            DeleteObject @ server,
            server[ "Running" ],
            DeleteObject @ server,
            server[ "Port" ] === port
        };
        result
    ],
    { True, True, <| "jsonrpc" -> "2.0", "id" -> 1, "result" -> <| |> |>, Null, False, Null, True },
    SameTest -> MatchQ,
    TestID   -> "Start-PortAndPath-Stop"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Authentication*)
VerificationTest[
    With[ { response = socketTestExchange[ $socketServer, socketTestBody[ "ping", 1 ], "Headers" -> { "Authorization" -> None } ] },
        { response[ "Status" ], response[ "Headers", "www-authenticate" ] }
    ],
    { 401, "Bearer" },
    SameTest -> MatchQ,
    TestID   -> "Auth-Automatic-Missing-401"
]

VerificationTest[
    {
        socketTestStatus[ $socketServer, socketTestBody[ "ping", 1 ], "Headers" -> { "Authorization" -> "Bearer wrong" } ],
        socketTestStatus[ $socketServer, socketTestBody[ "ping", 1 ], "Headers" -> { "Authorization" -> "Basic " <> $socketServer[ "Token" ] } ],
        socketTestStatus[ $socketServer, socketTestBody[ "ping", 1 ], "Headers" -> { "Authorization" -> "bearer " <> $socketServer[ "Token" ] } ]
    },
    { 401, 401, 200 },
    SameTest -> MatchQ,
    TestID   -> "Auth-Automatic-Tokens"
]

VerificationTest[
    Module[ { server, result },
        server = StartMCPSocketServer[ $socketTestServerObject, "Authentication" -> None ];
        result = {
            server[ "Token" ],
            socketTestStatus[ server, socketTestBody[ "ping", 1 ] ],
            socketTestStatus[ server, socketTestBody[ "ping", 1 ], "Headers" -> { "Authorization" -> "Bearer anything" } ],
            Developer`ReadRawJSONString[ server[ "JSONConfiguration" ] ][ "headers" ]
        };
        DeleteObject @ server;
        result
    ],
    { None, 200, 200, <| |> },
    SameTest -> MatchQ,
    TestID   -> "Auth-None"
]

VerificationTest[
    Module[ { server, result },
        server = StartMCPSocketServer[ $socketTestServerObject, "Authentication" -> "my-token" ];
        result = {
            server[ "Token" ],
            socketTestStatus[ server, socketTestBody[ "ping", 1 ] ],
            socketTestStatus[ server, socketTestBody[ "ping", 1 ], "Headers" -> { "Authorization" -> "Bearer my-tokeN" } ]
        };
        DeleteObject @ server;
        result
    ],
    { "my-token", 200, 401 },
    SameTest -> MatchQ,
    TestID   -> "Auth-String"
]

(* A function decides from the bearer token, or None without one; anything but True refuses the request (including a
   Throw or an abort, which must not escape the handler: the abort would abort this test). *)
VerificationTest[
    Module[ { seen = { }, server, result },
        server = StartMCPSocketServer[
            $socketTestServerObject,
            "Authentication" -> Function[
                AppendTo[ seen, # ];
                Switch[ #, "good", True, "throw", Throw[ 1 ], "abort", (Abort[ ]; True), _, "yes" ]
            ]
        ];
        result = {
            server[ "Token" ],
            socketTestStatus[ server, socketTestBody[ "ping", 1 ], "Headers" -> { "Authorization" -> "Bearer good" } ],
            socketTestStatus[ server, socketTestBody[ "ping", 1 ], "Headers" -> { "Authorization" -> "Bearer other" } ],
            socketTestStatus[ server, socketTestBody[ "ping", 1 ] ],
            socketTestStatus[ server, socketTestBody[ "ping", 1 ], "Headers" -> { "Authorization" -> "Bearer throw" } ],
            socketTestStatus[ server, socketTestBody[ "ping", 1 ], "Headers" -> { "Authorization" -> "Bearer abort" } ]
        };
        DeleteObject @ server;
        { result, seen }
    ],
    { { None, 200, 401, 401, 401, 401 }, { "good", "other", None, "throw", "abort" } },
    SameTest -> MatchQ,
    TestID   -> "Auth-Function"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Transport Validation*)
VerificationTest[
    {
        socketTestStatus[ $socketServer, socketTestBody[ "ping", 1 ], "Target" -> "/other" ],
        socketTestStatus[ $socketServer, socketTestBody[ "ping", 1 ], "Target" -> "/mcp/" ],
        socketTestStatus[ $socketServer, socketTestBody[ "ping", 1 ], "Target" -> "/mcp" ],
        socketTestStatus[ $socketServer, socketTestBody[ "ping", 1 ], "Target" -> "/mcp?a=1&b=2" ]
    },
    { 404, 404, 200, 200 },
    SameTest -> MatchQ,
    TestID   -> "Validation-Path"
]

VerificationTest[
    Map[
        With[ { response = socketTestExchange[ $socketServer, "", "Method" -> # ] },
            { response[ "Status" ], response[ "Headers", "allow" ] }
        ] &,
        { "GET", "DELETE", "PUT", "OPTIONS" }
    ],
    ConstantArray[ { 405, "POST" }, 4 ],
    SameTest -> MatchQ,
    TestID   -> "Validation-Method-405"
]

VerificationTest[
    {
        socketTestStatus[ $socketServer, socketTestBody[ "ping", 1 ], "Headers" -> { "Host" -> "localhost:" <> ToString @ $socketServer[ "Port" ] } ],
        socketTestStatus[ $socketServer, socketTestBody[ "ping", 1 ], "Headers" -> { "Host" -> "evil.example:" <> ToString @ $socketServer[ "Port" ] } ],
        socketTestStatus[ $socketServer, socketTestBody[ "ping", 1 ], "Headers" -> { "Host" -> "127.0.0.1" } ],
        socketTestStatus[ $socketServer, socketTestBody[ "ping", 1 ], "Headers" -> { "Host" -> None } ]
    },
    { 200, 403, 403, 403 },
    SameTest -> MatchQ,
    TestID   -> "Validation-Host-403"
]

VerificationTest[
    {
        socketTestStatus[ $socketServer, socketTestBody[ "ping", 1 ], "Headers" -> { "Origin" -> "http://127.0.0.1:" <> ToString @ $socketServer[ "Port" ] } ],
        socketTestStatus[ $socketServer, socketTestBody[ "ping", 1 ], "Headers" -> { "Origin" -> "http://evil.example" } ],
        socketTestStatus[ $socketServer, socketTestBody[ "ping", 1 ], "Headers" -> { "Origin" -> "null" } ]
    },
    { 200, 403, 403 },
    SameTest -> MatchQ,
    TestID   -> "Validation-Origin-403"
]

(* The Origin is checked before the token, so a cross-site request learns nothing about it. *)
VerificationTest[
    socketTestStatus[ $socketServer, socketTestBody[ "ping", 1 ], "Headers" -> { "Origin" -> "http://evil.example", "Authorization" -> None } ],
    403,
    SameTest -> MatchQ,
    TestID   -> "Validation-Origin-BeforeAuth"
]

VerificationTest[
    {
        socketTestStatus[ $socketServer, socketTestBody[ "ping", 1 ], "Headers" -> { "Accept" -> "text/plain" } ],
        socketTestStatus[ $socketServer, socketTestBody[ "ping", 1 ], "Headers" -> { "Accept" -> None } ],
        socketTestStatus[ $socketServer, socketTestBody[ "ping", 1 ], "Headers" -> { "Accept" -> "application/json" } ]
    },
    { 406, 200, 200 },
    SameTest -> MatchQ,
    TestID   -> "Validation-Accept-406"
]

VerificationTest[
    Map[
        With[ { response = socketTestExchange[ $socketServer, # ] }, { response[ "Status" ], response[ "JSON", "error", "code" ] } ] &,
        { "{nope", "", "[" <> socketTestBody[ "ping", 1 ] <> "]", "42" }
    ],
    { { 400, -32700 }, { 400, -32700 }, { 400, -32600 }, { 400, -32600 } },
    SameTest -> MatchQ,
    TestID   -> "Validation-Body-400"
]

VerificationTest[
    {
        socketTestStatus[ $socketServer, socketTestBody[ "ping", 1 ], "Headers" -> { "MCP-Protocol-Version" -> "1999-01-01" } ],
        socketTestStatus[ $socketServer, socketTestBody[ "ping", 1 ], "Headers" -> { "mcp-protocol-version" -> "2025-06-18" } ],
        (* initialize negotiates the version, so its header is not checked *)
        socketTestStatus[ $socketServer, socketTestBody[ "initialize", 1, <| "protocolVersion" -> "2025-06-18" |> ], "Headers" -> { "MCP-Protocol-Version" -> "1999-01-01" } ]
    },
    { 400, 200, 200 },
    SameTest -> MatchQ,
    TestID   -> "Validation-ProtocolVersion-400"
]

(* Requests that cannot be framed get an error, and the connection is closed. *)
VerificationTest[
    Module[ { exchange },
        exchange = Function[ bytes,
            Module[ { client, response },
                client = socketTestConnect @ $socketServer;
                socketTestSend[ client, bytes ];
                response = socketTestRead @ client;
                socketTestClose @ client;
                { response[ "Status" ], response[ "Headers", "connection" ] }
            ]
        ];
        {
            exchange @ StringToByteArray[ "GARBAGE\r\n\r\n" ],
            exchange @ StringToByteArray[ "POST /mcp HTTP/1.1\r\nTransfer-Encoding: chunked\r\n\r\n0\r\n\r\n" ],
            exchange @ StringToByteArray[ "POST /mcp HTTP/1.1\r\nContent-Length: " <> ToString[ 8 * 1024^2 + 1 ] <> "\r\n\r\n" ],
            exchange @ StringToByteArray[ "POST /mcp HTTP/1.1\r\nX-Big: " <> StringRepeat[ "a", 70000 ] ]
        }
    ],
    { { 400, "close" }, { 501, "close" }, { 413, "close" }, { 431, "close" } },
    SameTest -> MatchQ,
    TestID   -> "Validation-Framing-Errors"
]

(* A request that its head refuses is answered at once, before its body arrives, and its connection is closed: a client
   that may not use the server cannot make it buffer a body (nor send a "100 Continue" first). *)
VerificationTest[
    Module[ { exchange },
        exchange = Function[ headers,
            Module[ { client, response },
                client = socketTestConnect @ $socketServer;
                (* the head of a request with a large body, but none of the body *)
                socketTestSend[
                    client,
                    socketTestRequest[ $socketServer, "", "Headers" -> Prepend[ headers, "Content-Length" -> "1000000" ] ]
                ];
                response = socketTestRead[ client, 2 ];
                socketTestClose @ client;
                Replace[ response, r_Association :> { r[ "Status" ], r[ "Headers", "connection" ] } ]
            ]
        ];
        {
            exchange @ { "Host" -> "evil.example:" <> ToString @ $socketServer[ "Port" ] },
            exchange @ { "Origin" -> "http://evil.example" },
            exchange @ { "Authorization" -> None },
            exchange @ { "Authorization" -> None, "Expect" -> "100-continue" },
            exchange @ { "Accept" -> "text/plain" }
        }
    ],
    { { 403, "close" }, { 403, "close" }, { 401, "close" }, { 401, "close" }, { 406, "close" } },
    SameTest -> MatchQ,
    TestID   -> "Validation-HeadRefusedBeforeBody"
]

(* Refusals close the connection, so a client that sends requests without reading the responses cannot make the server
   queue them: only the first of several pipelined requests is answered. *)
VerificationTest[
    Module[ { client, first, rest },
        client = socketTestConnect @ $socketServer;
        socketTestSend[ client, StringToByteArray @ StringRepeat[ "POST /x HTTP/1.1\r\n\r\n", 3 ] ];
        first = socketTestRead @ client;
        rest  = socketTestQuiet[ client, 0.5 ];
        socketTestClose @ client;
        { first[ "Status" ], first[ "Headers", "connection" ], rest }
    ],
    { 404, "close", "" },
    SameTest -> MatchQ,
    TestID   -> "Validation-RefusalClosesConnection"
]

(* OpenCode probes the endpoint with GET on a connection that it then uses again: the 405 keeps the connection of a client
   that may use the server, and closes it for any other. *)
VerificationTest[
    Module[ { client, probe, ping, refused },
        client = socketTestConnect @ $socketServer;
        socketTestSend[ client, socketTestRequest[ $socketServer, "", "Method" -> "GET" ] ];
        probe = socketTestRead @ client;
        socketTestSend[ client, socketTestRequest[ $socketServer, socketTestBody[ "ping", 1 ] ] ];
        ping = socketTestRead @ client;
        socketTestClose @ client;
        refused = socketTestExchange[ $socketServer, "", "Method" -> "GET", "Headers" -> { "Authorization" -> None } ];
        {
            probe[ "Status" ],
            probe[ "Headers", "keep-alive" ],
            ping[ "JSON", "id" ],
            refused[ "Status" ],
            refused[ "Headers", "connection" ]
        }
    ],
    { 405, "timeout=300", 1, 405, "close" },
    SameTest -> MatchQ,
    TestID   -> "Validation-Method-405-KeepAlive"
]

(* Errors in the body close the connection too. *)
VerificationTest[
    With[ { response = socketTestExchange[ $socketServer, "{nope" ] },
        { response[ "Status" ], response[ "Headers", "connection" ] }
    ],
    { 400, "close" },
    SameTest -> MatchQ,
    TestID   -> "Validation-Body-400-Close"
]

(* A message with an id that is neither a request nor a response gets an error with that id, since its client may be
   waiting for a response to it. *)
VerificationTest[
    Map[
        With[ { response = socketTestExchange[ $socketServer, # ] },
            { response[ "Status" ], response[ "JSON", "id" ], response[ "JSON", "error", "code" ] }
        ] &,
        {
            "{\"jsonrpc\":\"2.0\",\"id\":7,\"method\":null}",
            "{\"jsonrpc\":\"2.0\",\"id\":8,\"method\":[\"tools/list\"]}",
            "{\"jsonrpc\":\"2.0\",\"id\":\"r\",\"result\":{},\"error\":{}}",
            "{\"jsonrpc\":\"2.0\",\"id\":{\"a\":1},\"method\":\"ping\"}"
        }
    ],
    { { 400, 7, -32600 }, { 400, 8, -32600 }, { 400, "r", -32600 }, { 400, Null, -32600 } },
    SameTest -> MatchQ,
    TestID   -> "Validation-InvalidMessage-32600"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Methods*)
VerificationTest[
    $socketInitialize = socketTestExchange[
        $socketServer,
        socketTestBody[ "initialize", 0, <| "protocolVersion" -> "2025-06-18", "clientInfo" -> <| "name" -> "opencode" |>, "capabilities" -> <| "roots" -> <| |> |> |> ]
    ];
    { $socketInitialize[ "Status" ], $socketInitialize[ "Headers", "content-type" ], $socketInitialize[ "JSON", "result" ] },
    {
        200,
        "application/json",
        KeyValuePattern @ {
            "protocolVersion" -> "2025-06-18",
            "instructions"    -> "Instructions for the socket server test.",
            "serverInfo"      -> <| "name" -> "SocketServerTest", "version" -> _String |>,
            "capabilities"    -> KeyValuePattern[ "tools" -> _Association ]
        }
    },
    SameTest -> MatchQ,
    TestID   -> "Initialize"
]

(* The server is stateless: no session ID. *)
VerificationTest[
    KeyExistsQ[ $socketInitialize[ "Headers" ], "mcp-session-id" ],
    False,
    SameTest -> MatchQ,
    TestID   -> "Initialize-NoSessionID"
]

(* MCP Apps are not supported: initialize never advertises the UI extension, not even to a client that supports it. *)
VerificationTest[
    socketTestJSON[
        $socketServer,
        socketTestBody[
            "initialize",
            0,
            <|
                "protocolVersion" -> "2025-06-18",
                "clientInfo"      -> <| "name" -> "ui-client" |>,
                "capabilities"    -> <|
                    "extensions" -> <| "io.modelcontextprotocol/ui" -> <| "mimeTypes" -> { "text/html;profile=mcp-app" } |> |>
                |>
            |>
        ]
    ][ "result", "capabilities" ],
    KeyValuePattern[ "tools" -> _Association ]? (! KeyExistsQ[ #, "extensions" ] &),
    SameTest -> MatchQ,
    TestID   -> "Initialize-NoMCPAppsExtension"
]

(* Requests leave the kernel's state alone: initialize sets the client name, capabilities and (for most clients, in the
   stdio transport) switches off messages, and tool calls bind the tool options. *)
VerificationTest[
    Block[ { $Messages = Streams[ "stdout" ] }, Module[ { before, after },
        before = socketTestGlobals[ ];
        Scan[
            socketTestExchange[ $socketServer, # ] &,
            {
                socketTestBody[ "initialize", 0, <| "clientInfo" -> <| "name" -> "opencode" |>, "capabilities" -> <| "roots" -> <| |> |> |> ],
                socketTestBody[ "initialize", 1, <| "clientInfo" -> <| "name" -> "claude-ai" |> |> ],
                socketTestBody[ "notifications/initialized" ],
                socketTestBody[ "tools/list", 2 ],
                socketTestBody[ "tools/call", 3, <| "name" -> "Echo", "arguments" -> <| "text" -> "hi" |> |> ],
                socketTestBody[ "prompts/get", 4, <| "name" -> "Greeting" |> ]
            }
        ];
        after = socketTestGlobals[ ];
        { before === after, $Messages === Streams[ "stdout" ] }
    ] ],
    { True, True },
    SameTest -> MatchQ,
    TestID   -> "GlobalState-Unchanged"
]

VerificationTest[
    {
        socketTestExchange[ $socketServer, socketTestBody[ "notifications/initialized" ] ][[ { "Status", "Body" } ]],
        socketTestExchange[ $socketServer, socketTestBody[ "ping", Null ] ][[ { "Status", "Body" } ]],
        (* a JSON-RPC response from the client *)
        socketTestExchange[ $socketServer, "{\"jsonrpc\":\"2.0\",\"id\":\"x\",\"result\":{}}" ][[ { "Status", "Body" } ]]
    },
    ConstantArray[ <| "Status" -> 202, "Body" -> "" |>, 3 ],
    SameTest -> MatchQ,
    TestID   -> "Notifications-202"
]

(* A request without an id (or with a null id) owes no response, and it is not evaluated: a tools/call never runs in the
   handler, and never bypasses the evaluation function. *)
VerificationTest[
    Module[ { ran = { }, calls = 0, server, result },
        server = StartMCPSocketServer[
            MCPServerObject @ <|
                "Name"         -> "SocketServerNoIDTest",
                "Location"     -> None,
                "LLMEvaluator" -> <| "Tools" -> { LLMTool[ "Record", { "text" -> "String" }, (AppendTo[ ran, #text ]; "ok") & ] } |>
            |>,
            "EvaluationFunction" -> Function[ info, calls++; socketTestRun @ info ]
        ];
        result = {
            socketTestStatus[ server, socketTestBody[ "tools/call", None, <| "name" -> "Record", "arguments" -> <| "text" -> "none" |> |> ] ],
            socketTestStatus[ server, socketTestBody[ "tools/call", Null, <| "name" -> "Record", "arguments" -> <| "text" -> "null" |> |> ] ],
            socketTestJSON[ server, socketTestBody[ "tools/call", 1, <| "name" -> "Record", "arguments" -> <| "text" -> "one" |> |> ] ][ "result", "isError" ]
        };
        DeleteObject @ server;
        { result, ran, calls }
    ],
    { { 202, 202, False }, { "one" }, 1 },
    SameTest -> MatchQ,
    TestID   -> "Notifications-RequestWithoutID-NotEvaluated"
]

VerificationTest[
    socketTestJSON[ $socketServer, socketTestBody[ "ping", "p" ] ],
    <| "jsonrpc" -> "2.0", "id" -> "p", "result" -> <| |> |>,
    SameTest -> MatchQ,
    TestID   -> "Ping"
]

VerificationTest[
    socketTestJSON[ $socketServer, socketTestBody[ "tools/list", 1 ] ][[ "result", "tools", All, "name" ]],
    { "Echo", "Aborter", "Sleep" },
    SameTest -> MatchQ,
    TestID   -> "ToolsList"
]

VerificationTest[
    socketTestJSON[ $socketServer, socketTestBody[ "prompts/list", 1 ] ][[ "result", "prompts", All, "name" ]],
    { "Greeting" },
    SameTest -> MatchQ,
    TestID   -> "PromptsList"
]

VerificationTest[
    socketTestJSON[ $socketServer, socketTestBody[ "no/such/method", 1 ] ][ "error", "code" ],
    -32601,
    SameTest -> MatchQ,
    TestID   -> "UnknownMethod-32601"
]

(* With the default evaluation function, tool calls are evaluated in the handler and answered as JSON. *)
VerificationTest[
    With[ { response = socketTestExchange[ $socketServer, socketTestBody[ "tools/call", 5, <| "name" -> "Echo", "arguments" -> <| "text" -> "h\[Alpha]llo \:2713" |> |> ] ] },
        { response[ "Status" ], response[ "Headers", "content-type" ], response[ "JSON" ] }
    ],
    {
        200,
        "application/json",
        <| "jsonrpc" -> "2.0", "id" -> 5, "result" -> <| "content" -> { <| "type" -> "text", "text" -> "h\[Alpha]llo \:2713" |> }, "isError" -> False |> |>
    },
    SameTest -> MatchQ,
    TestID   -> "ToolsCall-Immediate"
]

VerificationTest[
    socketTestJSON[ $socketServer, socketTestBody[ "tools/call", 6, <| "name" -> "Aborter", "arguments" -> <| |> |> ] ][ "result" ],
    <| "content" -> { <| "type" -> "text", "text" -> "The tool call was aborted by the user." |> }, "isError" -> True |>,
    SameTest -> MatchQ,
    TestID   -> "ToolsCall-Immediate-Abort"
]

(* An abort of the evaluation that the handler interrupted (here this test's TimeConstrained) while a tool runs in the
   handler aborts the tool, and still reaches that evaluation. *)
VerificationTest[
    Module[ { client, timed, response },
        client = socketTestConnect @ $socketServer;
        timed  = TimeConstrained[
            socketTestSend[
                client,
                socketTestRequest[ $socketServer, socketTestBody[ "tools/call", 7, <| "name" -> "Sleep", "arguments" -> <| "seconds" -> 3 |> |> ] ]
            ];
            socketTestRead[ client, 10 ],
            1
        ];
        response = socketTestRead[ client, 10 ];
        socketTestClose @ client;
        { timed, response[ "JSON", "result" ] }
    ],
    { $Aborted, <| "content" -> { <| "type" -> "text", "text" -> "The tool call was aborted by the user." |> }, "isError" -> True |> },
    SameTest -> MatchQ,
    TestID   -> "ToolsCall-Immediate-ExternalAbort"
]

VerificationTest[
    {
        socketTestJSON[ $socketServer, socketTestBody[ "tools/call", 7, <| "name" -> "NoSuchTool", "arguments" -> <| |> |> ] ][ "result", "isError" ],
        socketTestJSON[ $socketServer, socketTestBody[ "tools/call", 8, <| "arguments" -> <| |> |> ] ][ "error", "code" ],
        socketTestJSON[ $socketServer, socketTestBody[ "tools/call", 9, <| "name" -> "Echo", "arguments" -> { 1 } |> ] ][ "error", "code" ]
    },
    { True, -32602, -32602 },
    SameTest -> MatchQ,
    TestID   -> "ToolsCall-Invalid"
]

VerificationTest[
    {
        socketTestJSON[ $socketServer, socketTestBody[ "prompts/get", 1, <| "name" -> "Greeting" |> ] ][ "result", "messages" ],
        socketTestJSON[ $socketServer, socketTestBody[ "prompts/get", 2, <| "name" -> "NoSuchPrompt" |> ] ][ "error", "code" ]
    },
    { { <| "role" -> "user", "content" -> <| "type" -> "text", "text" -> "Hello!" |> |> }, -32602 },
    SameTest -> MatchQ,
    TestID   -> "PromptsGet"
]

(* A client that only accepts event streams gets its response as a single event. *)
VerificationTest[
    With[ { response = socketTestExchange[ $socketServer, socketTestBody[ "ping", 1 ], "Headers" -> { "Accept" -> "text/event-stream" } ] },
        { response[ "Status" ], response[ "Headers", "content-type" ], response[ "Events" ], response[ "JSON" ] }
    ],
    {
        200,
        "text/event-stream",
        { <| "event" -> "message", "data" -> _String |> },
        <| "jsonrpc" -> "2.0", "id" -> 1, "result" -> <| |> |>
    },
    SameTest -> MatchQ,
    TestID   -> "EventStreamOnly-Immediate"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Modern Protocol (2026-07-28)*)
(* Modern requests are served statelessly, like in the cloud transport: their results have the fields of modern
   results, and server/discover describes the server (without the MCP Apps extension, which the socket transport does not
   support). *)
VerificationTest[
    {
        socketTestJSON[ $socketServer, socketTestModernBody[ "server/discover", 1 ], "Headers" -> socketTestModernHeaders[ "server/discover" ] ][ "result" ],
        socketTestJSON[ $socketServer, socketTestModernBody[ "tools/list", 2 ], "Headers" -> socketTestModernHeaders[ "tools/list" ] ][ "result" ]
    },
    {
        KeyValuePattern @ {
            "supportedVersions" -> { "2026-07-28", __String },
            "capabilities"      -> <| "prompts" -> <| |>, "tools" -> <| |> |>,
            "resultType"        -> "complete",
            "_meta"             -> KeyValuePattern[ "io.modelcontextprotocol/serverInfo" -> KeyValuePattern[ "name" -> "SocketServerTest" ] ]
        },
        KeyValuePattern @ { "tools" -> { __Association }, "resultType" -> "complete", "ttlMs" -> _Integer, "cacheScope" -> "private" }
    },
    SameTest -> MatchQ,
    TestID   -> "Modern-Results"
]

(* A modern tools/call, which the default evaluation function answers at once. *)
VerificationTest[
    socketTestJSON[
        $socketServer,
        socketTestModernBody[ "tools/call", 3, <| "name" -> "Echo", "arguments" -> <| "text" -> "modern" |> |> ],
        "Headers" -> socketTestModernHeaders[ "tools/call", "Echo" ]
    ][ "result" ],
    KeyValuePattern @ {
        "content"    -> { <| "type" -> "text", "text" -> "modern" |> },
        "isError"    -> False,
        "resultType" -> "complete",
        "_meta"      -> KeyValuePattern[ "io.modelcontextprotocol/serverInfo" -> KeyValuePattern[ "name" -> "SocketServerTest" ] ]
    },
    SameTest -> MatchQ,
    TestID   -> "Modern-ToolsCall"
]

(* Errors of modern requests: an unsupported version and headers that don't match the body get a 400, and a method that
   the server does not implement gets its -32601 error with a 404. *)
VerificationTest[
    Module[ { exchange },
        exchange = Function[ { body, headers },
            With[ { response = socketTestExchange[ $socketServer, body, "Headers" -> headers ] },
                { response[ "Status" ], response[ "JSON", "error", "code" ] }
            ]
        ];
        {
            exchange[
                StringReplace[ socketTestModernBody[ "tools/list", 4 ], "2026-07-28" -> "2099-01-01" ],
                { "MCP-Protocol-Version" -> "2099-01-01", "Mcp-Method" -> "tools/list" }
            ],
            exchange[ socketTestModernBody[ "tools/list", 5 ], socketTestModernHeaders[ "prompts/list" ] ],
            exchange[ socketTestModernBody[ "tools/call", 6, <| "name" -> "Echo", "arguments" -> <| "text" -> "x" |> |> ], socketTestModernHeaders[ "tools/call", "Other" ] ],
            exchange[ socketTestModernBody[ "subscriptions/listen", 7 ], socketTestModernHeaders[ "subscriptions/listen" ] ]
        }
    ],
    { { 400, -32022 }, { 400, -32020 }, { 400, -32020 }, { 404, -32601 } },
    SameTest -> MatchQ,
    TestID   -> "Modern-Errors"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*HTTP Framing*)

(* Several requests on one connection *)
VerificationTest[
    Module[ { client, responses },
        client = socketTestConnect @ $socketServer;
        responses = Table[
            socketTestSend[ client, socketTestRequest[ $socketServer, socketTestBody[ "ping", i ] ] ];
            socketTestRead[ client ][ "JSON", "id" ],
            { i, 3 }
        ];
        socketTestClose @ client;
        responses
    ],
    { 1, 2, 3 },
    SameTest -> MatchQ,
    TestID   -> "Framing-KeepAlive"
]

(* Pipelined requests in a single write are answered in order *)
VerificationTest[
    Module[ { client, responses },
        client = socketTestConnect @ $socketServer;
        socketTestSend[ client, Join @@ Table[ socketTestRequest[ $socketServer, socketTestBody[ "ping", i ] ], { i, 3 } ] ];
        responses = Table[ socketTestRead[ client ][ "JSON", "id" ], 3 ];
        socketTestClose @ client;
        responses
    ],
    { 1, 2, 3 },
    SameTest -> MatchQ,
    TestID   -> "Framing-Pipelining"
]

(* A request that arrives one byte at a time *)
VerificationTest[
    Module[ { client, bytes, response },
        client = socketTestConnect @ $socketServer;
        bytes  = socketTestRequest[ $socketServer, socketTestBody[ "tools/call", 1, <| "name" -> "Echo", "arguments" -> <| "text" -> "\[Alpha]\[Beta]" |> |> ] ];
        Do[ socketTestSend[ client, ByteArray @ { b } ]; Pause[ 0.001 ], { b, Normal @ bytes } ];
        response = socketTestRead @ client;
        socketTestClose @ client;
        response[[ "JSON", "result", "content", 1, "text" ]]
    ],
    "\[Alpha]\[Beta]",
    SameTest -> MatchQ,
    TestID   -> "Framing-ByteByByte"
]

(* A UTF-8 body split inside a character, across two chunks *)
VerificationTest[
    Module[ { client, bytes, split, response },
        client = socketTestConnect @ $socketServer;
        bytes  = socketTestRequest[ $socketServer, socketTestBody[ "tools/call", 1, <| "name" -> "Echo", "arguments" -> <| "text" -> "x\[Alpha]y" |> |> ] ];
        split  = First @ FirstPosition[ Normal @ bytes, 206 ]; (* the first byte of \[Alpha] *)
        socketTestSend[ client, Take[ bytes, split ] ];
        Pause[ 0.2 ];
        socketTestSend[ client, Drop[ bytes, split ] ];
        response = socketTestRead @ client;
        socketTestClose @ client;
        response[[ "JSON", "result", "content", 1, "text" ]]
    ],
    "x\[Alpha]y",
    SameTest -> MatchQ,
    TestID   -> "Framing-SplitUTF8"
]

(* A body of several chunks *)
VerificationTest[
    Module[ { text },
        text = StringJoin @ ConstantArray[ "0123456789\[Alpha]", 20000 ];
        socketTestJSON[ $socketServer, socketTestBody[ "tools/call", 1, <| "name" -> "Echo", "arguments" -> <| "text" -> text |> |> ] ][[ "result", "content", 1, "text" ]] === text
    ],
    True,
    SameTest -> MatchQ,
    TestID   -> "Framing-LargeBody"
]

VerificationTest[
    Module[ { client, bytes, head, interim, response },
        client = socketTestConnect @ $socketServer;
        bytes  = socketTestRequest[ $socketServer, socketTestBody[ "ping", 1 ], "Headers" -> { "Expect" -> "100-continue" } ];
        head   = First @ FirstPosition[ Partition[ Normal @ bytes, 4, 1 ], { 13, 10, 13, 10 } ] + 3;
        socketTestSend[ client, Take[ bytes, head ] ];
        interim = socketTestRead @ client;
        socketTestSend[ client, Drop[ bytes, head ] ];
        response = socketTestRead @ client;
        socketTestClose @ client;
        { interim[ "Status" ], response[ "Status" ], response[ "JSON", "id" ] }
    ],
    { 100, 200, 1 },
    SameTest -> MatchQ,
    TestID   -> "Framing-ExpectContinue"
]

(* HTTP/1.0 connections are closed after the response unless the client asks to keep them. *)
VerificationTest[
    Module[ { client, response, closed },
        client = socketTestConnect @ $socketServer;
        socketTestSend[ client, socketTestRequest[ $socketServer, socketTestBody[ "ping", 1 ], "Version" -> "HTTP/1.0" ] ];
        response = socketTestRead @ client;
        closed = socketTestEventually[ $socketServer[ "Listener" ][ "Socket" ][ "ConnectedClients" ] === { } ];
        socketTestClose @ client;
        { response[ "Status" ], response[ "Headers", "connection" ], closed }
    ],
    { 200, "close", True },
    SameTest -> MatchQ,
    TestID   -> "Framing-HTTP10-Close"
]

(* An HTTP/1.0 client that asks for a persistent connection is told that it has one, and can use it again. *)
VerificationTest[
    Module[ { client, request, first, second },
        client  = socketTestConnect @ $socketServer;
        request = socketTestRequest[ $socketServer, socketTestBody[ "ping", # ], "Version" -> "HTTP/1.0", "Headers" -> { "Connection" -> "keep-alive" } ] &;
        socketTestSend[ client, request @ 1 ];
        first = socketTestRead @ client;
        socketTestSend[ client, request @ 2 ];
        second = socketTestRead @ client;
        socketTestClose @ client;
        { first[ "Status" ], first[ "Headers", "connection" ], first[ "Headers", "keep-alive" ], second[ "JSON", "id" ] }
    ],
    { 200, "keep-alive", "timeout=300", 2 },
    SameTest -> MatchQ,
    TestID   -> "Framing-HTTP10-KeepAlive"
]

VerificationTest[
    Module[ { client, response },
        client = socketTestConnect @ $socketServer;
        socketTestSend[ client, socketTestRequest[ $socketServer, socketTestBody[ "ping", 1 ], "Headers" -> { "Connection" -> "close" } ] ];
        response = socketTestRead @ client;
        socketTestClose @ client;
        { response[ "Status" ], response[ "Headers", "connection" ] }
    ],
    { 200, "close" },
    SameTest -> MatchQ,
    TestID   -> "Framing-ConnectionClose"
]

VerificationTest[
    socketTestExchange[ $socketServer, socketTestBody[ "ping", 1 ] ][ "Headers", "keep-alive" ],
    "timeout=300",
    SameTest -> MatchQ,
    TestID   -> "Framing-KeepAliveHeader"
]

(* The framing state of connections that were closed is forgotten. *)
VerificationTest[
    socketTestEventually[
        Wolfram`AgentTools`Server`Socket`Private`socketMaintenance @ $socketServer[ "ID" ];
        Select[
            Wolfram`AgentToolsState`SocketServer`$connections,
            #[ "ServerID" ] === $socketServer[ "ID" ] &
        ] === <| |>
    ],
    True,
    SameTest -> MatchQ,
    TestID   -> "Framing-PurgeConnections"
]

(* A partial request (head or body) that gets no more bytes for a while gets a 408 and is closed; idle connections
   between requests are kept. The timeout is shortened for the test. *)
VerificationTest[
    Module[ { partialHead, partialBody, idle, result },
        partialHead = socketTestConnect @ $socketServer;
        socketTestSend[ partialHead, StringToByteArray[ "POST /mcp HTTP/1.1\r\nHost: 127.0.0.1:" <> ToString @ $socketServer[ "Port" ] <> "\r\n" ] ];
        partialBody = socketTestConnect @ $socketServer;
        socketTestSend[ partialBody, Drop[ socketTestRequest[ $socketServer, socketTestBody[ "ping", 1 ] ], -5 ] ];
        idle = socketTestConnect @ $socketServer;
        socketTestSend[ idle, socketTestRequest[ $socketServer, socketTestBody[ "ping", 2 ] ] ];
        socketTestRead @ idle;
        Pause[ 0.3 ];
        socketTestMaintenance[ $socketServer, 0.1 ];
        result = {
            socketTestRead[ partialHead ][ "Status" ],
            socketTestRead[ partialBody ][ "Status" ],
            socketTestSend[ idle, socketTestRequest[ $socketServer, socketTestBody[ "ping", 3 ] ] ];
            socketTestRead[ idle ][ "JSON", "id" ]
        };
        socketTestClose /@ { partialHead, partialBody, idle };
        result
    ],
    { 408, 408, 3 },
    SameTest -> MatchQ,
    TestID   -> "Framing-StalledRequest-408"
]

(* Time during which the kernel could not run the handler (as during a long PreemptProtect in a front end kernel) does
   not count against a partial request. Here the rest of a request arrives while the kernel stalls, and the maintenance
   pass that runs late, right after the stall, finds both requests older than the timeout: it sends no 408, since bytes
   may still wait for the handler, which then completes the request. A request that stalls on its own still gets a 408
   once the timeout has passed since the end of the kernel's stall (here a second ago): not with a timeout of 5 seconds,
   but with one of half a second. The stall is simulated: its maintenance pass is made late and the requests' bytes
   old. *)
VerificationTest[
    Module[ { id, request, waiting, stalled, partial, result },
        id      = $socketServer[ "ID" ];
        request = socketTestRequest[ $socketServer, socketTestBody[ "ping", 4 ] ];
        waiting = socketTestConnect @ $socketServer;
        stalled = socketTestConnect @ $socketServer;
        socketTestSend[ waiting, Drop[ request, -5 ] ];
        socketTestSend[ stalled, Drop[ request, -5 ] ];
        partial[ ] := Keys @ Select[
            Wolfram`AgentToolsState`SocketServer`$connections,
            #[ "ServerID" ] === id && Wolfram`AgentTools`Server`Socket`Private`partialRequestQ @ # &
        ];
        socketTestEventually[ Length @ partial[ ] === 2 ];
        PreemptProtect[
            socketTestSend[ waiting, Take[ request, -5 ] ];
            Pause[ 0.2 ];
            Scan[ (Wolfram`AgentToolsState`SocketServer`$connections[ #, "LastData" ] = AbsoluteTime[ ] - 60) &, partial[ ] ];
            Wolfram`AgentToolsState`SocketServer`$servers[ id, "LastMaintenance" ] = AbsoluteTime[ ] - 60;
            Wolfram`AgentTools`Server`Socket`Private`socketMaintenance @ id
        ];
        result = {
            socketTestRead[ waiting ][ "JSON", "id" ],
            StringFreeQ[ socketTestQuiet[ stalled, 0.3 ], "408" ],
            socketTestMaintenance[ $socketServer, 5, AbsoluteTime[ ] - 1 ];
            StringFreeQ[ socketTestQuiet[ stalled, 0.3 ], "408" ],
            socketTestMaintenance[ $socketServer, 0.5, AbsoluteTime[ ] - 1 ];
            socketTestRead[ stalled ][ "Status" ]
        };
        socketTestClose /@ { waiting, stalled };
        result
    ],
    { 4, True, True, 408 },
    SameTest -> MatchQ,
    TestID   -> "Framing-StalledRequest-KernelStall"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Deferred Calls*)
(* A server whose evaluation function only stores the calls, which the tests then answer (socketTestRun), reject or
   cancel. *)
VerificationTest[
    $socketDeferred = { };
    $socketDeferredServer = StartMCPSocketServer[
        $socketTestServerObject,
        "KeepAliveInterval"  -> 0.25,
        "EvaluationFunction" -> Function[ info, AppendTo[ $socketDeferred, info ] ]
    ],
    _MCPSocketServerObject,
    SameTest -> MatchQ,
    TestID   -> "Deferred-Start"
]

(* tools/call: the event stream starts at once and is kept alive until the response function answers the call. *)
VerificationTest[
    $socketClient = socketTestConnect @ $socketDeferredServer;
    socketTestSend[
        $socketClient,
        socketTestRequest[ $socketDeferredServer, socketTestBody[ "tools/call", 41, <| "name" -> "Echo", "arguments" -> <| "text" -> "later" |> |> ] ]
    ];
    {
        socketTestWaitFor[ $socketClient, "Transfer-Encoding: chunked\r\n" ],
        socketTestWaitFor[ $socketClient, ": keepalive" ],
        Length @ $socketDeferred,
        $socketDeferredServer[ "PendingRequests" ]
    },
    { True, True, 1, 1 },
    SameTest -> MatchQ,
    TestID   -> "Deferred-StreamStarted"
]

VerificationTest[
    $socketDeferred[[ 1 ]],
    KeyValuePattern @ {
        "EvaluationExpression" -> HoldCompleteForm[ _LLMTool[ KeyValuePattern[ "text" -> "later" ] ] ],
        "ResponseFunction"     -> _Function,
        "Method"               -> "tools/call",
        "Name"                 -> "Echo",
        "Arguments"            -> <| "text" -> "later" |>,
        "Tool"                 -> _LLMTool,
        "RequestID"            -> 41,
        "Token"                -> $socketDeferredServer[ "Token" ],
        "Server"               -> $socketDeferredServer,
        "ReceivedAt"           -> _Real,
        "Reject"               -> _Function,
        "ActiveQ"              -> _Function
    },
    SameTest -> MatchQ,
    TestID   -> "Deferred-Information"
]

(* The expression is the server's own tool applied to the arguments, without any code of the server, so that it can be
   evaluated anywhere. *)
VerificationTest[
    With[ { info = $socketDeferred[[ 1 ]] },
        {
            info[ "EvaluationExpression" ] === With[ { tool = info[ "Tool" ], args = <| "text" -> "later" |> }, HoldCompleteForm @ tool @ args ],
            info[ "Tool" ][ "Name" ],
            StringFreeQ[ ToString[ info[ "EvaluationExpression" ], InputForm ], "Wolfram`AgentTools" ]
        }
    ],
    { True, "Echo", True },
    SameTest -> MatchQ,
    TestID   -> "Deferred-EvaluationExpression"
]

(* Only the "Token" property and the evaluation function's information give the token. The object holds none (it ends up
   in notebooks, with its formatting), and neither do the server's record and its jobs (they end up in failure data). *)
VerificationTest[
    With[ { token = $socketDeferredServer[ "Token" ], id = $socketDeferredServer[ "ID" ] },
        {
            StringQ @ token,
            FreeQ[ $socketDeferredServer, token ],
            StringFreeQ[ ToString[ ToBoxes @ $socketDeferredServer, InputForm ], token ],
            FreeQ[ Wolfram`AgentToolsState`SocketServer`$servers[ id ], token ],
            Length @ Select[ Wolfram`AgentToolsState`SocketServer`$jobs, #[ "ServerID" ] === id & ],
            FreeQ[ Wolfram`AgentToolsState`SocketServer`$jobs, token ]
        }
    ],
    { True, True, True, True, 1, True },
    SameTest -> MatchQ,
    TestID   -> "Secrets-NotInObjectsOrRecords"
]

VerificationTest[
    Module[ { info, active, result, response, again },
        info     = First @ $socketDeferred;
        active   = info[ "ActiveQ" ][ ];
        result   = socketTestRun @ info;
        response = socketTestRead @ $socketClient;
        again    = socketTestRun @ info;
        {
            active,
            result,
            response[ "Status" ],
            response[ "Headers", "content-type" ],
            response[ "Events" ],
            response[ "JSON" ] === result,
            again,
            info[ "ActiveQ" ][ ],
            info[ "Reject" ][ "too late" ],
            $socketDeferredServer[ "PendingRequests" ]
        }
    ],
    {
        True,
        <| "jsonrpc" -> "2.0", "id" -> 41, "result" -> <| "content" -> { <| "type" -> "text", "text" -> "later" |> }, "isError" -> False |> |>,
        200,
        "text/event-stream",
        { <| "Comment" -> "keepalive" |>.., <| "event" -> "message", "data" -> _String |> },
        True,
        Null,
        False,
        Null,
        0
    },
    SameTest -> MatchQ,
    TestID   -> "Deferred-Respond"
]

(* The connection can be used again after the event stream. *)
VerificationTest[
    socketTestSend[ $socketClient, socketTestRequest[ $socketDeferredServer, socketTestBody[ "ping", 42 ] ] ];
    socketTestRead[ $socketClient ][ "JSON", "id" ],
    42,
    SameTest -> MatchQ,
    TestID   -> "Deferred-ConnectionReused"
]

(* A client that only accepts JSON gets nothing until the call has been answered. *)
VerificationTest[
    $socketDeferred = { };
    socketTestSend[
        $socketClient,
        socketTestRequest[
            $socketDeferredServer,
            socketTestBody[ "tools/call", 43, <| "name" -> "Echo", "arguments" -> <| "text" -> "json" |> |> ],
            "Headers" -> { "Accept" -> "application/json" }
        ]
    ];
    {
        socketTestEventually[ Length @ $socketDeferred === 1 ],
        socketTestQuiet[ $socketClient, 0.75 ],
        socketTestRun[ $socketDeferred[[ 1 ]] ][ "id" ],
        With[ { response = socketTestRead @ $socketClient }, { response[ "Headers", "content-type" ], response[[ "JSON", "result", "content", 1, "text" ]] } ]
    },
    { True, "", 43, { "application/json", "json" } },
    SameTest -> MatchQ,
    TestID   -> "Deferred-JSONOnly"
]

(* Reject answers without running the call. *)
VerificationTest[
    $socketDeferred = { };
    socketTestSend[
        $socketClient,
        socketTestRequest[ $socketDeferredServer, socketTestBody[ "tools/call", 44, <| "name" -> "Echo", "arguments" -> <| "text" -> "x" |> |> ] ]
    ];
    socketTestEventually[ Length @ $socketDeferred === 1 ];
    {
        $socketDeferred[[ 1 ]][ "Reject" ][ "Not now." ],
        socketTestRead[ $socketClient ][ "JSON" ],
        socketTestRun[ $socketDeferred[[ 1 ]] ],
        $socketDeferred[[ 1 ]][ "ActiveQ" ][ ]
    },
    {
        <| "jsonrpc" -> "2.0", "id" -> 44, "result" -> <| "content" -> { <| "type" -> "text", "text" -> "Not now." |> }, "isError" -> True |> |>,
        <| "jsonrpc" -> "2.0", "id" -> 44, "result" -> <| "content" -> { <| "type" -> "text", "text" -> "Not now." |> }, "isError" -> True |> |>,
        Null,
        False
    },
    SameTest -> MatchQ,
    TestID   -> "Deferred-Reject"
]

VerificationTest[
    $socketDeferred = { };
    socketTestSend[ $socketClient, socketTestRequest[ $socketDeferredServer, socketTestBody[ "prompts/get", 45, <| "name" -> "Greeting" |> ] ] ];
    socketTestEventually[ Length @ $socketDeferred === 1 ];
    $socketDeferred[[ 1 ]][ "Reject" ][ "No prompts today." ];
    socketTestRead[ $socketClient ][ "JSON" ],
    <| "jsonrpc" -> "2.0", "id" -> 45, "error" -> <| "code" -> -32603, "message" -> "No prompts today." |> |>,
    SameTest -> MatchQ,
    TestID   -> "Deferred-Reject-Prompt"
]

VerificationTest[
    $socketDeferred = { };
    socketTestSend[ $socketClient, socketTestRequest[ $socketDeferredServer, socketTestBody[ "prompts/get", 46, <| "name" -> "Greeting" |> ] ] ];
    socketTestEventually[ Length @ $socketDeferred === 1 ];
    {
        $socketDeferred[[ 1 ]][[ { "Method", "Name", "Arguments", "EvaluationExpression" } ]],
        $socketDeferred[[ 1 ]][ "Prompt" ],
        socketTestRun[ $socketDeferred[[ 1 ]] ][[ "result", "messages", 1, "content", "text" ]],
        socketTestRead[ $socketClient ][[ "JSON", "result", "messages", 1, "content", "text" ]]
    },
    {
        <| "Method" -> "prompts/get", "Name" -> "Greeting", "Arguments" -> <| |>, "EvaluationExpression" -> HoldCompleteForm[ "Hello!" ] |>,
        KeyValuePattern @ { "Name" -> "Greeting", "Content" -> "Hello!" },
        "Hello!",
        "Hello!"
    },
    SameTest -> MatchQ,
    TestID   -> "Deferred-Prompt"
]

(* The response function answers $Aborted (here what socketTestRun gives for an aborted evaluation) as an aborted call. *)
VerificationTest[
    $socketDeferred = { };
    socketTestSend[ $socketClient, socketTestRequest[ $socketDeferredServer, socketTestBody[ "tools/call", 47, <| "name" -> "Aborter", "arguments" -> <| |> |> ] ] ];
    socketTestEventually[ Length @ $socketDeferred === 1 ];
    { socketTestRun[ $socketDeferred[[ 1 ]] ][ "result" ], socketTestRead[ $socketClient ][ "JSON", "result", "isError" ] },
    { <| "content" -> { <| "type" -> "text", "text" -> "The tool call was aborted by the user." |> }, "isError" -> True |>, True },
    SameTest -> MatchQ,
    TestID   -> "Deferred-Abort"
]

(* An abort while the response function makes the response, which its CheckAbort does not catch (here a
   TimeConstrained around it, while it formats a result that takes long), still answers the call. *)
VerificationTest[
    $socketDeferred = { };
    socketTestSend[ $socketClient, socketTestRequest[ $socketDeferredServer, socketTestBody[ "tools/call", 60, <| "name" -> "Echo", "arguments" -> <| "text" -> "slow" |> |> ] ] ];
    socketTestEventually[ Length @ $socketDeferred === 1 ];
    {
        Internal`InheritedBlock[ { Wolfram`AgentTools`Server`toolCallResult },
            PrependTo[
                DownValues @ Wolfram`AgentTools`Server`toolCallResult,
                HoldPattern @ Wolfram`AgentTools`Server`toolCallResult[ "slow", _ ] :> (Pause[ 30 ]; <| |>)
            ];
            TimeConstrained[ $socketDeferred[[ 1 ]][ "ResponseFunction" ][ "slow" ], 0.5, "TimedOut" ]
        ],
        socketTestRead[ $socketClient ][ "JSON", "result" ],
        $socketDeferred[[ 1 ]][ "ActiveQ" ][ ],
        $socketDeferredServer[ "PendingRequests" ]
    },
    {
        "TimedOut",
        <| "content" -> { <| "type" -> "text", "text" -> "The tool call was aborted by the user." |> }, "isError" -> True |>,
        False,
        0
    },
    SameTest -> MatchQ,
    TestID   -> "Deferred-AbortOutsideCall"
]

(* A failure (e.g. what LocalSubmit gives for a call that failed in the other kernel) is an error result. *)
VerificationTest[
    $socketDeferred = { };
    socketTestSend[ $socketClient, socketTestRequest[ $socketDeferredServer, socketTestBody[ "tools/call", 65, <| "name" -> "Echo", "arguments" -> <| "text" -> "x" |> |> ] ] ];
    socketTestEventually[ Length @ $socketDeferred === 1 ];
    {
        $socketDeferred[[ 1 ]][ "ResponseFunction" ][ Failure[ "Oops", <| "MessageTemplate" -> "It failed." |> ] ][ "result" ],
        socketTestRead[ $socketClient ][ "JSON", "result" ]
    },
    {
        <| "content" -> { <| "type" -> "text", "text" -> "[Error] It failed." |> }, "isError" -> True |>,
        <| "content" -> { <| "type" -> "text", "text" -> "[Error] It failed." |> }, "isError" -> True |>
    },
    SameTest -> MatchQ,
    TestID   -> "Deferred-RespondFailure"
]

(* notifications/cancelled, sent on another connection, ends the stream without a response. *)
VerificationTest[
    $socketDeferred = { };
    socketTestSend[ $socketClient, socketTestRequest[ $socketDeferredServer, socketTestBody[ "tools/call", 48, <| "name" -> "Echo", "arguments" -> <| "text" -> "x" |> |> ] ] ];
    socketTestEventually[ Length @ $socketDeferred === 1 ];
    {
        socketTestStatus[ $socketDeferredServer, socketTestBody[ "notifications/cancelled", None, <| "requestId" -> 48, "reason" -> "Timed out" |> ] ],
        With[ { response = socketTestRead @ $socketClient },
            { response[ "Status" ], response[ "JSON" ], MatchQ[ response[ "Events" ], { <| "Comment" -> "keepalive" |>... } ] }
        ],
        $socketDeferred[[ 1 ]][ "ActiveQ" ][ ],
        socketTestRun[ $socketDeferred[[ 1 ]] ],
        $socketDeferredServer[ "PendingRequests" ]
    },
    { 202, { 200, None, True }, False, Null, 0 },
    SameTest -> MatchQ,
    TestID   -> "Deferred-Cancelled"
]

(* JSON-RPC IDs are only unique per client: a cancellation only applies to calls made with the same bearer token. A
   call cancelled before its event stream started is accepted without a body. *)
VerificationTest[
    Module[ { calls = { }, server, client, result },
        server = StartMCPSocketServer[
            $socketTestServerObject,
            "Authentication"     -> (True &),
            "EvaluationFunction" -> Function[ info, AppendTo[ calls, info ] ]
        ];
        client = socketTestConnect @ server;
        socketTestSend[
            client,
            socketTestRequest[
                server,
                socketTestBody[ "tools/call", 7, <| "name" -> "Echo", "arguments" -> <| "text" -> "x" |> |> ],
                "Headers" -> { "Authorization" -> "Bearer client-a", "Accept" -> "application/json" }
            ]
        ];
        socketTestEventually[ Length @ calls === 1 ];
        result = {
            calls[[ 1, "Token" ]],
            socketTestStatus[ server, socketTestBody[ "notifications/cancelled", None, <| "requestId" -> 7 |> ], "Headers" -> { "Authorization" -> "Bearer client-b" } ],
            calls[[ 1 ]][ "ActiveQ" ][ ],
            socketTestStatus[ server, socketTestBody[ "notifications/cancelled", None, <| "requestId" -> 7 |> ], "Headers" -> { "Authorization" -> "Bearer client-a" } ],
            socketTestRead[ client ][[ { "Status", "Body" } ]],
            calls[[ 1 ]][ "ActiveQ" ][ ]
        };
        socketTestClose @ client;
        DeleteObject @ server;
        result
    ],
    { "client-a", 202, True, 202, <| "Status" -> 202, "Body" -> "" |>, False },
    SameTest -> MatchQ,
    TestID   -> "Deferred-Cancelled-SameTokenOnly"
]

(* A request pipelined behind a deferred call is answered after it. *)
VerificationTest[
    $socketDeferred = { };
    socketTestSend[
        $socketClient,
        Join[
            socketTestRequest[ $socketDeferredServer, socketTestBody[ "tools/call", 49, <| "name" -> "Echo", "arguments" -> <| "text" -> "first" |> |> ] ],
            socketTestRequest[ $socketDeferredServer, socketTestBody[ "ping", 50 ] ]
        ]
    ];
    socketTestEventually[ Length @ $socketDeferred === 1 ];
    socketTestQuiet[ $socketClient, 0.5 ];
    socketTestRun[ $socketDeferred[[ 1 ]] ];
    { socketTestRead[ $socketClient ][ "JSON", "id" ], socketTestRead[ $socketClient ][ "JSON", "id" ] },
    { 49, 50 },
    SameTest -> MatchQ,
    TestID   -> "Deferred-PipelinedRequestWaits"
]

(* Requests pipelined behind a deferred call, among them another deferred call, are answered in order: once the first
   call is answered, the held requests are read until the second call holds the connection again, and the rest wait for
   that one in turn. *)
VerificationTest[
    Module[ { first },
        $socketDeferred = { };
        socketTestSend[
            $socketClient,
            Join[
                socketTestRequest[ $socketDeferredServer, socketTestBody[ "tools/call", 61, <| "name" -> "Echo", "arguments" -> <| "text" -> "a" |> |> ] ],
                socketTestRequest[ $socketDeferredServer, socketTestBody[ "ping", 62 ] ],
                socketTestRequest[ $socketDeferredServer, socketTestBody[ "tools/call", 63, <| "name" -> "Echo", "arguments" -> <| "text" -> "b" |> |> ] ],
                socketTestRequest[ $socketDeferredServer, socketTestBody[ "ping", 64 ] ]
            ]
        ];
        socketTestEventually[ Length @ $socketDeferred === 1 ];
        socketTestQuiet[ $socketClient, 0.3 ];
        socketTestRun[ $socketDeferred[[ 1 ]] ];
        first = { Length @ $socketDeferred, socketTestRead[ $socketClient ][ "JSON", "id" ], socketTestRead[ $socketClient ][ "JSON", "id" ] };
        socketTestRun[ $socketDeferred[[ 2 ]] ];
        { first, socketTestRead[ $socketClient ][ "JSON", "id" ], socketTestRead[ $socketClient ][ "JSON", "id" ] }
    ],
    { { 2, 61, 62 }, 63, 64 },
    SameTest -> MatchQ,
    TestID   -> "Deferred-PipelinedDeferredCalls"
]

(* A client that disconnects: the call becomes inactive and is dropped. *)
VerificationTest[
    $socketDeferred = { };
    socketTestSend[ $socketClient, socketTestRequest[ $socketDeferredServer, socketTestBody[ "tools/call", 51, <| "name" -> "Echo", "arguments" -> <| "text" -> "x" |> |> ] ] ];
    socketTestEventually[ Length @ $socketDeferred === 1 ];
    socketTestClose @ $socketClient;
    {
        socketTestEventually[ ! $socketDeferred[[ 1 ]][ "ActiveQ" ][ ] ],
        socketTestEventually[ $socketDeferredServer[ "PendingRequests" ] === 0 ],
        socketTestRun[ $socketDeferred[[ 1 ]] ]
    },
    { True, True, Null },
    SameTest -> MatchQ,
    TestID   -> "Deferred-Disconnected"
]

(* An evaluation function that fails with a Throw or an abort rejects the call. The abort must not escape the handler:
   it would abort this test. *)
VerificationTest[
    Map[
        Module[ { server, response },
            server   = StartMCPSocketServer[ $socketTestServerObject, "EvaluationFunction" -> # ];
            response = socketTestJSON[ server, socketTestBody[ "tools/call", 52, <| "name" -> "Echo", "arguments" -> <| "text" -> "x" |> |> ] ];
            DeleteObject @ server;
            response[ "result" ]
        ] &,
        { Function[ Throw[ "oops" ] ], Function[ Abort[ ] ] }
    ],
    ConstantArray[
        <| "content" -> { <| "type" -> "text", "text" -> "The MCP server could not schedule this request." |> }, "isError" -> True |>,
        2
    ],
    SameTest -> MatchQ,
    TestID   -> "Deferred-EvaluationFunctionFails"
]

(* The response function never leaves a call unanswered. An internal failure while it makes the response is answered
   with an internal error, which it gives. An internal failure while it claims the call makes it give a Failure, and
   the call is answered with an internal error all the same; one while it answers the call makes it give a Failure, and
   the connection is closed if no response could be written. Either way the call is no longer active. The failures are
   logged to a temporary directory. *)
VerificationTest[
    Module[ { calls = { }, server, client, logs, call, evaluating, claiming, answering, result },
        server = StartMCPSocketServer[
            $socketTestServerObject,
            "EvaluationFunction" -> Function[ info, AppendTo[ calls, info ] ]
        ];
        client = socketTestConnect @ server;
        logs   = CreateDirectory[ ];
        call[ id_, eval_ ] := (
            socketTestSend[
                client,
                socketTestRequest[ server, socketTestBody[ "tools/call", id, <| "name" -> "Echo", "arguments" -> <| "text" -> "x" |> |> ] ]
            ];
            socketTestEventually[ Length @ calls === id ];
            { Quiet @ eval @ calls[[ id ]], calls[[ id ]][ "ActiveQ" ][ ] }
        );
        Block[ { Wolfram`AgentTools`Common`Private`$internalFailureLogDirectory = logs },
            evaluating = Internal`InheritedBlock[ { Wolfram`AgentTools`Server`toolCallResult },
                PrependTo[
                    DownValues @ Wolfram`AgentTools`Server`toolCallResult,
                    HoldPattern @ Wolfram`AgentTools`Server`toolCallResult[ result_, license_ ] :>
                        Wolfram`AgentTools`Common`throwInternalFailure @ Wolfram`AgentTools`Server`toolCallResult[ result, license ]
                ];
                call[ 1, socketTestRun ]
            ];
            evaluating = Append[ evaluating, socketTestRead[ client ][ "JSON" ] ];
            claiming = Internal`InheritedBlock[ { Wolfram`AgentTools`Server`Socket`Private`claimSocketJob },
                PrependTo[
                    DownValues @ Wolfram`AgentTools`Server`Socket`Private`claimSocketJob,
                    HoldPattern @ Wolfram`AgentTools`Server`Socket`Private`claimSocketJob[ id_String ] :>
                        Wolfram`AgentTools`Common`throwInternalFailure @ Wolfram`AgentTools`Server`Socket`Private`claimSocketJob @ id
                ];
                call[ 2, socketTestRun ]
            ];
            claiming = Append[ claiming, socketTestRead[ client ][ "JSON" ] ];
            answering = Internal`InheritedBlock[ { Wolfram`AgentTools`Server`Socket`Private`encodeJobOutcome },
                PrependTo[
                    DownValues @ Wolfram`AgentTools`Server`Socket`Private`encodeJobOutcome,
                    HoldPattern @ Wolfram`AgentTools`Server`Socket`Private`encodeJobOutcome[ job_, outcome_ ] :>
                        Wolfram`AgentTools`Common`throwInternalFailure @ Wolfram`AgentTools`Server`Socket`Private`encodeJobOutcome[ job, outcome ]
                ];
                call[ 3, socketTestRun ]
            ];
            answering = Append[ answering, socketTestEventually[ ! MemberQ[ server[ "Listener" ][ "Socket" ][ "ConnectedClients" ], _ ] ] ]
        ];
        result = {
            evaluating,
            claiming,
            answering,
            socketTestRun @ calls[[ 2 ]],
            server[ "PendingRequests" ],
            Length @ FileNames[ "*.mx", logs ]
        };
        socketTestClose @ client;
        DeleteObject @ server;
        DeleteDirectory[ logs, DeleteContents -> True ];
        result
    ],
    {
        {
            KeyValuePattern @ { "id" -> 1, "error" -> KeyValuePattern[ "code" -> -32603 ] },
            False,
            KeyValuePattern @ { "id" -> 1, "error" -> KeyValuePattern[ "code" -> -32603 ] }
        },
        { _Failure, False, KeyValuePattern @ { "id" -> 2, "error" -> KeyValuePattern[ "code" -> -32603 ] } },
        { _Failure, False, True },
        Null,
        0,
        3
    },
    SameTest -> MatchQ,
    TestID   -> "Deferred-RespondInternalFailure"
]

(* The response to a modern request, and the error that rejects one, have the fields of modern results. *)
VerificationTest[
    Module[ { client, respond, result },
        client  = socketTestConnect @ $socketDeferredServer;
        respond = Function[ { id, answer },
            $socketDeferred = { };
            socketTestSend[
                client,
                socketTestRequest[
                    $socketDeferredServer,
                    socketTestModernBody[ "tools/call", id, <| "name" -> "Echo", "arguments" -> <| "text" -> "m" |> |> ],
                    "Headers" -> socketTestModernHeaders[ "tools/call", "Echo" ]
                ]
            ];
            socketTestEventually[ Length @ $socketDeferred === 1 ];
            answer @ $socketDeferred[[ 1 ]];
            socketTestRead[ client ][ "JSON", "result" ]
        ];
        result = { respond[ 66, socketTestRun ], respond[ 67, #[ "Reject" ][ "No." ] & ] };
        socketTestClose @ client;
        result
    ],
    {
        KeyValuePattern @ {
            "content"    -> { <| "type" -> "text", "text" -> "m" |> },
            "resultType" -> "complete",
            "_meta"      -> KeyValuePattern[ "io.modelcontextprotocol/serverInfo" -> KeyValuePattern[ "name" -> "SocketServerTest" ] ]
        },
        KeyValuePattern @ { "content" -> { <| "type" -> "text", "text" -> "No." |> }, "isError" -> True, "resultType" -> "complete" }
    },
    SameTest -> MatchQ,
    TestID   -> "Deferred-Modern"
]

(* DeleteObject answers pending calls before it closes their connections. *)
VerificationTest[
    $socketDeferred = { };
    $socketClient = socketTestConnect @ $socketDeferredServer;
    socketTestSend[ $socketClient, socketTestRequest[ $socketDeferredServer, socketTestBody[ "tools/call", 53, <| "name" -> "Echo", "arguments" -> <| "text" -> "x" |> |> ] ] ];
    socketTestEventually[ Length @ $socketDeferred === 1 ];
    socketTestWaitFor[ $socketClient, "Transfer-Encoding: chunked\r\n" ];
    {
        DeleteObject @ $socketDeferredServer,
        socketTestRead[ $socketClient ][ "JSON", "result" ],
        $socketDeferred[[ 1 ]][ "ActiveQ" ][ ],
        socketTestRun[ $socketDeferred[[ 1 ]] ],
        $socketDeferredServer[ "Running" ],
        $socketDeferredServer[ "PendingRequests" ]
    },
    {
        Null,
        <| "content" -> { <| "type" -> "text", "text" -> "The MCP server was stopped." |> }, "isError" -> True |>,
        False,
        Null,
        False,
        0
    },
    SameTest -> MatchQ,
    TestID   -> "Deferred-DeleteObject"
]

VerificationTest[
    socketTestClose @ $socketClient,
    Null,
    SameTest -> MatchQ,
    TestID   -> "Deferred-Cleanup"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Asynchronous Evaluation*)
(* The expression can be evaluated after the evaluation function has returned, and the response function applied to its
   value from another evaluation: here a task submitted with SessionSubmit evaluates a user-defined tool. *)
VerificationTest[
    Module[ { log = { }, server, client, result },
        server = StartMCPSocketServer[
            $socketTestServerObject,
            "EvaluationFunction" -> Function[ info,
                With[ { respond = info[ "ResponseFunction" ], expression = info[ "EvaluationExpression" ] },
                    SessionSubmit[ AppendTo[ log, respond @ ReleaseHold @ expression ] ]
                ]
            ]
        ];
        client = socketTestConnect @ server;
        socketTestSend[ client, socketTestRequest[ server, socketTestBody[ "tools/call", 1, <| "name" -> "Echo", "arguments" -> <| "text" -> "later" |> |> ] ] ];
        result = socketTestRead[ client, 10 ];
        socketTestClose @ client;
        DeleteObject @ server;
        {
            result[ "Headers", "content-type" ],
            result[[ "JSON", "result", "content", 1, "text" ]],
            log === { result[ "JSON" ] }
        }
    ],
    { "text/event-stream", "later", True },
    SameTest -> MatchQ,
    TestID   -> "Deferred-SessionSubmit"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Encoding*)
(* A result that cannot be encoded as JSON is answered with an error, rather than leaving the client without a
   response. *)
VerificationTest[
    Module[ { server, response },
        server   = StartMCPSocketServer @ $socketEncodingTestServerObject;
        response = socketTestJSON[ server, socketTestBody[ "tools/call", 1, <| "name" -> "BadContent", "arguments" -> <| |> |> ] ];
        DeleteObject @ server;
        response
    ],
    <| "jsonrpc" -> "2.0", "id" -> 1, "result" -> $socketEncodingFailedResult |>,
    SameTest -> MatchQ,
    TestID   -> "Encoding-Immediate"
]

(* Deferred: the event stream ends with the error (which the response function gives), and the connection can be used
   again; a client
   that only accepts JSON gets the error as JSON. *)
VerificationTest[
    Module[ { calls = { }, server, client, streamed, result, final, reused, jsonOnly },
        server = StartMCPSocketServer[
            $socketEncodingTestServerObject,
            "KeepAliveInterval"  -> 0.25,
            "EvaluationFunction" -> Function[ info, AppendTo[ calls, info ] ]
        ];
        client = socketTestConnect @ server;
        socketTestSend[ client, socketTestRequest[ server, socketTestBody[ "tools/call", 1, <| "name" -> "BadContent", "arguments" -> <| |> |> ] ] ];
        streamed = socketTestWaitFor[ client, "Transfer-Encoding: chunked\r\n" ];
        result   = socketTestRun @ calls[[ 1 ]];
        final    = socketTestRead @ client;
        socketTestSend[ client, socketTestRequest[ server, socketTestBody[ "ping", 2 ] ] ];
        reused = socketTestRead[ client ][ "JSON", "id" ];
        socketTestSend[
            client,
            socketTestRequest[
                server,
                socketTestBody[ "tools/call", 3, <| "name" -> "BadContent", "arguments" -> <| |> |> ],
                "Headers" -> { "Accept" -> "application/json" }
            ]
        ];
        socketTestEventually[ Length @ calls === 2 ];
        socketTestRun @ calls[[ 2 ]];
        jsonOnly = socketTestRead @ client;
        socketTestClose @ client;
        DeleteObject @ server;
        { streamed, result, final[ "JSON" ] === result, reused, jsonOnly[ "Headers", "content-type" ], jsonOnly[ "JSON", "result" ] }
    ],
    {
        True,
        <| "jsonrpc" -> "2.0", "id" -> 1, "result" -> $socketEncodingFailedResult |>,
        True,
        2,
        "application/json",
        $socketEncodingFailedResult
    },
    SameTest -> MatchQ,
    TestID   -> "Encoding-Deferred"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Tool Options*)
VerificationTest[
    Block[ { $Notebooks = True },
        {
            Wolfram`AgentTools`Server`Socket`Private`socketToolOptions[ Automatic, <| |> ],
            Wolfram`AgentTools`Server`Socket`Private`socketToolOptions[ Automatic, <| "WolframLanguageEvaluator" -> <| "Method" -> "Session", "TimeConstraint" -> 5 |> |> ],
            Wolfram`AgentTools`Server`Socket`Private`socketToolOptions[ <| "WolframLanguageEvaluator" -> <| "Method" -> "Session" |> |>, <| |> ],
            Wolfram`AgentTools`Server`Socket`Private`socketToolOptions[ <| "WolframLanguageEvaluator" -> <| "TimeConstraint" -> 5 |> |>, <| |> ]
        }
    ],
    {
        <| "WolframLanguageEvaluator" -> <| "Method" -> "Local" |> |>,
        <| "WolframLanguageEvaluator" -> <| "Method" -> "Local", "TimeConstraint" -> 5 |> |>,
        <| "WolframLanguageEvaluator" -> <| "Method" -> "Session" |> |>,
        <| "WolframLanguageEvaluator" -> <| "TimeConstraint" -> 5, "Method" -> "Local" |> |>
    },
    SameTest -> MatchQ,
    TestID   -> "ToolOptions-FrontEndKernel"
]

VerificationTest[
    Block[ { $Notebooks = False },
        Wolfram`AgentTools`Server`Socket`Private`socketToolOptions[ Automatic, <| "WolframLanguageEvaluator" -> <| "Method" -> "Session" |> |> ]
    ],
    <| "WolframLanguageEvaluator" -> <| "Method" -> "Session" |> |>,
    SameTest -> MatchQ,
    TestID   -> "ToolOptions-StandaloneKernel"
]

(* Tool calls see the server's tool options. *)
VerificationTest[
    Module[ { server, result },
        server = StartMCPSocketServer[
            MCPServerObject @ <|
                "Name"         -> "SocketServerToolOptionsTest",
                "Location"     -> None,
                "LLMEvaluator" -> <| "Tools" -> { LLMTool[ "ShowToolOptions", { }, ToString[ Wolfram`AgentTools`Common`$toolOptions, InputForm ] & ] } |>
            |>,
            "ToolOptions" -> <| "MyTool" -> <| "Setting" -> 1 |> |>
        ];
        result = socketTestJSON[ server, socketTestBody[ "tools/call", 1, <| "name" -> "ShowToolOptions", "arguments" -> <| |> |> ] ];
        DeleteObject @ server;
        StringContainsQ[ result[[ "result", "content", 1, "text" ]], "\"MyTool\" -> <|\"Setting\" -> 1|>" ]
    ],
    True,
    SameTest -> MatchQ,
    TestID   -> "ToolOptions-UsedByTools"
]

(* The built-in tools and prompts of the evaluation expressions (named here by user-defined ones that read the state)
   carry the server's tool options and $mcpEvaluation, so that they apply wherever the expression is evaluated. Other
   tools and prompts are given as they are, and "Tool" and "Prompt" are always the server's own. *)
VerificationTest[
    Module[ { calls = { }, state, server, evaluate, result },
        state  = { Wolfram`AgentTools`Common`toolOptionValue[ "WolframLanguageEvaluator", "Method" ], Wolfram`AgentTools`Common`$mcpEvaluation } &;
        server = StartMCPSocketServer[
            MCPServerObject @ <|
                "Name"         -> "SocketServerEvaluationToolsTest",
                "Location"     -> None,
                "LLMEvaluator" -> <|
                    "Tools" -> {
                        LLMTool[ "WolframLanguageEvaluator", { }, state ],
                        LLMTool[ "Echo", { "text" -> "String" }, #text & ]
                    },
                    "MCPPrompts" -> {
                        <| "Name" -> "WolframSearch", "Type" -> "Function", "Content" -> state |>,
                        <| "Name" -> "Mine", "Type" -> "Function", "Content" -> state |>
                    }
                |>
            |>,
            "ToolOptions"        -> <| "WolframLanguageEvaluator" -> <| "Method" -> "Local" |> |>,
            "EvaluationFunction" -> Function[ info, AppendTo[ calls, info ]; info[ "Reject" ][ "Stored." ] ]
        ];
        evaluate = Function[ { method, name, arguments },
            socketTestJSON[ server, socketTestBody[ method, 1, <| "name" -> name, "arguments" -> arguments |> ] ];
            Last @ calls
        ];
        result = {
            ReleaseHold[ evaluate[ "tools/call", "WolframLanguageEvaluator", <| |> ][ "EvaluationExpression" ] ],
            ReleaseHold[ evaluate[ "prompts/get", "WolframSearch", <| |> ][ "EvaluationExpression" ] ],
            evaluate[ "prompts/get", "Mine", <| |> ][ "EvaluationExpression" ] === With[ { f = state, args = <| |> }, HoldCompleteForm @ f @ args ],
            With[ { info = evaluate[ "tools/call", "Echo", <| "text" -> "x" |> ] },
                info[ "EvaluationExpression" ] === With[ { tool = info[ "Tool" ], args = <| "text" -> "x" |> }, HoldCompleteForm @ tool @ args ]
            ],
            calls[[ 1, "Tool" ]][ "Function" ] === state,
            calls[[ 2, "Prompt", "Content" ]] === state
        };
        DeleteObject @ server;
        result
    ],
    { { "Local", True }, { "Local", True }, True, True, True, True },
    SameTest -> MatchQ,
    TestID   -> "ToolOptions-EvaluationTools"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Robustness*)

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Error Scopes*)
(* The entry points have error scopes of their own. Inside the catchTop of another AgentTools evaluation (as a handler or
   a task sees it when it interrupts one), they still return their failures, rather than throwing them into that
   evaluation, and they leave its failure state alone. *)
VerificationTest[
    Wolfram`AgentTools`Common`catchTop @ {
        Quiet @ StartMCPSocketServer[ $socketTestServerObject, "Port" -> 0 ],
        Quiet @ $socketServer[ 123 ],
        Wolfram`AgentTools`Common`Private`$failed
    },
    { _Failure, _Failure, False },
    SameTest -> MatchQ,
    TestID   -> "ErrorScope-Isolated"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Internal Failures*)
(* An internal failure while a request is read (here an authentication setting that the server does not know, so that
   the check of the request's bearer token fails) answers the request with a 500 and closes its connection, rather than
   leaving its client waiting. The failure is logged (to a temporary directory) without the token: not in the failing
   call, which gets the token on its own, and not in the request's bytes. The directory is private to the user. *)
VerificationTest[
    Module[ { server, token, logs, response, files, text, result },
        server = StartMCPSocketServer @ $socketTestServerObject;
        token  = server[ "Token" ];
        logs   = FileNameJoin @ { CreateDirectory[ ], "InternalFailures" };
        Wolfram`AgentToolsState`SocketServer`$servers[ server[ "ID" ], "Authentication" ] = <| "Type" -> "Unknown" |>;
        response = Block[ { Wolfram`AgentTools`Common`Private`$internalFailureLogDirectory = logs },
            Quiet @ socketTestExchange[ server, socketTestBody[ "ping", 1 ] ]
        ];
        files = FileNames[ "*.mx", logs ];
        text  = ByteArrayToString[ Join @@ ReadByteArray /@ files, "ISO8859-1" ];
        result = {
            response[ "Status" ],
            response[ "Headers", "connection" ],
            Length @ files,
            StringContainsQ[ text, "Unknown" ],
            StringFreeQ[ text, token ],
            FreeQ[ Import[ First @ files, "MX" ], token ],
            If[ $OperatingSystem === "Windows",
                "drwx------",
                StringTake[ RunProcess[ { "ls", "-ld", logs }, "StandardOutput" ], 10 ]
            ],
            Select[ Wolfram`AgentToolsState`SocketServer`$connections, #[ "ServerID" ] === server[ "ID" ] & ]
        };
        DeleteObject @ server;
        DeleteDirectory[ DirectoryName @ logs, DeleteContents -> True ];
        result
    ],
    { 500, "close", 1, True, True, True, "drwx------", <| |> },
    SameTest -> MatchQ,
    TestID   -> "InternalFailure-RequestPath-Redacted"
]

(* The same failure for a request whose head arrives in two parts, split inside the bearer token: the token is
   registered as a secret, so no part of it of 8 or more characters is logged, although neither part of the head holds
   all of it. *)
VerificationTest[
    Module[ { server, token, logs, request, cut, client, response, files, text, result },
        server  = StartMCPSocketServer @ $socketTestServerObject;
        token   = server[ "Token" ];
        logs    = FileNameJoin @ { CreateDirectory[ ], "InternalFailures" };
        request = socketTestRequest[ server, socketTestBody[ "ping", 1 ] ];
        cut     = StringPosition[ ByteArrayToString[ request, "ISO8859-1" ], "Bearer " ][[ 1, 2 ]] + 10;
        Wolfram`AgentToolsState`SocketServer`$servers[ server[ "ID" ], "Authentication" ] = <| "Type" -> "Unknown" |>;
        response = Quiet @ Block[ { Wolfram`AgentTools`Common`Private`$internalFailureLogDirectory = logs },
            client = socketTestConnect @ server;
            socketTestSend[ client, Take[ request, cut ] ];
            socketTestEventually @ AnyTrue[
                Wolfram`AgentToolsState`SocketServer`$connections,
                #[ "ServerID" ] === server[ "ID" ] && Length @ #[ "Head" ] === cut &
            ];
            socketTestSend[ client, Drop[ request, cut ] ];
            socketTestRead @ client
        ];
        socketTestClose @ client;
        files = FileNames[ "*.mx", logs ];
        text  = ByteArrayToString[ Join @@ ReadByteArray /@ files, "ISO8859-1" ];
        result = {
            response[ "Status" ],
            Length @ files,
            StringContainsQ[ text, "authorizedQ" ],
            StringFreeQ[ text, StringPartition[ token, 8, 1 ] ]
        };
        DeleteObject @ server;
        DeleteDirectory[ DirectoryName @ logs, DeleteContents -> True ];
        result
    ],
    { 500, 1, True, True },
    SameTest -> MatchQ,
    TestID   -> "InternalFailure-SplitToken-Redacted"
]

(* A server that authenticates with a function, as Chatbook's does, has no token of its own, so only the check of the
   request head registers the request's bearer token. The same failure logs no part of it of 8 or more characters, nor
   all of it if it is shorter (here a token of 64 and one of 7 characters), and does not put it into the text of the
   bug report either. *)
VerificationTest[
    Module[ { server, exchange, result },
        server = StartMCPSocketServer[ $socketTestServerObject, "Authentication" -> (StringQ[ # ] &) ];
        Wolfram`AgentToolsState`SocketServer`$servers[ server[ "ID" ], "Authentication" ] = <| "Type" -> "Unknown" |>;
        exchange[ token_String ] := Module[ { logs, response, files, text, pieces, data },
            logs     = FileNameJoin @ { CreateDirectory[ ], "InternalFailures" };
            response = Block[ { Wolfram`AgentTools`Common`Private`$internalFailureLogDirectory = logs },
                Quiet @ socketTestExchange[
                    server,
                    socketTestBody[ "ping", 1 ],
                    "Headers" -> { "Authorization" -> "Bearer " <> token }
                ]
            ];
            files  = FileNames[ "*.mx", logs ];
            text   = ByteArrayToString[ Join @@ ReadByteArray /@ files, "ISO8859-1" ];
            pieces = StringPartition[ token, Min[ 8, StringLength @ token ], 1 ];
            data   = {
                response[ "Status" ],
                Length @ files,
                StringContainsQ[ text, "authorizedQ" ],
                StringFreeQ[ text, pieces ],
                FreeQ[ Import[ First @ files, "MX" ], token ],
                StringFreeQ[ $LastAgentToolsFailureText, pieces ]
            };
            DeleteDirectory[ DirectoryName @ logs, DeleteContents -> True ];
            data
        ];
        result = exchange /@ { IntegerString[ Hash[ "fake", "SHA256" ], 16, 64 ], "Zq7#Kp2" };
        DeleteObject @ server;
        result
    ],
    { { 500, 1, True, True, True, True }, { 500, 1, True, True, True, True } },
    SameTest -> MatchQ,
    TestID   -> "InternalFailure-FunctionAuthentication-Redacted"
]

(* The same for an internal failure after the head was checked, here while a cancellation is handled: there, only the
   handling of the request registers its bearer token. *)
VerificationTest[
    Module[ { server, token, logs, response, files, text, result },
        server   = StartMCPSocketServer[ $socketTestServerObject, "Authentication" -> (StringQ[ # ] &) ];
        token    = IntegerString[ Hash[ "fake", "SHA256" ], 16, 64 ];
        logs     = FileNameJoin @ { CreateDirectory[ ], "InternalFailures" };
        response = Internal`InheritedBlock[ { Wolfram`AgentTools`Server`Socket`Private`cancelSocketJobs },
            PrependTo[
                DownValues @ Wolfram`AgentTools`Server`Socket`Private`cancelSocketJobs,
                HoldPattern @ Wolfram`AgentTools`Server`Socket`Private`cancelSocketJobs[ s_, t_, m_ ] :>
                    Wolfram`AgentTools`Common`throwInternalFailure @ Wolfram`AgentTools`Server`Socket`Private`cancelSocketJobs[ s, t, m ]
            ];
            Block[ { Wolfram`AgentTools`Common`Private`$internalFailureLogDirectory = logs },
                Quiet @ socketTestExchange[
                    server,
                    socketTestBody[ "notifications/cancelled", None, <| "requestId" -> 1 |> ],
                    "Headers" -> { "Authorization" -> "Bearer " <> token }
                ]
            ]
        ];
        files  = FileNames[ "*.mx", logs ];
        text   = ByteArrayToString[ Join @@ ReadByteArray /@ files, "ISO8859-1" ];
        result = {
            response[ "Status" ],
            Length @ files,
            StringContainsQ[ text, "cancelSocketJobs" ],
            StringFreeQ[ text, StringPartition[ token, 8, 1 ] ],
            FreeQ[ Import[ First @ files, "MX" ], token ],
            StringFreeQ[ $LastAgentToolsFailureText, StringPartition[ token, 8, 1 ] ]
        };
        DeleteObject @ server;
        DeleteDirectory[ DirectoryName @ logs, DeleteContents -> True ];
        result
    ],
    { 500, 1, True, True, True, True },
    SameTest -> MatchQ,
    TestID   -> "InternalFailure-NotificationHandling-Redacted"
]

(* The same for an internal failure in the response function of a deferred call, which runs after its request was
   handled: it registers the bearer token of that request itself. *)
VerificationTest[
    Module[ { calls = { }, server, client, token, logs, response, files, text, result },
        server = StartMCPSocketServer[
            $socketTestServerObject,
            "Authentication"     -> (StringQ[ # ] &),
            "EvaluationFunction" -> Function[ info, AppendTo[ calls, info ] ]
        ];
        token  = IntegerString[ Hash[ "fake-deferred", "SHA256" ], 16, 64 ];
        logs   = FileNameJoin @ { CreateDirectory[ ], "InternalFailures" };
        client = socketTestConnect @ server;
        socketTestSend[
            client,
            socketTestRequest[
                server,
                socketTestBody[ "tools/call", 1, <| "name" -> "Echo", "arguments" -> <| "text" -> "x" |> |> ],
                "Headers" -> { "Authorization" -> "Bearer " <> token }
            ]
        ];
        socketTestEventually[ Length @ calls === 1 ];
        response = Internal`InheritedBlock[ { Wolfram`AgentTools`Server`toolCallResult },
            PrependTo[
                DownValues @ Wolfram`AgentTools`Server`toolCallResult,
                HoldPattern @ Wolfram`AgentTools`Server`toolCallResult[ r_, l_ ] :>
                    Wolfram`AgentTools`Common`throwInternalFailure @ Wolfram`AgentTools`Server`toolCallResult[ r, l ]
            ];
            Block[ { Wolfram`AgentTools`Common`Private`$internalFailureLogDirectory = logs },
                Quiet @ calls[[ 1 ]][ "ResponseFunction" ][ "The token is " <> token ]
            ]
        ];
        files  = FileNames[ "*.mx", logs ];
        text   = ByteArrayToString[ Join @@ ReadByteArray /@ files, "ISO8859-1" ];
        result = {
            response[ "error", "code" ],
            Length @ files,
            StringContainsQ[ text, "toolCallResult" ],
            StringFreeQ[ text, StringPartition[ token, 8, 1 ] ],
            FreeQ[ Import[ First @ files, "MX" ], token ],
            StringFreeQ[ $LastAgentToolsFailureText, StringPartition[ token, 8, 1 ] ]
        };
        socketTestClose @ client;
        DeleteObject @ server;
        DeleteDirectory[ DirectoryName @ logs, DeleteContents -> True ];
        result
    ],
    { -32603, 1, True, True, True, True },
    SameTest -> MatchQ,
    TestID   -> "InternalFailure-ResponseFunction-Redacted"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Starting*)
(* An abort while a server starts is raised once the server has started, and the start then stops the server again
   before the abort goes on: no server, task, listener or token is left behind, and the abort still reaches the caller.
   The abort comes from the part of the start that aborts cannot interrupt: an Abort[ ] there (as from an Alt+.), or a
   TimeConstrained around StartMCPSocketServer whose time runs out during a delay there. *)
VerificationTest[
    Module[ { started, injected, leftovers },
        injected[ start_, delay_, abort_ ] := (
            started = None;
            Internal`InheritedBlock[ { Wolfram`AgentTools`Server`Socket`Private`createMCPSocketServerObject },
                PrependTo[
                    DownValues @ Wolfram`AgentTools`Server`Socket`Private`createMCPSocketServerObject,
                    HoldPattern @ Wolfram`AgentTools`Server`Socket`Private`createMCPSocketServerObject[ data_Association ] :>
                        Null /; (started = data; Pause[ delay ]; If[ abort, Abort[ ] ]; False)
                ];
                start[ ]
            ]
        );
        leftovers[ ] := {
            AssociationQ @ started,
            KeyExistsQ[ Wolfram`AgentToolsState`SocketServer`$servers, started[ "ID" ] ],
            KeyExistsQ[ Wolfram`AgentToolsState`SocketServer`$tokens, started[ "ID" ] ],
            Wolfram`AgentTools`Server`Socket`Private`maintenanceTasks @ started[ "ID" ],
            MemberQ[ Sockets[ ], started[ "Listener" ][ "Socket" ] ]
        };
        {
            injected[ CheckAbort[ StartMCPSocketServer @ $socketTestServerObject, "Aborted" ] &, 0, True ],
            leftovers[ ],
            injected[ TimeConstrained[ StartMCPSocketServer @ $socketTestServerObject, 1, "TimedOut" ] &, 2, False ],
            leftovers[ ]
        }
    ],
    { "Aborted", { True, False, False, { }, False }, "TimedOut", { True, False, False, { }, False } },
    SameTest -> MatchQ,
    TestID   -> "Start-AbortSafe"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Stopping*)
(* An abort while a server stops does not leave its listener or task behind. The abort is raised while the pending call
   is answered; it takes effect once the server has stopped. *)
VerificationTest[
    Module[ { calls = { }, server, client, aborted, result },
        server = StartMCPSocketServer[ $socketTestServerObject, "EvaluationFunction" -> Function[ info, AppendTo[ calls, info ] ] ];
        client = socketTestConnect @ server;
        socketTestSend[ client, socketTestRequest[ server, socketTestBody[ "tools/call", 1, <| "name" -> "Echo", "arguments" -> <| "text" -> "x" |> |> ] ] ];
        socketTestEventually[ Length @ calls === 1 ];
        aborted = Internal`InheritedBlock[ { Wolfram`AgentTools`Server`Socket`Private`writeSocket },
            DownValues @ Wolfram`AgentTools`Server`Socket`Private`writeSocket = Prepend[
                DownValues @ Wolfram`AgentTools`Server`Socket`Private`writeSocket,
                HoldPattern @ Wolfram`AgentTools`Server`Socket`Private`writeSocket[ sock_, bytes_ ] :> (
                    Abort[ ];
                    Quiet @ SocketWriteMessage[ sock, bytes ]
                ) /; StringContainsQ[ ByteArrayToString[ bytes, "ISO8859-1" ], "The MCP server was stopped." ]
            ];
            CheckAbort[ DeleteObject @ server, "Aborted" ]
        ];
        result = {
            aborted,
            server[ "Running" ],
            MemberQ[ Sockets[ ], server[ "Listener" ][ "Socket" ] ],
            Wolfram`AgentTools`Server`Socket`Private`maintenanceTasks @ server[ "ID" ],
            socketTestRead[ client ][[ "JSON", "result", "content", 1, "text" ]]
        };
        socketTestClose @ client;
        result
    ],
    { "Aborted", False, False, { }, "The MCP server was stopped." },
    SameTest -> MatchQ,
    TestID   -> "Stop-AbortSafe"
]

(* A server whose record was lost (as to a reload of an older version of the paclet): its clients are not left waiting
   for responses, and DeleteObject still removes its listener and its task. *)
VerificationTest[
    Module[ { server, client, closed },
        server = StartMCPSocketServer @ $socketTestServerObject;
        KeyDropFrom[ Wolfram`AgentToolsState`SocketServer`$servers, server[ "ID" ] ];
        client = socketTestConnect @ server;
        socketTestSend[ client, socketTestRequest[ server, socketTestBody[ "ping", 1 ] ] ];
        closed = socketTestEventually[ server[ "Listener" ][ "Socket" ][ "ConnectedClients" ] === { } ];
        socketTestClose @ client;
        {
            closed,
            Length @ Wolfram`AgentTools`Server`Socket`Private`maintenanceTasks @ server[ "ID" ],
            DeleteObject @ server,
            MemberQ[ Sockets[ ], server[ "Listener" ][ "Socket" ] ],
            Wolfram`AgentTools`Server`Socket`Private`maintenanceTasks @ server[ "ID" ]
        }
    ],
    { True, 1, Null, False, { } },
    SameTest -> MatchQ,
    TestID   -> "Stop-LostRecord"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Server State*)
(* The state of the running servers is outside the paclet's contexts, which a reload clears and its MX file restores. *)
VerificationTest[
    {
        Context @ Wolfram`AgentToolsState`SocketServer`$servers,
        Select[ Wolfram`AgentTools`$AgentToolsSymbolNames, StringContainsQ[ "AgentToolsState" ] ]
    },
    { "Wolfram`AgentToolsState`SocketServer`", { } },
    SameTest -> MatchQ,
    TestID   -> "State-OutsidePacletContexts"
]

(* Loading the MX file runs no code: the entry points create the state if it is not there. *)
VerificationTest[
    Block[
        {
            Wolfram`AgentToolsState`SocketServer`$servers,
            Wolfram`AgentToolsState`SocketServer`$connections,
            Wolfram`AgentToolsState`SocketServer`$jobs,
            Wolfram`AgentToolsState`SocketServer`$tokens
        },
        {
            $socketServer[ "Running" ],
            AssociationQ /@ {
                Wolfram`AgentToolsState`SocketServer`$servers,
                Wolfram`AgentToolsState`SocketServer`$connections,
                Wolfram`AgentToolsState`SocketServer`$jobs,
                Wolfram`AgentToolsState`SocketServer`$tokens
            }
        }
    ],
    { False, { True, True, True, True } },
    SameTest -> MatchQ,
    TestID   -> "State-CreatedOnDemand"
]

(* Reloading the paclet keeps the servers that are running: they keep answering, and DeleteObject still stops them. *)
VerificationTest[
    Module[ { server, before, after },
        server = StartMCPSocketServer @ $socketTestServerObject;
        before = socketTestJSON[ server, socketTestBody[ "ping", 1 ] ][ "id" ];
        Quiet[ Get[ "Wolfram`AgentTools`" ], ClearAll::clloc ];
        after = {
            server[ "Running" ],
            $socketServer[ "Running" ],
            socketTestJSON[ server, socketTestBody[ "ping", 2 ] ][ "id" ]
        };
        DeleteObject @ server;
        {
            before,
            after,
            server[ "Running" ],
            MemberQ[ Sockets[ ], server[ "Listener" ][ "Socket" ] ],
            Wolfram`AgentTools`Server`Socket`Private`maintenanceTasks @ server[ "ID" ]
        }
    ],
    { 1, { True, True, 2 }, False, False, { } },
    SameTest -> MatchQ,
    TestID   -> "Reload-KeepsServers"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Cleanup*)
VerificationTest[
    DeleteObject @ $socketServer;
    {
        $socketServer[ "Running" ],
        Select[ Wolfram`AgentToolsState`SocketServer`$servers, MemberQ[ { $socketServer[ "ID" ], $socketDeferredServer[ "ID" ] }, #[ "ID" ] ] & ],
        Select[ Wolfram`AgentToolsState`SocketServer`$jobs, MemberQ[ { $socketServer[ "ID" ], $socketDeferredServer[ "ID" ] }, #[ "ServerID" ] ] & ]
    },
    { False, <| |>, <| |> },
    SameTest -> MatchQ,
    TestID   -> "Cleanup"
]

(* :!CodeAnalysis::EndBlock:: *)

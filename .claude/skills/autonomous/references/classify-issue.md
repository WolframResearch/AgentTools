# Classifying an issue

You're one of several agents, each investigating one AgentTools issue. A coordinating agent uses your result to
decide what to do with the issue. Your job is to investigate and classify. Work read only:

- Don't label, comment on, close or edit anything on GitHub.
- Read the code in the checkout of origin/main you were given, not in your working directory, which may be stale
  or on another branch. Don't change that checkout's files or branch.
- Don't launch a front end. Several agents run at once, and front ends started this way aren't isolated from
  each other.
- Put scratch files in a temporary directory.

## Categories

### ready

An agent could fix the issue and open a small PR with no further input from a person. All of these must hold:

- **The desired behavior is clear.** Either the issue states it, or there's only one sensible fix (for example,
  an internal failure on an unhandled value, or a wrong result with an obvious right answer). No product, design,
  API or wording decision is left open.
- **The cause is known.** A fix that guesses at the cause, such as catching the failure or adding a fallback for
  a value nobody can explain, hides the bug instead of fixing it.
- **It can be checked here.** You can reproduce it, or at least verify it, with what this machine has (see the
  environment facts you were given), and a test in `Tests/` can cover the fix. A bug in an MCP Apps viewer or in
  a tool's UI result counts if the agent making the fix can check it with the verify-mcp-apps skill.
- **It's still broken on main.**
- **The fix is small.** It fits in a small, reviewable PR and doesn't put AgentTools' performance or security at
  risk.

The cause can be known even when there's a choice of fix: a narrow fix for the reported failure, or a broader one
for the underlying problem. That still counts as ready. Plan the narrow fix, and name the broader one so the PR
can explain why it wasn't taken.

If the issue itself proposes a specific fix and you find a problem with it (side effects, or callers that rely on
the current behavior), classify it as needs-human-review and explain the problem. Fixing it a different way would
override what the reporter explicitly asked for.

A machine-generated failure report counts as ready when its Failure Data identifies the failing function and the
bad value well enough to write the fix and a test, even without steps to reproduce.

### close

Use one of these reasons:

- **already-fixed**: the failing code path has been fixed in one of two ways:
  - You found the merged PR, and its diff touches that code path.
  - The failure came from outside AgentTools (another Wolfram component, such as Chatbook), and it no longer
    happens with the versions AgentTools now requires (`WolframVersion` in `PacletInfo.wl`, or
    `$minimumChatbookVersion` in `Kernel/Utilities.wl` for Chatbook). Show that the failing value is now
    handled, either from that component's current code or by reproducing it.

  A change that stops the failing code from running counts as a fix, even if nobody found out why it failed.
  Check the timeline by version, not by date: the report's AgentTools version (Version and ReleaseID in Debug
  Data) must predate the fix. When ReleaseID is a commit, `git merge-base --is-ancestor <fix> <ReleaseID>`
  settles it. Otherwise, the first version with the fix is the one set by the first commit on main after the fix's
  merge commit that changes `PacletInfo.wl`, usually an automated version increment
  (`git log --oneline --reverse --first-parent <merge commit>..origin/main -- PacletInfo.wl`). For a fix outside
  AgentTools, compare the report's Wolfram version (KernelVersion) instead. If a report on a newer version still
  shows the failure, it may be a regression. Don't close it.
- **duplicate**: another issue, open or closed, has the same failure signature (the same failing function and the
  same confirmed expression) and, where the reports show it, the same cause. Name the canonical issue.
- **lack-of-info**: there's nothing to act on, and either the report is more than 30 days old, or a run asked
  for details at least 14 days ago (in a comment containing `<!-- autonomous:needs-info -->`) and got no
  reply. "Nothing to act on" means there's no description or failure data that identifies a code path, and the
  code gives no way to work out what went wrong.

### request-info

The report is as empty as one you'd close as lack-of-info, but it's less than 30 days old and nobody has asked
for details yet. Reporters get a chance to fill in the gaps before their report is closed.

### needs-human-review

Anything that can't be closed or worked on without a person. For example:

- A product, design, API or wording decision is open. Examples are new public functions or options, changes to
  what the default servers offer or how their tools are described, UX changes, and feature requests whose shape
  isn't settled. Issues that need input from another team also count.
- The issue proposes a fix that turns out to have a problem (see ready).
- It needs infrastructure, credentials, services, platforms or applications that this machine doesn't have.
  Check the environment facts. Examples are Windows or macOS, an MCP client that isn't installed here, a Wolfram
  Cloud account or plan that the bug depends on, and Wolfram's hosted MCP service.
- It's a plausible bug that hasn't been fixed, but its cause can't be pinned down from the report and the code.
- The problem is outside AgentTools (another Wolfram component, an MCP client or an LLM service), and it still
  happens on current versions, or you can't show that it doesn't. Don't close these: a person needs to make sure
  it gets reported to the right team. If the problem no longer happens on current versions, it's already-fixed.
- It's a support question or an account problem rather than a bug. A person can answer or route it.
- It touches security: for example, how the socket and cloud servers authenticate requests, cloud permissions and
  keys, secrets in failure data or logs, or what the evaluator's sandbox allows. Keep security details out of
  Comment, because it may be posted publicly. Put them in Why and Evidence, which only the coordinating agent
  reads.
- The change would be large or risky.

When you're torn between ready and needs-human-review, choose needs-human-review. A wrong "ready" wastes a whole
run on a PR that may be thrown away, while a wrong flag only costs a person a quick look. Closing someone's issue
also needs evidence, so don't close an issue as already-fixed or duplicate on a hunch. An old report with nothing
in it at all should still be closed as lack-of-info, not flagged. But age alone says nothing: an old report whose
failing code is still on main stays open.

## Examples

This is how the maintainers handled some real issues.

- **Needed a person**:
  - #36: a failure report whose cause turned out to be in Chatbook, not AgentTools.
  - #123: asks whether pull requests that add new clients are welcome.
  - #154: `InstallMCPServer` wrote to the location of the wrong Claude Desktop installation on Windows. The
    cause was in how that installation is packaged, and a person answered with workarounds.
- **Closed as duplicates**: #181 and #182 showed the `AgentTools::Internal::Path` failure at
  `WolframLanguageEvaluator.wl:346` on AgentTools 2.1.0, and were closed as duplicates of #155, whose fix (#168)
  came after 2.1.0. #166 fails at the same line, but #181's messages showed #155's cause (`AppearanceElements ->
  None` on a cloud plan that doesn't support it).
- **Fixed with small PRs**: #65 (the TestReport tool failed internally for a path that doesn't exist) and #200
  (the WriteNotebook tool failed internally for a file it can't write).

## How to investigate

- **Read the issue and all its comments**: `gh issue view <N> --json title,body,author,createdAt,labels,comments`.
  (With `--comments`, piped output has only the comments.)
- **Machine-generated failure reports** come from the "Report this issue" link of an internal failure. Their
  default title is "Insert Title Here", and the body links to the failing source lines at the reporter's commit,
  followed by a `<details>` block with Debug Data (the AgentTools and Wolfram versions), Failure Data and Stack
  Data.
  - The signature is the failing function and the confirmed expression: Failure Data's `"Information"`
    (`<tag>@@<file>:<lines>`) and `"Expression"`. MCP clients show only a line such as
    `An unexpected error occurred: AgentTools::Internal::Path@@<file>:<lines>` (`Path` is the same in every
    such line, not the tag) or `...::Internal::UnhandledDownValues::<function>`, and the path of an `.mx` log
    with the full details. Many reports have only that line.
  - Line numbers refer to the reporter's version. Read the code at that version (`git show <ReleaseID>:<file>`),
    not on main. To run it, extract it with `git -C <checkout> archive <ReleaseID> | tar -x -C <scratch dir>`
    and load that copy.
  - Reports from before the paclet was renamed call it `RickHennigan/MCPServer` or `Wolfram/MCPServer` (versions
    1.x) and link to `rhennigan/MCPServer`, the old name of this repository. Their commits are in its history.
  - Don't load `.mx` files that reporters attach. Loading an MX file is like running its author's code.
- **Look for duplicates and fixes**:
  - `gh issue list --state all --search "<symbol>"`
  - `gh pr list --state merged --search "<symbol>"`
  - `git log -S"<symbol>" --oneline` and `git log --grep`

  Run `git` commands in the checkout you were given (`git -C <checkout>`). Search for plain alphanumeric
  symbols, not Wolfram Language syntax. `git tag --contains <sha>` shows which tags contain a fix, but not every
  tag is a release. Use the latest release from the environment facts to say whether a fix has been released.
- **Check the current code** to see whether the failing code path still exists and still fails.
- **Prefer reading code to running it.** If running Wolfram Language code would settle the question, keep it
  short and use `wolframscript` with the `WOLFRAMSCRIPT_KERNELPATH` setting from the environment facts, loading
  the checkout you were given with `PacletDirectoryLoad` as AGENTS.md describes. Check that
  ``FindFile["Wolfram`AgentTools`"]`` is in that checkout, since an installed AgentTools may load instead. Code
  that creates or installs servers writes to this machine's real AgentTools data and MCP client configurations:
  `Block` ``Wolfram`AgentTools`Common`$rootPath`` to a temporary directory, and install only into a
  configuration file there. To run tests, use
  `wolframscript -f <checkout>/Scripts/TestPaclet.wls <checkout>/Tests/<file>.wlt`. Don't run the
  checkout's code or tests with the Wolfram MCP tools: the MCP server is itself AgentTools, so the TestReport
  tool tests the server's own copy (#278), and the evaluator may share the server's kernel.

## Comments

The comment field depends on the category:

- **close or request-info**: write the exact comment to post.
- **needs-human-review**: write a note for whoever picks the issue up. It may be posted on the issue, so write it
  for the issue's readers. Write "none" if the issue makes the reason obvious.
- **ready**: write "none".

How to write each kind of comment:

- **Already fixed**:
  1. Start with "Fixed by #N." For a fix outside AgentTools, name it instead, for example "Fixed in Wolfram
     15.0."
  2. Explain briefly and specifically what failed and how the fix deals with it.
  3. For an AgentTools fix, say whether it has been released to the paclet repository. Fixes merged after the
     latest release will be in the next one. Don't promise that a particular Wolfram version will include it.
  4. End with "Closing as fixed."
- **Duplicate**:
  1. Start with "Duplicate of #N."
  2. Explain that both reports have the same failure signature.
  3. End with "Closing as a duplicate. Please follow #N for updates."
- **Lack of info**:
  1. Thank the reporter.
  2. Say what's missing.
  3. Invite a new report with the error details if it still happens on the latest version. In a notebook, the
     "Report this issue" link in the error message fills those details in. In an MCP client, the error names a
     log file that has them: ``Import`` it in Wolfram and paste its `"ReportText"`.
  4. End with "Closing as there isn't enough information to act on."
- **Request info**:
  1. Thank the reporter.
  2. Say exactly what would help: the error message, the debug details that are generated automatically, the
     MCP client and how the server was installed, or the steps.
  3. Say that the issue will be closed if there's no reply within two weeks.
  4. Put `<!-- autonomous:needs-info -->` on its own line before the attribution line.

Keep the tone plain and friendly, without filler. End every comment with this line:

```
🤖 Generated with [Claude Code](https://claude.com/claude-code)
```

## What to return

The coordinating agent reads your final message, not a person. Use exactly this format:

```
Issue: #<N> <title>
Category: ready | close | request-info | needs-human-review
Close reason: already-fixed | duplicate | lack-of-info | none
Resolver: <the fixing PR, the canonical issue, or the component version, e.g. #167 or Wolfram 15.0; or none>
Confidence: high | medium | low
Why: <2-4 sentences>
Evidence:
- <facts you checked: versions, PRs, code paths, searches>
Comment:
<the exact comment, the note, or none>
Plan: <ready only: the fix, the tests, the rough size, and any broader fix to mention in the PR; otherwise none>
Alternative: <the next most plausible category and why, unless your confidence is high>
```

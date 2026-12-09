<!-- cspell: ignore continuedev, asar -->

# MCP Client Support in AgentTools

This document explains how AgentTools supports different MCP client applications and how to install MCP servers into them.

## Overview

AgentTools works with **any MCP client that supports the stdio server transport**. The server communicates via standard input/output using JSON-RPC messages, which is the most common transport mechanism for local MCP servers.

For convenience, `InstallMCPServer` and `UninstallMCPServer` functions are provided to automatically configure several popular client applications. These functions handle the different configuration file formats and locations used by each client.

## Clients with InstallMCPServer Support

The following clients have built-in support for automatic configuration via `InstallMCPServer`:

| Client | Canonical Name | Aliases | Config Format | Project Support | Default Toolset |
|--------|---------------|---------|---------------|-----------------|-----------------|
| Amazon Q Developer | `"AmazonQ"` | `"AmazonQDeveloper"`, `"Q"`, `"QDeveloper"` | JSON | Yes | `"WolframLanguage"` |
| Augment Code | `"AugmentCode"` | `"Auggie"`, `"Augment"` | JSON | No | `"WolframLanguage"` |
| Augment Code IDE | `"AugmentCodeIDE"` | `"AugmentIDE"`, `"AuggieIDE"` | JSON (array) | No | `"WolframLanguage"` |
| Claude Code | `"ClaudeCode"` | — | JSON | Yes | `"WolframLanguage"` |
| Claude Desktop | `"ClaudeDesktop"` | `"Claude"` | JSON | No | `"Wolfram"` |
| Cline | `"Cline"` | — | JSON | No | `"WolframLanguage"` |
| Continue | `"Continue"` | — | YAML | Yes | `"WolframLanguage"` |
| Copilot CLI | `"CopilotCLI"` | `"Copilot"` | JSON | No | `"WolframLanguage"` |
| Cursor | `"Cursor"` | — | JSON | No | `"WolframLanguage"` |
| Gemini CLI | `"GeminiCLI"` | `"Gemini"` | JSON | No | `"WolframLanguage"` |
| Goose | `"Goose"` | — | YAML | No | `"Wolfram"` |
| Antigravity (IDE, desktop + CLI) | `"Antigravity"` | `"GoogleAntigravity"`, `"AntigravityCLI"`, `"GoogleAntigravityCLI"` | JSON | Yes | `"WolframLanguage"` |
| Junie (IDE + CLI) | `"Junie"` | `"JetBrainsJunie"` | JSON | Yes | `"WolframLanguage"` |
| Kimi Code | `"KimiCode"` | `"Kimi"`, `"KimiCLI"` | JSON | No | `"WolframLanguage"` |
| Kiro | `"Kiro"` | — | JSON | Yes | `"WolframLanguage"` |
| LM Studio | `"LMStudio"` | — | JSON | No | `"Wolfram"` |
| Codex CLI | `"Codex"` | `"OpenAICodex"` | TOML | Yes | `"WolframLanguage"` |
| OpenCode | `"OpenCode"` | — | JSON | Yes | `"WolframLanguage"` |
| Qwen Code | `"QwenCode"` | `"Qwen"` | JSON | Yes | `"WolframLanguage"` |
| Visual Studio Code | `"VisualStudioCode"` | `"VSCode"` | JSON | Yes | `"WolframLanguage"` |
| Windsurf | `"Windsurf"` | `"Codeium"` | JSON | No | `"WolframLanguage"` |
| Zed | `"Zed"` | — | JSON | Yes | `"WolframLanguage"` |

The **Default Toolset** is the [predefined server](servers.md) used when `InstallMCPServer`/`DeployAgentTools` is called without an explicit server (or with `Automatic`). `DeployAgentTools` deploys the built-in bundle of the same name, which adds the matching agent skills for clients that support them (see [agent-tools-objects.md](agent-tools-objects.md#built-in-bundles)). Coding clients default to `"WolframLanguage"`; chat clients (Claude Desktop, Goose, LM Studio) default to `"Wolfram"`.

## Usage

### Basic Installation

Install an MCP server into a client application:

```wl
InstallMCPServer["ClaudeDesktop"]
```

This installs the client's default toolset into Claude Desktop's configuration file. Each client has its own default — Claude Desktop and Goose default to `"Wolfram"`; coding clients (Claude Code, Cursor, VS Code, etc.) default to `"WolframLanguage"`. Pass `Automatic` explicitly for the same behavior, or pass a server name to override (see the table above for each client's default).

### Installing a Specific Server

```wl
InstallMCPServer["ClaudeCode", "WolframLanguage"]
```

### Project-Level Installation

For clients that support project-level configuration, use a `{name, directory}` specification:

```wl
InstallMCPServer[{"ClaudeCode", "/path/to/project"}]
```

This creates a `.mcp.json` file in the specified project directory.

### Installing to a Custom File

```wl
InstallMCPServer[File["/custom/path/config.json"]]
```

For TOML files (Codex), the format is auto-detected from the `.toml` extension. For YAML files (Goose), the format is auto-detected from the `.yaml` or `.yml` extension.

### Uninstalling

```wl
UninstallMCPServer["ClaudeDesktop"]              (* Remove all servers *)
UninstallMCPServer["ClaudeDesktop", "Wolfram"]   (* Remove specific server *)
UninstallMCPServer[myServerObject]               (* Remove from all locations *)
```

## Client Configuration Details

### Amazon Q Developer

| Scope | Config Location |
|-------|----------------|
| Global | `~/.aws/amazonq/mcp.json` |
| Project | `.amazonq/mcp.json` (in project root) |

**Format:**
```json
{
    "mcpServers": {
        "ServerName": {
            "command": "...",
            "args": ["..."],
            "env": { ... }
        }
    }
}
```

Amazon Q Developer supports an optional `timeout` field (milliseconds, default 120000) per server entry. `InstallMCPServer` does not emit `timeout`; Amazon Q uses its default when absent. Runtime fields like `disabled` and per-tool auto-approve are managed through the Amazon Q IDE UI, not in `mcp.json`.

### Claude Desktop

| OS | Config Location |
|----|----------------|
| macOS | `~/Library/Application Support/Claude/claude_desktop_config.json` |
| Windows | `%APPDATA%\Claude\claude_desktop_config.json` |

**Format:**
```json
{
    "mcpServers": {
        "ServerName": {
            "command": "...",
            "args": ["..."],
            "env": { ... }
        }
    }
}
```

### Claude Code

| Scope | Config Location |
|-------|----------------|
| Global | `~/.claude.json` |
| Project | `.mcp.json` (in project root) |

**Format:** Same as Claude Desktop (`mcpServers` key).

### Cline

Cline stores its configuration in VS Code's extension global storage.

| OS | Config Location |
|----|----------------|
| macOS | `~/Library/Application Support/Code/User/globalStorage/saoudrizwan.claude-dev/settings/cline_mcp_settings.json` |
| Windows | `%APPDATA%\Code\User\globalStorage\saoudrizwan.claude-dev\settings\cline_mcp_settings.json` |
| Linux | `~/.config/Code/User/globalStorage/saoudrizwan.claude-dev/settings/cline_mcp_settings.json` |

**Format:**
```json
{
    "mcpServers": {
        "ServerName": {
            "command": "...",
            "args": ["..."],
            "env": { ... },
            "disabled": false,
            "autoApprove": []
        }
    }
}
```

Note: Cline uses the standard `mcpServers` format with additional `disabled` and `autoApprove` fields. `InstallMCPServer` automatically adds these defaults.

### Continue

| Scope | Config Location |
|-------|----------------|
| Global | `~/.continue/config.yaml` |
| Project | `<project>/.continue/mcpServers/wolfram.yaml` |

**Format (global `config.yaml` — YAML with `mcpServers` as an array, alongside the user's other top-level Continue config; the `name` / `version` / `schema` fields are required by Continue at the top level of every config.yaml):**
```yaml
name: Local Config
version: 1.0.0
schema: v1
mcpServers:
  - name: WolframLanguage
    command: wolfram
    args:
      - "-run"
      - 'PacletSymbol["Wolfram/AgentTools","Wolfram`AgentTools`StartMCPServer"][]'
      - "-noinit"
      - "-noprompt"
    env:
      MCP_SERVER_NAME: WolframLanguage
```

**Format (project `.continue/mcpServers/wolfram.yaml` — standalone block file with required top-level metadata):**
```yaml
name: Wolfram
version: 1.0.0
schema: v1
mcpServers:
  - name: WolframLanguage
    command: wolfram
    args: ["-run", "...", "-noinit", "-noprompt"]
    env:
      MCP_SERVER_NAME: WolframLanguage
```

Notes:
- Continue stores MCP servers as a **JSON/YAML array** under the top-level `mcpServers` key (not as a keyed object like Claude Desktop). Each entry carries its own `name` field, which `InstallMCPServer` uses as the upsert/delete key.
- Continue requires `name`, `version`, and `schema` at the top level of **every** `config.yaml` (and every standalone block file in `.continue/mcpServers/`). `InstallMCPServer` adds these fields with sensible defaults (`name: "Local Config"` for the global file, `name: "Wolfram"` for the project block file; `version: "1.0.0"`; `schema: "v1"`) when they aren't already present, and **never overwrites a user-chosen `name`**. Without these fields Continue's CLI and IDE plugin silently reject the file and fall back to "Default Config" with no MCP servers visible.
- Global scope writes into the user's single `config.yaml` and **preserves any unrelated top-level keys** (`models:`, `slashCommands:`, `rules:`, etc.) — only the `mcpServers` array (and missing metadata) is modified.
- Project scope writes a dedicated standalone block file at `<project>/.continue/mcpServers/wolfram.yaml`. Continue auto-discovers any `.yaml` or `.json` file in that directory.
- Continue supports `stdio`, `sse`, and `streamable-http` transports. `InstallMCPServer` writes the stdio form. MCP is only active in Continue's **agent mode**.
- A single `InstallMCPServer["Continue", ...]` covers all three distributions of Continue — the VS Code extension, the JetBrains plugin, and the standalone [`cn` CLI](https://www.npmjs.com/package/@continuedev/cli) (`npm i -g @continuedev/cli`) — because they all read the same `~/.continue/config.yaml` and `<project>/.continue/mcpServers/<*>.yaml` files.

**Troubleshooting `cn` ("MCP Servers: No servers configured" after a successful install):** The `cn` CLI defaults to a Continue-Hub-hosted config (typically labeled `Default Config` in `cn`'s header), **not** your local `~/.continue/config.yaml`. The IDE extensions read the local file by default, but the CLI does not. To point `cn` at the local file:

- **Windows:** `cn --config "$env:USERPROFILE\.continue\config.yaml"`
- **macOS / Linux:** `cn --config ~/.continue/config.yaml`
- Or, inside a running `cn` session, use the `/config` slash command and pick the entry that matches your local file's `name:` field (e.g. `Local Config`).

When `cn` is correctly reading the local file, its header changes from `Config: Default Config` to `Config: <name from your config.yaml>`, and the Wolfram MCP server appears under **MCP Servers** with status `connected`.

**Project scope is supported by Continue's IDE extensions only.** Continue's VS Code extension and JetBrains plugin auto-discover MCP server block files in `<workspace>/.continue/mcpServers/`, but as of `cn` v1.5.47 the standalone CLI does **not** auto-discover them — even when launched from inside the project directory. `cn` only reads the global `~/.continue/config.yaml` by default. Verified by writing a uniquely-named project-scope server (`InstallMCPServer[{"Continue", dir}, "WolframLanguage", "MCPServerName" -> "WolframProjectTest"]`) and observing that `cn` launched from `dir` shows the global Wolfram entry but not the project-scope `WolframProjectTest` entry. If you're a CLI-only user and want a per-project Wolfram server, either:

- Install at global scope (`InstallMCPServer["Continue", "WolframLanguage"]`) and rely on `cn`'s existing config, or
- Point `cn` explicitly at the project block file: `cn --config "C:\path\to\project\.continue\mcpServers\wolfram.yaml"` (Windows) / `cn --config ./.continue/mcpServers/wolfram.yaml` (macOS / Linux), or
- Use the `/config` slash command inside `cn` to switch to the project file at runtime.

### Copilot CLI

| Scope | Config Location |
|-------|----------------|
| Global | `~/.copilot/mcp-config.json` |

**Format:**
```json
{
    "mcpServers": {
        "ServerName": {
            "command": "...",
            "args": ["..."],
            "env": { ... },
            "tools": ["*"]
        }
    }
}
```

Note: Copilot CLI requires the `tools` field to specify which tools to enable. `InstallMCPServer` automatically adds `"tools": ["*"]` to enable all tools.

### Cursor

| Scope | Config Location |
|-------|----------------|
| Global | `~/.cursor/mcp.json` |

**Format:** Same as Claude Desktop (`mcpServers` key).

### Gemini CLI

> **Deprecation notice (announced at Google I/O 2026):** Google is retiring Gemini CLI for free / consumer tiers on **June 18, 2026** and unifying its CLI offering under Antigravity CLI (see [Antigravity (IDE, desktop app, and CLI)](#antigravity-ide-desktop-app-and-cli) below). Enterprise customers on Standard or Enterprise licenses can continue using Gemini CLI unchanged. New users should target `"Antigravity"` (alias `"AntigravityCLI"`) instead — see the [official migration announcement](https://developers.googleblog.com/an-important-update-transitioning-gemini-cli-to-antigravity-cli/).

| Scope | Config Location |
|-------|----------------|
| Global | `~/.gemini/settings.json` |

**Format:** Same as Claude Desktop (`mcpServers` key).

### Qwen Code

Qwen Code is Alibaba's terminal coding agent, forked from Gemini CLI. It reads MCP servers from the `mcpServers` key of its `settings.json`, at both user and project scope.

| Scope | Config Location |
|-------|----------------|
| Global | `~/.qwen/settings.json` |
| Project | `.qwen/settings.json` (in project root) |

**Format:** Same as Claude Desktop (`mcpServers` key).

Note: Qwen Code shares Gemini CLI's config structure but, unlike Gemini CLI, also supports a project-scope `.qwen/settings.json`, so `InstallMCPServer[{"QwenCode", "/path/to/project"}]` installs a server for just that project. Qwen Code auto-migrates older `settings.json` layouts, but `mcpServers` remains a root-level key.

### Antigravity (IDE, desktop app, and CLI)

A **single** `"Antigravity"` client entry covers the Antigravity IDE, the Antigravity 2.0 desktop app, and the Antigravity CLI (the terminal agent that replaces Gemini CLI for free / consumer tiers on **June 18, 2026**). `"AntigravityCLI"`, `"GoogleAntigravity"`, and `"GoogleAntigravityCLI"` are **aliases** of this entry — not separate clients. They share one global config file, so a single entry is required: two entries pointing at the same file would let `DeployAgentTools` create two deployments for one file and let `DeleteObject[AgentToolsDeployment[...]]` corrupt shared state.

| Scope | Condition | Config Location |
|-------|-----------|----------------|
| Global (migrated from pre-2.0, or Antigravity 2.0 / CLI) | `~/.gemini/config/.migrated` is **present** | `~/.gemini/config/mcp_config.json` |
| Global (pre-2.0 install, no migration) | `~/.gemini/config/.migrated` is **absent** | `~/.gemini/antigravity/mcp_config.json` |
| Project (CLI workspace) | — | `.agents/mcp_config.json` (in project root) |

**Format:** Same as Claude Desktop (`mcpServers` key).

`InstallMCPServer["Antigravity"]` (or any alias) auto-detects the global path. When the 2.0 installer migrates a pre-2.0 install forward, it drops a zero-byte `~/.gemini/config/.migrated` marker and both the desktop app and the CLI read `~/.gemini/config/mcp_config.json` (the shared per-user Antigravity config dir, per the official [Gemini-CLI → Antigravity-CLI migration guide](https://antigravity.google/docs/gcli-migration)); the historical `~/.gemini/antigravity/mcp_config.json` is then ignored. So a server installed once is visible to the IDE, the desktop app, and the CLI. Project-scoped installs (`InstallMCPServer[{"Antigravity", dir}]`) write the CLI's workspace file `.agents/mcp_config.json`.

Notes:
- **Do not** put a server in `~/.gemini/antigravity-cli/mcp_config.json` (the CLI's data dir holds skills/cache/settings only, not MCP config). The CLI reads `~/.gemini/config/mcp_config.json`; a stray server in the `antigravity-cli/` dir is reconciled against the real entry as a duplicate. If you have one, delete it.
- The CLI's `/mcp` command reloads the config, which **stops** the running server first. The Wolfram MCP server exits cleanly when the CLI closes its stdin (the MCP stdio shutdown signal). Older paclet builds did not — on Windows the kernel kept spinning after stdin closed, the CLI force-killed it after a timeout, and Go's exec reported the kill as `failed to reload MCP config: failed to stop mcp instance: Wolfram: exit status 1`. Fixed in `Kernel/Server/Local.wl` (`stdinShutdownQ`); update to the latest paclet build if you hit it.
- Workspace skills moved from Gemini CLI's `.gemini/skills/` to Antigravity CLI's `~/.gemini/antigravity-cli/skills/` (global) and `.agents/skills/` (workspace), and workspace MCP config moved from `.gemini/settings.json` to `.agents/mcp_config.json`.
- Antigravity CLI renamed the HTTP-transport field from `"url"` (Gemini CLI) to `"serverUrl"`. The Wolfram MCP server is stdio (`command`/`args`), so this doesn't affect `InstallMCPServer` output — relevant only if you hand-edit an HTTP entry.

#### Antigravity 2.0 troubleshooting

If `InstallMCPServer["Antigravity"]` writes the file but Antigravity 2.0 does not pick the server up, the cause is almost always one of the following:

1. **App restart required.** Antigravity caches the config on launch; "reload window" is not always enough — fully quit and relaunch the app.
2. **Installer directory conflict (Windows).** The Antigravity 2.0 installer can drop `app.asar` into a previous 1.x install dir under `%LOCALAPPDATA%\Programs\Antigravity\resources`. Electron's `.asar` priority then causes the wrong binary to launch, and that binary may read a different config dir than you expect. Reinstall into a clean, dedicated folder (the installer accepts `/DIR="..."`). See the [forum thread](https://discuss.ai.google.dev/t/fixing-the-antigravity-2-0-installer-directory-conflict/145591).
3. **macOS GUI launch doesn't inherit `$PATH`.** When Antigravity is launched from Finder/Dock, MCP servers that rely on user-shell `$PATH` (including the `wolframscript`/`wolfram` resolution used by the Wolfram MCP server) crash silently. Either launch Antigravity from a terminal, or pass an absolute command path in `mcp_config.json`. See the [bug report](https://discuss.ai.google.dev/t/bug-mcp-servers-crash-with-executable-file-not-found-in-path-when-antigravity-is-launched-via-macos-gui/138495).
4. **WSL file permissions.** When Antigravity is running inside WSL, the agent may not be able to write `~/.gemini/` on the Linux side — `InstallMCPServer` succeeds but the server is invisible at runtime. Run `InstallMCPServer` from within the same WSL distribution Antigravity is launched from.
5. **Cloud-synced settings overriding local edits.** Google syncs some Antigravity settings to your Google account. If the cloud copy doesn't list your server, Antigravity may overwrite your local `mcp_config.json` on next launch. Sign out / sign back in to force a resync after installing.

Post-migration directory layout (Antigravity 2.0 creates several siblings under `~/.gemini/` during the 1.x → 2.0 upgrade — `InstallMCPServer` only writes to the one the IDE actually reads):

| Path | Role |
|------|------|
| `~/.gemini/antigravity/` | Pre-migration runtime data; the historical MCP config path is here |
| `~/.gemini/config/` | Post-migration shared per-user config; `mcp_config.json` here is read by **both** the migrated IDE and the Antigravity CLI, alongside the `.migrated` marker |
| `~/.gemini/antigravity-cli/` | Antigravity CLI skills, cache, and settings — **not** MCP config (the CLI reads `~/.gemini/config/mcp_config.json`) |
| `~/.gemini/antigravity-ide/` | Old pre-2.0 IDE data — not read by 2.0; safe to delete after upgrading |
| `~/.gemini/antigravity-backup/` | Pre-migration backup created by the 2.0 installer; safe to delete after confirming 2.0 works |
| `~/.gemini/antigravity-browser-profile/` | Embedded browser profile for the in-app browser tool |

### Augment Code

| Scope | Config Location |
|-------|----------------|
| Global | `~/.augment/settings.json` |

**Format:** Same as Claude Desktop (`mcpServers` key).

Note: Augment Code uses a single config file at `~/.augment/settings.json` on all platforms (macOS, Windows, Linux). It supports stdio, HTTP, and SSE transports; `InstallMCPServer` writes the standard stdio form. Augment Code has no project-level MCP configuration — server entries can also be managed from the Auggie CLI via `auggie mcp add` / `auggie mcp list` / `auggie mcp remove`.

On Windows, `InstallMCPServer` automatically rewrites the `command` to its 8.3 short-path form (e.g. `C:\PROGRA~1\WOLFRA~1\Wolfram\15.0\wolfram.exe`) to work around a shell-invocation quirk where spaces in `C:\Program Files\...` cause cmd.exe to fail with `'C:\Program' is not recognized as an internal or external command`.

### Augment Code IDE

The Augment Code VS Code extension stores its MCP servers separately from the Auggie CLI. Use `"AugmentCodeIDE"` (not `"AugmentCode"`) to target the extension.

| OS | Config Location |
|----|----------------|
| macOS | `~/Library/Application Support/Code/User/globalStorage/augment.vscode-augment/augment-global-state/mcpServers.json` |
| Windows | `%APPDATA%\Code\User\globalStorage\augment.vscode-augment\augment-global-state\mcpServers.json` |
| Linux | `~/.config/Code/User/globalStorage/augment.vscode-augment/augment-global-state/mcpServers.json` |

**Format (JSON array at root, not `mcpServers` object):**
```json
[
    {
        "type": "stdio",
        "name": "ServerName",
        "command": "...",
        "args": ["..."],
        "env": { ... }
    }
]
```

Notes:
- This is the only supported client whose config file is a **JSON array at the root** rather than an object with an `mcpServers`/`servers`/`context_servers` key. `InstallMCPServer` upserts by the `name` field inside each array entry.
- The Windows 8.3 short-path coercion applied to the CLI variant (`"AugmentCode"`) applies here too — the VS Code extension also shell-invokes the command on Windows.
- No project-level MCP configuration — the VS Code extension reads a single global file.
- After `InstallMCPServer` writes the file, VS Code may need to be reloaded (`Ctrl+Shift+P` → "Reload Window") for the extension to pick up the change.

If you primarily use the Auggie CLI instead of the VS Code extension, use `"AugmentCode"` — the two configurations are independent.

### Goose

| OS | Config Location |
|----|----------------|
| macOS | `~/.config/goose/config.yaml` |
| Linux | `~/.config/goose/config.yaml` |
| Windows | `%APPDATA%\Block\goose\config\config.yaml` |

**Format (YAML):**
```yaml
extensions:
  ServerName:
    name: ServerName
    cmd: "..."
    args: ["...", "..."]
    enabled: true
    envs:
      KEY: value
    type: stdio
    timeout: 300
```

Note: Goose uses YAML with an `extensions` key (not `mcpServers`) and renames several fields: `command` → `cmd`, `env` → `envs`. `InstallMCPServer` automatically adds the required `name`, `enabled: true`, `type: stdio`, and `timeout: 300` fields. Goose has no project-level configuration.

### Junie (JetBrains IDE plugin + Junie CLI)

| Scope | Config Location |
|-------|----------------|
| Global | `~/.junie/mcp/mcp.json` |
| Project | `.junie/mcp/mcp.json` (in project root) |

**Format:** Same as Claude Desktop (`mcpServers` key).

Junie is JetBrains' AI coding agent. **A single `InstallMCPServer["Junie", ...]` call covers both the JetBrains IDE plugin and the standalone Junie CLI** — they read the same files. Specifically:

- The user-scope file at `~/.junie/mcp/mcp.json` is shared across every JetBrains IDE that hosts the Junie plugin (IntelliJ IDEA, PyCharm, WebStorm, GoLand, PhpStorm, RubyMine, RustRover, Rider, etc.) **and** the standalone `junie` CLI. There is no per-IDE config split.
- The project-scope file at `.junie/mcp/mcp.json` (in the project root) is designed to be checked into version control and is read by the same plugin and CLI.
- Junie auto-reloads `mcp.json` changes, so no IDE restart is needed after running `InstallMCPServer`.

### Kimi Code

| Scope | Config Location |
|-------|----------------|
| Global | `~/.kimi/mcp.json` |

**Format:** Same as Claude Desktop (`mcpServers` key).

Kimi Code (also known as Kimi CLI) is Moonshot AI's terminal coding agent. It reads MCP servers from the `mcpServers` key of `~/.kimi/mcp.json` using the standard stdio entry shape (`command`, `args`, `env`). Only global installation is supported; there is no documented project-scope config file, so `InstallMCPServer["KimiCode", ...]` writes the user-level file. Verify the installation with `kimi mcp list` (or `kimi mcp test Wolfram`, since built-in servers are installed under the `"Wolfram"` config key by default).

### Kiro

| Scope | Config Location |
|-------|----------------|
| Global | `~/.kiro/settings/mcp.json` |
| Project | `.kiro/settings/mcp.json` (in project root) |

**Format:**
```json
{
    "mcpServers": {
        "ServerName": {
            "command": "...",
            "args": ["..."],
            "env": { ... },
            "disabled": false,
            "autoApprove": []
        }
    }
}
```

Note: Kiro uses the standard `mcpServers` format with optional `disabled` and `autoApprove` fields. `InstallMCPServer` automatically adds these defaults.

### LM Studio

| OS | Config Location |
|----|----------------|
| macOS | `~/.lmstudio/mcp.json` |
| Windows | `%USERPROFILE%\.lmstudio\mcp.json` |
| Linux | `~/.lmstudio/mcp.json` |

**Format:** Same as Claude Desktop (`mcpServers` key). LM Studio "follows Cursor's `mcp.json` notation," so the standard `command`/`args`/`env` server entry works as-is — no client-specific fields are added.

Notes:
- LM Studio is a cross-platform (macOS/Windows/Linux) desktop app for running local LLMs that also acts as an MCP client. The same `mcp.json` is used on every OS, under `~/.lmstudio/`. The in-app editor (Program tab → Install → Edit `mcp.json`) opens this same file.
- It supports both local stdio and remote MCP servers; `InstallMCPServer` writes the stdio form. There is no project-level MCP configuration.
- **macOS quirk:** there is a [known LM Studio bug](https://github.com/lmstudio-ai/lmstudio-bug-tracker/issues/1371) where a stray *copy* of `mcp.json` may also appear at `~/.cache/lm-studio/mcp.json`. The primary, correct file is `~/.lmstudio/mcp.json` (what `InstallMCPServer` writes); ignore the cache copy.

### Codex CLI

| Scope | Config Location |
|-------|----------------|
| Global | `~/.codex/config.toml` |
| Project | `.codex/config.toml` (in project root) |

**Format (TOML):**
```toml
[mcp_servers.ServerName]
command = "..."
args = ["..."]
enabled = true

[mcp_servers.ServerName.env]
KEY = "value"
```

Note: Project-level Codex configuration is stored in `.codex/config.toml`. This lets `InstallMCPServer[{"Codex", "/path/to/project"}]` install a server for just that project.

Note: `InstallMCPServer` and `UninstallMCPServer` (and `DeployAgentTools`, which uses the same code) read and write `config.toml` with the built-in `Import`/`Export` (`"TOML"` format), so they rewrite the whole file: values in other tables are kept, but comments are removed, keys are re-sorted, multi-line strings are written as single-line strings with `\n` escapes, and non-ASCII characters are written as `\u` escapes (so that non-ASCII keys stay quoted, as TOML requires). A file that can't be parsed is never rewritten (`InvalidMCPConfiguration`).

### OpenCode

| Scope | Config Location |
|-------|----------------|
| Global | `~/.config/opencode/opencode.json` |
| Project | `opencode.json` (in project root) |

**Format:**
```json
{
    "mcp": {
        "ServerName": {
            "type": "local",
            "command": ["...", "arg1", "arg2"],
            "enabled": true,
            "environment": { ... }
        }
    }
}
```

Note: OpenCode uses a different format where the command and args are combined into a single `command` array.

### Visual Studio Code

| OS | Config Location |
|----|----------------|
| macOS | `~/Library/Application Support/Code/User/mcp.json` |
| Windows | `%APPDATA%\Code\User\mcp.json` |
| Linux | `~/.config/Code/User/mcp.json` |
| Project | `.vscode/mcp.json` |

**Format:**
```json
{
    "servers": {
        "ServerName": {
            "command": "...",
            "args": ["..."],
            "env": { ... }
        }
    }
}
```

Note: VS Code uses a dedicated `mcp.json` file with `servers` at the root level.

### Windsurf

| OS | Config Location |
|----|----------------|
| macOS/Linux | `~/.codeium/windsurf/mcp_config.json` |
| Windows | `%USERPROFILE%\.codeium\windsurf\mcp_config.json` |

**Format:** Same as Claude Desktop (`mcpServers` key).

### Zed

| Scope | Config Location |
|-------|----------------|
| Global (macOS/Linux) | `~/.config/zed/settings.json` |
| Global (Windows) | `%APPDATA%\Zed\settings.json` |
| Project | `.zed/settings.json` |

**Format:**
```json
{
    "context_servers": {
        "ServerName": {
            "command": "...",
            "args": ["..."],
            "env": { ... }
        }
    }
}
```

Note: Zed uses `context_servers` instead of `mcpServers`. The inner server entry format is the same as Claude Desktop.

## Agent Skills Locations

Besides MCP servers, AgentTools can install [agent skills](https://agentskills.io/specification) (directories containing a `SKILL.md` file) into the skills directory of most supported clients. Skills are copied into each client's **native** skills directory. The shared `~/.agents/skills` (`.agents/skills` in a project) is only used where it is the client's primary or only location, so deploying to one client does not expose the skills to every client that happens to read the shared directory.

The table lists the **skills root** for each client: the directory that contains the skill folders (a skill named `my-skill` is installed to `<root>/my-skill/`).

| Client | User Skills Directory | Project Skills Directory | Notes |
|--------|-----------------------|--------------------------|-------|
| Amazon Q Developer | — | — | The legacy Q Developer CLI has no skills. Its successor, Kiro CLI, uses `~/.kiro/skills` (use the `"Kiro"` client). |
| Antigravity | `~/.gemini/config/skills` or `~/.gemini/antigravity/skills` | `.agents/skills` | `~/.gemini/config/skills` once `~/.gemini/config/.migrated` exists, otherwise the legacy location (like the MCP config file). |
| Augment Code | `~/.augment/skills` | `.augment/skills` | Shared with Augment Code IDE. |
| Augment Code IDE | `~/.augment/skills` | `.augment/skills` | Shared with Augment Code. Skills are a beta feature of the extension. |
| Claude Code | `~/.claude/skills` | `.claude/skills` | Does not read `.agents/skills`. |
| Claude Desktop | — | — | Chat and Cowork only use skills uploaded to the claude.ai account; the Code tab reads `~/.claude/skills` (use the `"ClaudeCode"` client). |
| Cline | `~/.cline/skills` | `.cline/skills` | The documented locations (Cline also reads `.agents/skills`). |
| Codex CLI | `~/.agents/skills` | `.agents/skills` | The primary location; `~/.codex/skills` is deprecated. |
| Continue | `~/.continue/skills` | `.continue/skills` | |
| Copilot CLI | `~/.copilot/skills` | `.github/skills` | Shared with Visual Studio Code. |
| Cursor | `~/.cursor/skills` | `.cursor/skills` | Also reads the `.agents`, `.claude`, and `.codex` skills directories. |
| Gemini CLI | `~/.gemini/skills` | `.gemini/skills` | `.agents/skills` (v0.28+) takes precedence within the same scope. |
| Goose | `~/.agents/skills` | `.agents/skills` | The canonical location. |
| Junie | `~/.junie/skills` | `.junie/skills` | |
| Kimi Code | `~/.kimi/skills` | `.kimi/skills` | |
| Kiro | `~/.kiro/skills` | `.kiro/skills` | |
| LM Studio | — | — | No skills support. |
| OpenCode | `~/.config/opencode/skills` | `.opencode/skills` | The same path on Windows (`%USERPROFILE%\.config\opencode\skills`). |
| Qwen Code | `~/.qwen/skills` | `.qwen/skills` | |
| Visual Studio Code | `~/.copilot/skills` | `.github/skills` | Shared with Copilot CLI. |
| Windsurf | `~/.codeium/windsurf/skills` | `.windsurf/skills` | |
| Zed | `~/.agents/skills` | `.agents/skills` | The only location. |

User skills directories are relative to `$HomeDirectory` on every operating system (`~` above), and project skills directories are relative to the project directory. Client-specific environment variables that relocate a client's home (such as `CLAUDE_CONFIG_DIR` or `CODEX_HOME`) are not consulted, consistent with the MCP install locations; use a `File[...]` target or the `"SkillsDirectory"` option of `DeployAgentTools` for custom locations.

Several clients share a skills directory (Codex, Goose, and Zed; Copilot CLI and Visual Studio Code; Augment Code and Augment Code IDE). `DeployAgentTools` keeps track of which deployments use each installed skill directory, so removing one deployment never deletes skills that another deployment still uses.

### Installing Skills

`DeployAgentTools` deploys the MCP servers and agent skills of an `AgentToolsObject` together as one tracked unit that `DeleteObject` removes again; it uses the user skills directory for a `"ClientName"` target and the project skills directory for a `{"ClientName", dir}` target. `InstallAgentSkills` and `UninstallAgentSkills` are the low-level functions that copy skills into (or remove them from) a skills directory without any tracking:

```wl
(* Deploy a built-in toolset: the WolframLanguage MCP server plus the wolfram-language, wolfram-notebooks, wolfram-paclets, wolfram-debugging, and wolfram-agent-tools skills *)
DeployAgentTools["ClaudeCode", "WolframLanguage"]

(* Deploy a bundle of MCP servers and agent skills *)
DeployAgentTools["ClaudeCode", "PublisherID/MyPaclet/MyPaclet"]

(* Copy a skill directory into Cursor's user skills directory *)
InstallAgentSkills["Cursor", File["path/to/my-skill"]]

(* Project scope, or any skills directory *)
InstallAgentSkills[{"ClaudeCode", "path/to/project"}, File["path/to/my-skill"]]
InstallAgentSkills[File["path/to/skills"], File["path/to/my-skill"]]

(* Remove a skill by name *)
UninstallAgentSkills["Cursor", "my-skill"]
```

Clients without skills support (Amazon Q Developer, Claude Desktop, and LM Studio) fail with `UnsupportedSkillsClient` (or `UnsupportedSkillsClientProject` for a project target). `DeployAgentTools` installs only the MCP server of a built-in toolset on these clients, without a warning. See [agent-tools-objects.md](agent-tools-objects.md) for skill specifications, bundles, and how deployments track and remove skills.

## Using Other MCP Clients

AgentTools can be used with any MCP client that supports the stdio transport. If your client is not listed above, you can manually configure it using the server's command, arguments, and environment variables.

### Server Configuration

The basic configuration requires:

| Field | Value |
|-------|-------|
| Command | `/full/path/to/wolfram` (or `wolfram.exe` on Windows) |
| Arguments | ``-run PacletSymbol["Wolfram/AgentTools","Wolfram`AgentTools`StartMCPServer"][] -noinit -noprompt`` |

### Environment Variables

Include these environment variables for proper operation:

| Variable | Description |
|----------|-------------|
| `MCP_SERVER_NAME` | Name of the MCP server to run (e.g. `"WolframLanguage"`, optional) |
| `WOLFRAM_BASE` | Path to Wolfram base directory (`$BaseDirectory`) |
| `WOLFRAM_USERBASE` | Path to user's Wolfram files (`$UserBaseDirectory`) |
| `WOLFRAM_LOCALBASE` | Path to `LocalObject` storage (the directory of `$LocalBase`) |
| `APPDATA` | (Windows only) Path to application data (typically `ParentDirectory[$UserBaseDirectory]`) |
| `MCP_APPS_ENABLED` | Set to `"false"` to disable [MCP Apps](mcp-apps.md) UI resources (optional) |
| `MCP_APPS_NOTEBOOK_METHOD` | Set to `"Inline"` to embed [MCP Apps](mcp-apps.md) notebooks inline instead of deploying them to the cloud (experimental, optional) |
| `WOLFRAM_CLOUDBASE` | Set to a cloud base URL (e.g. `"https://www.test.wolframcloud.com"`) to override `$CloudBase` for the server session; cloud URLs in [MCP Apps](mcp-apps.md) assets are rewritten to match (optional, primarily for internal purposes) |
| `LLMKIT_ENABLED` | Set to `"false"` to make the context tools (`WolframContext`, etc.) behave as if the user has no LLMKit subscription, without emitting subscription warnings (optional) |
| `MCP_TOOL_OPTIONS` | JSON string of tool option overrides, set automatically by `"ToolOptions"` (optional) |
| `SUBMIT_USAGE_DATA` | Set to `"false"` to opt out of [usage data](usage-data.md) collection (or `"true"` to opt a custom server in); set automatically by `"SubmitUsageData"` (optional) |

### Getting the Configuration

You can generate the JSON configuration for manual use:

```wl
MCPServerObject["Wolfram"]["JSONConfiguration"]
```

This returns a JSON string with the complete server configuration that you can adapt to your client's format.

### Setup Instructions

For clients not listed here, consult the [MCP documentation](https://modelcontextprotocol.io/) or your client's documentation for instructions on configuring stdio-based MCP servers.

## Options

### DevelopmentMode

Controls how the MCP server is started:

| Value | Behavior |
|-------|----------|
| `False` (default) | Uses the installed paclet via `PacletSymbol` |
| `True` | Uses `Scripts/StartMCPServer.wls` from the current paclet location |
| `"path/to/directory"` | Uses `Scripts/StartMCPServer.wls` from the specified directory |

This is useful for testing local changes without reinstalling the paclet:

```wl
InstallMCPServer["ClaudeCode", "DevelopmentMode" -> True]
```

### WolframCommand

Overrides the executable written to the `command` field of the client configuration:

| Value | Behavior |
|-------|----------|
| `Automatic` (default) | The `wolfram` executable inside `$InstallationDirectory` for the current operating system |
| `"path/to/executable"` | Written verbatim as the `command` field |

This lets a client launch a standalone executable or wrapper script instead of the local Wolfram kernel. Pair it with `"CommandLineArguments"` when that executable does not accept the default kernel arguments:

```wl
InstallMCPServer["ClaudeCode", "WolframLanguage",
    "WolframCommand"       -> "/usr/local/bin/wolfram-mcp",
    "CommandLineArguments" -> {}
]
```

Any other value fails with `InstallMCPServer::InvalidWolframCommand`.

### CommandLineArguments

Overrides the argument list written to the `args` field of the client configuration:

| Value | Behavior |
|-------|----------|
| `Automatic` (default) | The standard kernel arguments that start the server: `-run "PacletSymbol[...][]" -noinit -noprompt` |
| `{"arg1", "arg2", ...}` | Written verbatim as the `args` field; an empty list is allowed |

The value must be a list of strings — MCP clients expect `args` to be a JSON array, so a single string fails with `InstallMCPServer::InvalidCommandLineArguments`. A non-`False` `"DevelopmentMode"` replaces the arguments with its own, so it takes precedence over this option.

### ProcessEnvironment

Specifies additional environment variables to include in the configuration:

```wl
InstallMCPServer["ClaudeCode", ProcessEnvironment -> <|"MY_VAR" -> "value"|>]
```

By default, `InstallMCPServer` includes:
- `MCP_SERVER_NAME`
- `WOLFRAM_BASE`
- `WOLFRAM_USERBASE`
- `APPDATA` (Windows only)

### EnableLLMKit

Controls whether the [LLMKit](https://www.wolfram.com/notebook-assistant-llm-kit)-backed features of the context tools (`WolframContext`, `WolframAlphaContext`, `WolframLanguageContext`) are enabled for the installed server:

| Value | Behavior |
|-------|----------|
| `Automatic` (default) | Equivalent to `True` |
| `True` | LLMKit features are enabled; the context tools use the LLMKit subscription when available |
| `False` | LLMKit features are disabled; sets `LLMKIT_ENABLED=false` in the server environment. The context tools then behave as if the user has no LLMKit subscription, but no subscription warnings are shown, and the install-time subscription check is skipped |

```wl
InstallMCPServer["ClaudeDesktop", "EnableLLMKit" -> False]
```

### EnableMCPApps

Controls whether [MCP Apps](mcp-apps.md) UI resources are enabled for the installed server:

| Value | Behavior |
|-------|----------|
| `True` (default) | MCP Apps are enabled; the server will negotiate UI support with compatible clients |
| `False` | MCP Apps are disabled; sets `MCP_APPS_ENABLED=false` in the server environment |

```wl
InstallMCPServer["ClaudeDesktop", "EnableMCPApps" -> False]
```

### MCPServerName

Controls the key used for the server entry in the client's configuration file:

| Value | Behavior |
|-------|----------|
| `Automatic` (default) | Uses the server's `"MCPServerName"` property if set, otherwise falls back to `"Name"` |
| `"CustomName"` | Uses the specified string as the config key |

All built-in servers (`Wolfram`, `WolframAlpha`, `WolframLanguage`, `WolframPacletDevelopment`) share the config key `"Wolfram"` by default. This means installing one built-in server variant replaces any previously installed built-in variant in the same client — they are mutually exclusive configurations of the same Wolfram MCP server.

To install multiple built-in servers side by side, override the config key:

```wl
InstallMCPServer["ClaudeDesktop", "Wolfram", "MCPServerName" -> "WolframBasic"]
InstallMCPServer["ClaudeDesktop", "WolframLanguage", "MCPServerName" -> "WolframDev"]
```

User-created servers are unaffected — they continue to use their `"Name"` as the config key.

This option works with both `InstallMCPServer` and `UninstallMCPServer`. When uninstalling, use the same `"MCPServerName"` override that was used at install time:

```wl
(* Uninstall the "WolframDev" entry that was installed with a custom name *)
UninstallMCPServer["ClaudeDesktop", "WolframLanguage", "MCPServerName" -> "WolframDev"]
```

### SubmitUsageData

Controls whether the installed server collects and submits [usage data](usage-data.md) — which MCP client is used, which tools and prompts are called, and whether each call succeeded, together with the product identity information of the Wolfram installation (license, machine ID, product, release, and so on), but never any content:

| Value | Behavior |
|-------|----------|
| `Automatic` (default) | Nothing is added to the configuration; the server's `"EnableUsageData"` property decides, so built-in servers collect usage data (unless it has been turned off globally with the preferences panel's checkbox) and custom servers do not |
| `False` | Opts out; sets `SUBMIT_USAGE_DATA=false` in the server environment |
| `True` | Opts in even for a custom server; sets `SUBMIT_USAGE_DATA=true` |

```wl
InstallMCPServer["ClaudeCode", "WolframLanguage", "SubmitUsageData" -> False]
```

The system preferences panel's checkbox turns usage data off for every built-in server installation on the machine at once — a global setting that each server reads when it starts, so nothing needs to be re-installed — while an explicit `"SubmitUsageData"` value still takes precedence (see [preferences-content.md](preferences-content.md)).

### ToolOptions

Customizes the behavior of built-in MCP tools at install time. The value is an association mapping tool names to their option overrides:

```wl
InstallMCPServer["ClaudeCode", "WolframLanguage",
    "ToolOptions" -> <|
        "WolframLanguageEvaluator" -> <|"Method" -> "Local", "TimeConstraint" -> 120|>,
        "WolframLanguageContext"   -> <|"MaxItems" -> 20|>
    |>
]
```

Options are serialized to the `MCP_TOOL_OPTIONS` environment variable and read by the server at startup. See [tools.md](tools.md#tool-options) for the full list of per-tool options.

Unrecognized tool names or option names generate warnings but do not prevent installation (for forward compatibility).

### VerifyLLMKit

Controls whether to check LLMKit subscription requirements:

| Value | Behavior |
|-------|----------|
| `True` (default) | Warns or errors if tools require LLMKit subscription |
| `False` | Skips the LLMKit check |

LLMKit subscriptions belong to Wolfram Cloud accounts, so if the kernel isn't connected to the Wolfram Cloud, the check issues `CloudAccountRequired` or `CloudAccountSuggested` instead of `LLMKitRequired` or `LLMKitSuggested`. For a server that requires LLMKit (whose installation fails without it), the check first evaluates `CloudConnect[]` to show the login dialog. It does this at most once per kernel session, and only in a notebook front end session (`$Notebooks`, with `$EvaluationEnvironment` `"Session"`), outside of an MCP server and of preemptive evaluations (`$SynchronousEvaluation`). Without a front end, `CloudConnect[]` reads a verification code from stdin, where no one may be there to answer.

### ApplicationName

Specifies which MCP client the configuration file belongs to:

| Value | Behavior |
|-------|----------|
| `Automatic` (default) | Auto-detects the client from the file path or content |
| `"ClientName"` | Explicitly specifies the target client |

This option works with both `InstallMCPServer` and `UninstallMCPServer`. It is useful when installing to a `File[...]` target where the client cannot be auto-detected from the path:

```wl
InstallMCPServer[File["config.json"], "ApplicationName" -> "Cline"]
UninstallMCPServer[File["config.json"], "ApplicationName" -> "Cline"]
```

## Querying Supported Clients

The public variable `$SupportedClients` provides an association of all supported client metadata (MCP servers and/or agent skills). It can be used to programmatically query which clients are supported and inspect their configuration details. `$SupportedMCPClients` is the subset of clients that support MCP servers (those with an `"InstallLocation"`); today this is every client, and it remains available for backward compatibility.

```wl
(* List all supported client names *)
Keys[$SupportedClients]
(* {"AmazonQ", "Antigravity", "AugmentCode", "AugmentCodeIDE", "ClaudeCode", ...} *)

(* Get metadata for a specific client *)
$SupportedClients["ClaudeDesktop"]
(* <|"Aliases" -> {"Claude"}, "ConfigFormat" -> "JSON", "ConfigKey" -> {"mcpServers"}, ...|> *)

(* Clients that support agent skills *)
Keys @ Select[$SupportedClients, #["SkillsSupport"] &]
```

Besides the fields of the registry entry (see [Client Entry Structure](#client-entry-structure)), each metadata association contains these derived fields:

| Field | Description |
|-------|-------------|
| `"Name"` | The canonical client name |
| `"ProjectSupport"` | Whether `InstallMCPServer` supports project-level installation (`"ProjectPath"` is set) |
| `"SkillsSupport"` | Whether the client has a user skills directory (`"SkillsLocation"` is set) |
| `"SkillsProjectSupport"` | Whether the client has a project skills directory (`"SkillsProjectPath"` is set) |
| `"ServerConverter"` | The server converter function (`Identity` if none) |

### Detecting Installed Clients

`DetectedMCPClients[]` returns the subset of `$SupportedMCPClients` whose user-scope MCP config file exists on the current machine — a quick way to discover which supported clients are actually installed before calling `InstallMCPServer`.

```wl
(* Names of clients that appear to be installed locally *)
Keys @ DetectedMCPClients[ ]
(* {"ClaudeCode", "Cursor", "VisualStudioCode", ...} *)

(* Full metadata for detected clients *)
DetectedMCPClients[ ]
(* <|"ClaudeCode" -> <|...|>, "Cursor" -> <|...|>, ...|> *)
```

The result is keyed by canonical client name and preserves the ordering of `$SupportedMCPClients`. Detection is based purely on the existence of each client's `"InstallLocation"` config file for the current `$OperatingSystem`; project-scope config files (`"ProjectPath"`) are not checked.

## Adding Support for New Clients

All client configuration is centralized in `$supportedClients` in `Kernel/SupportedClients.wl`. To add support for a new client, add an entry to this association.

### Client Entry Structure

Each entry is keyed by the canonical client name and contains an association with the following fields:

| Field | Required | Description |
|-------|----------|-------------|
| `"DisplayName"` | Yes | Human-readable name shown to users |
| `"Aliases"` | Yes | List of alternative names (can be empty `{ }`) |
| `"ConfigFormat"` | Yes | File format: `"JSON"`, `"TOML"`, or `"YAML"` |
| `"ConfigKey"` | Yes | Key path to the servers section (e.g. `{"mcpServers"}` or `{"servers"}`) |
| `"URL"` | Yes | Client's website or download page |
| `"InstallLocation"` | For MCP | Config file path(s) per OS (see below). A client without it doesn't support MCP servers: it is not part of `$SupportedMCPClients`, and `InstallMCPServer` fails with `UnsupportedMCPClient`. |
| `"DefaultToolset"` | Yes | Predefined server name to use when `InstallMCPServer`/`DeployAgentTools` is called with `Automatic`. Use `"WolframLanguage"` for coding-oriented clients and `"Wolfram"` for general-purpose chat clients. |
| `"ProjectPath"` | No | Relative path components for project-level config |
| `"ServerConverter"` | No | Function to transform the standard server entry into a client-specific format |
| `"SkillsLocation"` | No | The user [skills directory](#agent-skills-locations) (the directory that contains skill folders), in the same format as `"InstallLocation"` |
| `"SkillsProjectPath"` | No | Relative path components of the project skills directory |

### Example Entry

```wl
"NewClient" -> <|
    "DisplayName"     -> "New Client",
    "DefaultToolset"  -> "WolframLanguage",
    "Aliases"         -> { "NC" },
    "ConfigFormat"    -> "JSON",
    "ConfigKey"       -> { "mcpServers" },
    "URL"             -> "https://newclient.example.com",
    "ProjectPath"     -> { ".newclient.json" },
    "InstallLocation" -> <|
        "MacOSX"  :> { $HomeDirectory, ".newclient", "config.json" },
        "Windows" :> { $HomeDirectory, "AppData", "Roaming", "NewClient", "config.json" },
        "Unix"    :> { $HomeDirectory, ".config", "newclient", "config.json" }
    |>,
    "SkillsLocation"    :> { $HomeDirectory, ".newclient", "skills" },
    "SkillsProjectPath" -> { ".newclient", "skills" }
|>
```

If the install location is the same on all platforms, use a single `RuleDelayed` instead of a per-OS association:

```wl
"InstallLocation" :> { $HomeDirectory, ".newclient", "config.json" }
```

Always use `RuleDelayed` (`:>`) for paths that contain `$HomeDirectory`, so that they are evaluated when used (the registry is cached in the paclet's MX file) and tests can isolate them by `Block`ing `$HomeDirectory`.

### Custom Server Converters

If the client uses a non-standard server entry format, provide a `"ServerConverter"` function. This function receives a standard server association (with `"command"`, `"args"`, `"env"` keys) and should return the client-specific format. For example, Cline adds `"disabled"` and `"autoApprove"` fields:

```wl
convertToClineFormat[ server_Association ] := Enclose[
    Module[ { result },
        result = ConfirmBy[ server, AssociationQ, "Server" ];
        result[ "disabled" ] = False;
        result[ "autoApprove" ] = { };
        result
    ],
    throwInternalFailure
];
```

## Related Files

- `Kernel/SupportedClients.wl` - Supported client definitions (MCP and agent skills locations) and format converters
- `Kernel/InstallMCPServer.wl` - Installation and uninstallation implementation, and the location helpers (`installLocation`, `projectInstallLocation`, `skillsLocation`, `projectSkillsLocation`)
- `Kernel/AgentSkills.wl` - Agent skills installation (`InstallAgentSkills`, `UninstallAgentSkills`; see [agent-tools-objects.md](agent-tools-objects.md))
- `Kernel/DeployAgentTools.wl` - Managed deployment of agent tools (see [deploy-agent-tools.md](deploy-agent-tools.md))
- `Kernel/CreateMCPServer.wl` - Server creation and JSON configuration generation
- `Kernel/MCPServerObject.wl` - Server object structure

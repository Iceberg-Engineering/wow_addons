# Agent names and models

The agent definitions in [`agents/`](agents/) are the single source of truth. This file maps each role to its name and model tier, and each tier to a concrete model, so models can be changed here in one place.

## Roles

| Role | Name | Tier | Definition |
| --- | --- | --- | --- |
| leader | Börje | A | [agents/leader.md](agents/leader.md) |
| developer | Ulf | B | [agents/developer.md](agents/developer.md) |
| tester | Tore | B | [agents/tester.md](agents/tester.md) |
| reviewer | Gunvor | A, maximum reasoning effort | [agents/reviewer.md](agents/reviewer.md) |
| security | Sigvard | A | [agents/security.md](agents/security.md) |
| architect | Arne | B | [agents/architect.md](agents/architect.md) |
| integration | Ingvar | A | [agents/integration.md](agents/integration.md) |

## Tiers

| Tier | Meaning | Model (2026-12-01) | Claude Code alias |
| --- | --- | --- | --- |
| A | Strongest reasoning, highest reasoning effort the system supports | Claude Opus 5.5 (`claude-opus-5-5`) | `opus` |
| B | Balanced coding model, good speed and cost | Claude Sonnet 5.5 (`claude-sonnet-5-5`) | `sonnet` |
| C | Small and fast, for mechanical tasks. No role uses it by default; the leader may use it for trivial lookups | Claude Haiku 5.5 (`claude-haiku-5-5`) | `haiku` |

If the agent system in use can't choose a model per agent, run every role on the Tier A model.

## Generated files

| System | Location | Notes |
| --- | --- | --- |
| Claude Code subagents | [`.claude/agents/`](.claude/agents/) | One file per role. Same instructions as `agents/`, with Claude Code frontmatter (`name`, `description`, `model`). Each says it is generated. |
| Claude Code project memory | [`CLAUDE.md`](CLAUDE.md) | Imports `AGENTS.md`, so Claude Code reads the same guide. |

To change a role, edit `agents/<role>.md`, then rewrite `.claude/agents/<role>.md` as:

1. Frontmatter: `name: <role>`, `description: <Name> (<role>). <description>`, `model:` the Claude Code alias for the role's tier (table above).
2. The comment `<!-- Generated from agents/<role>.md (model tier <tier>, see agent-names.md). Edit that file, not this one. -->`.
3. The body of `agents/<role>.md` (everything after its metadata header), unchanged.

The rename tool and the name check skip `.claude/` (`tools/renaming.lua`), so after a rename regenerate every file in `.claude/agents/`. Tools that read `AGENTS.md` directly need nothing generated.

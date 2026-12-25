# Fathom: roadmap

Since 2026-12-25 the roadmap for Fathom, its modules and the standalones (Huddle, Hubbub, Larder, SealBark) lives in GitHub issues, not in this file. This page only says where to look. The old item tables, with every finished item and its status, are kept as history in [ROADMAP-archive.md](ROADMAP-archive.md).

## Where work lives

- **Issues:** <https://github.com/Iceberg-Engineering/wow_addons/issues>. Every open and upcoming item is an issue. Items moved from the old tables keep their old number as a title prefix (for example `[R2.8]`, `[1.4b]`) and end with a "_Migrated from ..._" line.
- **Milestones:** <https://github.com/Iceberg-Engineering/wow_addons/milestones>. A round is a milestone:
  - [Fathom round 1: foundation and ports](https://github.com/Iceberg-Engineering/wow_addons/milestone/1)
  - [Fathom round 2: unit frames, action bars, auras, profiles](https://github.com/Iceberg-Engineering/wow_addons/milestone/2)
  - [Fathom round 3: group frames and bags](https://github.com/Iceberg-Engineering/wow_addons/milestone/3)
  - [Fathom round 4: everything else](https://github.com/Iceberg-Engineering/wow_addons/milestone/4)

  A new round gets a new milestone.
- **What is built:** the "Build status" table in [DESIGN.md](DESIGN.md#build-status), and the changelogs.

## Labels

| Label | Meaning |
| --- | --- |
| `roadmap` | Moved from the old roadmap tables |
| `review-follow-up` | A follow-up from a project review (the old R*n*.*m* rows) |
| `addon:fathom` | Fathom or one of its modules |
| `owner:linus` | Needs something from Linus, the maintainer (the old **(maintainer)** marks) |
| `status:in-progress` | Being worked on |
| `bug`, `enhancement`, `documentation`, `accessibility`, `question` | GitHub's usual meanings |

Add a label (for example `addon:huddle`, `addon:larder`) when an issue needs one that isn't there yet.

## Adding work

1. Open an issue with a clear title, the labels that fit and the milestone of its round.
2. One PR per issue. The PR body says `Closes #<n>`, so the issue closes when the PR is merged.
3. Dependencies go in the issue body ("Depends on #<n>").

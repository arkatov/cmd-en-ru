---
name: github-issues
description: Read GitHub Issues and their status through the GitHub Issues BB plugin.
---

Use `bb github-issues list owner/repo [open|closed|all]` for the first page of issues (up to 30 API records, excluding pull requests).
Use `bb github-issues view owner/repo number` for an issue description and metadata.
Both commands return JSON. This plugin is read-only and uses GitHub CLI authentication on the BB server. For missing authentication run `gh auth login` interactively; never request or print tokens.
The GitHub Issues navigation page supports pagination, status filtering, page-local search and issue details. The optional `repository` plugin setting supplies the initial repository.

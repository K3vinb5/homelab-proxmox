---
name: gitea
description: Gitea server operations on https://gitea.k3vinb5.dev via the `tea` CLI — the replacement for the retired gitea-mcp MCP. Use this whenever a task touches Gitea in any way, including issues, pull requests, code review, releases, repositories, branches, labels, milestones, notifications, wiki pages, tracked times, organizations, webhooks, SSH keys, admin users, or CI/Actions workflow runs, secrets and variables. Also use it for anything the old gitea-mcp did (issue/PR CRUD, file contents, commit status, tags, project boards, packages, cross-repo searches) — most of that still works through `tea`, and the rest goes through `tea api`, which is a full authenticated REST passthrough. Triggers on "open an issue in the gitea repo", "merge that PR", "releases on gitea.k3vinb5.dev", "did CI pass", "check notifications", "add a wiki page".
---

# Gitea (tea)

`tea` is a single Go binary that talks to Gitea's REST API with the stored login.
Everything here is grounded in `tea` v0.16.0 against the self-hosted instance
`https://gitea.k3vinb5.dev`.

## Orientation

- Login: `default` → user `K3vinb5` (admin) on `https://gitea.k3vinb5.dev`.
- Check identity with `tea whoami`. If it complains about a repo and falls back to
  login `default`, that is normal outside a repo checkout.
- Auth token lives in **tea's own config** (`$XDG_CONFIG_HOME/tea/config.yml`,
  here `~/.config/tea/config.yml`). Never read it into output, never copy it into
  a file, a commit, or an issue — `tea` and `tea api` already authenticate.
- Non-interactive sessions: tea's create/edit verbs **prompt** when required
  values are missing, and a prompt with no TTY hangs forever. Always pass the
  options explicitly (run `tea <cmd> <sub> --help` first if unsure), or use
  `tea api` with `-f`/`-d` fields so nothing ever prompts.

### Which repo am I talking to?

tea resolves the repo in this order:

1. `--repo/-r <owner>/<name>` — explicit slug, or a local path.
2. Current directory: the git remote in `$PWD` is inspected. Work from inside the
   checkout when possible; it is the least error-prone.
3. `--remote/-R <name>` — force discovery from a specific git remote (useful in
   upstream/fork setups where `origin` is your fork and `upstream` is the source).
4. `--login/-l <name>` — use a different login than the default.

Views and mutations assume local commits are already pushed.

Flags that every entity command shares: `-r`, `-R`, `-l`, `-p/--page`,
`--lm/--limit`, and `-o/--output`. Exception: `tea actions` and `tea webhooks`
take long-form `--repo` and `--login` (no short `-r`/`-l`).

### Output format

Default output is human text (tables, colored blocks). There is no global
`--json` flag — but most entity commands accept `-o json` (also `simple`,
`table`, `csv`, `tsv`, `yaml`) when you need to parse something, and
`-f/--fields` narrows the columns. `tea api` prints raw JSON.

## Command reference

### Issues

```
tea issues                      # list open issues in the current repo
tea issues 42                   # show issue #42 in detail
tea issues list --state all -k deploy -L bug -a K3vinb5
tea issues close 42 43          # one or more
tea issues reopen 42
tea issues edit 42
```

Filters: `--state all|open|closed`, `-k/--keyword`, `-L/--labels`,
`-m/--milestones`, `-A/--author`, `-a/--assignee`, `-M/--mentions`,
`--owner/--org`, `-F/--from`, `-u/--until`, `-p`, `--lm`.
`-K/--kind issues|pulls|all` lets you apply these advanced filters to PRs.
Fields: `index,state,kind,author,author-id,url,title,body,created,updated,
deadline,assignees,milestone,labels,comments,owner,repo`.

### Comments (issues and PRs)

```
tea comment 42 "deployed, closing"        # shorthand for `tea comments add`
tea comments add 42 -d "text"
tea comments list 42
tea comments edit <comment-id>
tea comments delete <comment-id>
```

### Pull requests

```
tea pr                          # list open PRs
tea pr 7                        # show PR #7
tea pr checkout 7               # local branch for review
tea pr create                   # run `tea pr create --help` for its options; pass them, never let it prompt
tea pr merge 7
tea pr approve 7                # alias: lgtm
tea pr reject 7                 # request changes
tea pr review-comments 7        # alias: rc
tea pr reply 7
tea pr resolve <comment-id>
tea pr unresolve <comment-id>
tea pr close 7
tea pr clean 7                  # delete local+remote feature branch of a closed PR
```

`--fields` for PRs also exposes `mergeable,base,head,diff,patch,ci`, so
`tea pr 7 -f index,state,mergeable,ci` is the quick CI/mergeability check.
`tea pr review` is interactive — do not call it headless.
`--state`, `-p`, `--lm` filter the list.

### Releases

```
tea releases list
tea releases create             # tag/title/notes/assets are this verb's own options — see `tea releases create --help`
tea releases edit v1.2.0
tea releases assets v1.2.0        # manage attached assets
tea releases delete v1.2.0
```

### Milestones, labels, branches

```
tea milestones list | create | close <name> | reopen <name> | delete <name>
tea milestones issues <name>
tea labels list | create | update | delete
tea labels list --org <org> --save          # --exclude-org to hide org labels
tea branches list
tea branches protect main
tea branches unprotect main
tea branches rename old new
```

Field sets: milestones `title,state,items_open,items_closed,items,duedate,
description,created,updated,closed,id`; branches `name,protected,user-can-merge,
user-can-push,protection`.

### Repositories

```
tea repos list --owner K3vinb5 --watched        # --starred for stars
tea repos search tea                            # any repo on the instance
tea repos create
tea repos create-from-template
tea repos fork owner/repo
tea repos migrate
tea repos edit owner/repo
tea repos delete owner/repo
tea clone owner/repo [dir] --depth 1
```

`--type fork|mirror|source` filters `repos list`. `tea clone` works without a
local git install and accepts slugs, host-prefixed slugs, `git@host:owner/repo`
and full URLs.

### Actions (CI)

```
tea actions runs list
tea actions runs show <run-id>
tea actions runs logs <run-id>
tea actions runs dispatch
tea actions runs enable <run-id>
tea actions runs disable <run-id>
tea actions runs delete <run-id>
tea actions workflows list
tea actions secrets list | set | delete
tea actions variables list | set | delete
```

Scope with `--repo <owner>/<name>` and `--login <login>` (long form only).
Note that `tea actions` has no `-r`/`-l` short forms.

### Notifications

```
tea notifications                    # unread+pinned, current repo
tea notifications ls --mine           # across all repos
tea notifications ls --types issue,pull --states unread
tea notifications read <id> | unread <id> | pin <id> | unpin <id>
```

`--types issue,pull,repository,commit`, `--states pinned,unread,read`.

### Wiki

```
tea wiki list
tea wiki view <page>
tea wiki revisions <page>
tea wiki create <page>
tea wiki edit <page>
tea wiki delete <page>
```

Fields: `title,path,url,sha,author,updated,message`.

### Times, organizations, webhooks, SSH keys, admin

```
tea times add <issue> <duration> | delete | reset | list
tea times list --mine --total --from 2026-01-01
tea organizations list | create | delete <org>
tea webhooks list | create | delete | update      # --repo, --org, or --global
tea ssh-keys list | add | delete
tea admin users                                   # admin-only user management
tea open                                          # open the repo in a browser
```

### Logins

```
tea logins list
tea logins default [name]
tea logins status
tea logins add | edit | delete
```

## `tea api` — the escape hatch

`tea api` is a **generic authenticated REST passthrough**. The endpoint is
prefixed with `/api/v1/` unless it already starts with `/api/` or `http(s)://`,
and `{owner}` / `{repo}` placeholders are filled from the current repo context.

```
tea api /repos/{owner}/{repo}/issues
tea api -X POST /repos/{owner}/{repo}/issues -f title="x" -f body="y"
tea api -F closed=false -X PATCH /repos/{owner}/{repo}/issues/42
tea api '/repos/{owner}/{repo}/issues?state=open&labels=bug'
tea api -X DELETE /repos/{owner}/{repo}/issues/42/comments/123
tea api -d @payload.json -X PUT /repos/{owner}/{repo}/contents/README.md
```

Rules that matter: `-f key=value` is a string field, `-F key=value` is typed
(numbers, booleans, `null`; `@file` or `@-` reads a file/stdin; values starting
with `[` or `{` are JSON), and `-d` sends a raw JSON body (cannot mix with
`-f`/`-F`). Any body implies POST unless `-X` says otherwise. Quote endpoints
containing `?` or `&`. `-i` writes status/headers to stderr; `-o -` keeps the
body on stdout, `-o file` saves it.

This means **no token handling is ever required** — omit curl entirely. If you
somehow need a raw HTTP call outside tea, extract the token from
`~/.config/tea/config.yml` at runtime and keep it in a variable; never echo,
log, or write it.

## GAPS vs the retired gitea-mcp

Everything below exists in Gitea's REST API but not as a first-class `tea` verb.
Fill them with local git when the work is filesystem-shaped, otherwise `tea api`.

| Need | Do this |
|---|---|
| file/dir/tree read, create-or-update, delete | `tea clone` + normal git for bulk work; single-file CRUD via `tea api /repos/{owner}/{repo}/contents/<path>` (`PUT` with `content` + `sha`, `DELETE` with `sha`) |
| tag create/list/delete | `git tag`/`git push --tags`, or `tea api /repos/{owner}/{repo}/tags` |
| commit compare/diff, create commit status | `git log`, `git diff`, `git show`; status via `tea api -X POST /repos/{owner}/{repo}/statuses/{sha} -f state=success -f context=build` |
| PR formal reviews (approve/request-changes with body, threads, resolve) | `tea pr approve` / `reject` / `resolve` for the simple cases; full review bodies via `tea api -X POST /repos/{owner}/{repo}/pulls/{n}/reviews` |
| issue dependencies (blocked-by / blocks) | `tea api /repos/{owner}/{repo}/issues/{n}/dependencies` |
| actions rerun / cancel / approve, artifact download | `tea api -X POST /repos/{owner}/{repo}/actions/runs/{id}/rerun`, `.../cancel`, artifacts under `.../artifacts` |
| kanban project boards | `tea api /repos/{owner}/{repo}/projects` |
| package registry | `tea api /packages/{owner}` and `/packages/{owner}/{type}/{name}` |
| cross-repo issue search | `tea api '/repos/issues/search?q=...'` |
| assignee / reviewer candidates | `tea api /repos/{owner}/{repo}/assignees`, `.../collaborators` |
| branch delete | `git push origin --delete <branch>` (tea protects/renames but does not delete) |
| repo transfer / topics / archive | `tea api -X PATCH /repos/{owner}/{repo} -f ...` |

## Extras the old MCP never had

`tea admin users` (admin user CRUD), `tea webhooks` (repo, org and global
webhooks), `tea ssh-keys`, `tea branches protect/unprotect`, `tea repos
migrate/edit/delete`, `tea repos create-from-template`, `tea releases edit`,
`tea pr clean`, `tea wiki`, `tea times`, and `tea logins` management — all
first-class verbs, no API poking needed.

## Practical patterns

- Read before writing: `tea issues 42` / `tea pr 7` beats guessing state from a list.
- Bulk triage: `tea issues list -o json | jq '.[] | select(.labels==[])'`.
- Adding a label set: `tea issues edit 42` interactively is a trap headless —
  use `tea api -X POST /repos/{owner}/{repo}/issues/42/labels -d '{"labels":[1,4]}'`.
- Confirm a merge landed: `tea pr 7 -f index,state,mergeable,updated`.
- Notifications are per-repo by default; `--mine` is required to see everything.
- When a flag is rejected, it is not in this version: check `tea <cmd> <sub> --help`
  rather than guessing a synonym.

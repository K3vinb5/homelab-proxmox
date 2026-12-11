---
name: opencode-plugin-api
description: Use when working on OpenCode plugins, TUI plugins, sidebar content, dialogs, slash commands, routes, tool plugins, or server plugin hooks. Use this when the user wants to extend OpenCode itself, inspect what the published plugin API supports, add sidebar UI, add plugin-owned dialogs, register commands, or determine whether a built-in OpenCode view can be extended.
---

# OpenCode Plugin API

Use this skill when editing or designing OpenCode plugins and you need the real published API surface instead of guessing.

## What this skill covers

- TUI plugins via `@opencode-ai/plugin/tui`
- Server/tool plugins via `@opencode-ai/plugin` and `@opencode-ai/plugin/tool`
- Common UI extension patterns:
  - sidebar content
  - plugin-owned dialogs
  - slash commands
  - routes
- Known limitations of the published plugin API

## First steps

1. Confirm whether the work is a TUI plugin, a server plugin, or both.
2. Read `references/api-reference.md` before making structural changes.
3. Prefer the published type definitions in installed `node_modules` over assumptions.
4. If changing config-time files, remind the user that OpenCode must be restarted.

## Practical rules

### TUI plugin UI work

- Add sidebar UI through `api.slots.register(...)`.
- Use the host slot names exactly as published.
- For dialogs opened with `TuiDialogStack.replace(...)`, return the dialog body content directly.
- Do not wrap `dialog.replace(...)` content in another `api.ui.Dialog` unless you have verified that the host expects nested dialogs.
- Use `api.ui.toast(...)` for lightweight feedback.
- Use `dialog.setSize(...)` only with the published sizes: `medium`, `large`, `xlarge`.
- Treat `xlarge` as the hard maximum for host-managed dialogs. If a user asks for a dialog wider than that, do not promise it through the published API.
- When you need a wider-feeling dialog inside the `xlarge` shell, prefer a custom dialog body with tighter internal padding over unsupported size hacks.
- Keep custom UI work minimal. Reach for `api.ui.DialogSelect` first; build a custom UI only when the built-in primitives cannot express a required interaction or layout.

### Commands

- The currently published TUI API still exposes `api.command?.register(...)` with `slash: { name }`.
- The types mark this API as deprecated in favor of `api.keymap`, but the legacy command API is still a practical way to add slash commands when you need them.
- Guard command registration with `api.command?.` because it is optional.

### Session and event-driven state

- If UI state depends on session history, do not assume the session is fully hydrated on first render.
- Prefer reacting to published SDK/TUI events like `message.updated`, `message.part.updated`, `session.updated`, `session.deleted`, `workspace.ready`, and `worktree.ready`.
- If needed, do a short delayed retry when opening a session to backfill state after hydration.
- For directory-derived data like skills, refresh after `workspace.ready`, `worktree.ready`, and `project.updated`.
- Do not assume those events invalidate OpenCode's internal caches. They are good plugin refresh triggers, not proof that the host rescanned files.

### Tool and server plugins

- Server plugins export `server`, not `tui`.
- Custom tools should use `tool(...)` from `@opencode-ai/plugin/tool` with Zod args.
- Prefer `context.directory` and `context.worktree` over `process.cwd()`.

### Installing or generating files from a TUI plugin

- TUI plugins run in Bun and can use `node:fs`, `node:path`, `node:os`, and `node:child_process` when needed.
- If the plugin writes files that OpenCode itself later discovers, be explicit about whether discovery is plugin-owned or host-owned.
- If the host owns discovery, verify whether there is a published cache invalidation or reload API before promising immediate visibility.
- Prefer all-or-nothing installs for skill-like assets. Partial installs are worse than a clear failure when companion files matter.

## Known limitation to check first

The published TUI plugin API exposes only these host slots:

- `app`
- `app_bottom`
- `home_logo`
- `home_prompt`
- `home_prompt_right`
- `session_prompt`
- `session_prompt_right`
- `home_bottom`
- `home_footer`
- `sidebar_title`
- `sidebar_content`
- `sidebar_footer`

If the user wants to inject content into a built-in OpenCode popup or view and there is no published slot for it, treat that as unsupported unless you verify a documented extension point.

## Supported patterns

### Sidebar content

Register into `sidebar_content` and use `order` to place the plugin relative to built-ins.

### Plugin-owned dialog

Register a command, then open a dialog with `dialog.replace(() => <YourContent />)`.

### Route-based custom view

Use `api.route.register(...)` and `api.route.navigate(...)` when the feature needs a full custom screen rather than a sidebar section or dialog.

### Skill discovery or other app data

Use `api.client` for OpenCode-backed data and `api.state` for current TUI state.

Important constraint:

- `api.client.app.skills({ directory })` returns what the host currently knows about skills.
- The published plugin API does not expose a documented `reloadSkills`, `clearSkillCache`, or equivalent host invalidation method.
- If newly written skill files do not appear immediately, assume the host may be caching discovery results until restart unless you verify otherwise.

## Unsupported or not-published patterns

- Injecting arbitrary sections into built-in dialogs like `/status` without a published slot
- Assuming there is a `status_content` or similar status-view slot
- Assuming all session data is ready at first render
- Assuming skills written to disk will immediately appear in OpenCode's own skill registry without a documented reload hook
- Assuming there is a published plugin API to invalidate the host skill cache

## Reference file

Read `references/api-reference.md` for:

- exact exported types and APIs
- event names that were verified
- tool plugin shape
- shell helper shape
- layout primitives from `@opentui/core`
- implementation notes and examples

## Custom UI edge cases

Custom UI is justified only when the built-in host primitives are materially insufficient.

Use a custom dialog body when one of these is true:

- `api.ui.DialogSelect` cannot express the required layout or interaction
- the user needs a custom arrangement of headings, search field, and result list
- you need less internal padding than the built-in selector provides inside the `xlarge` shell

Principles for custom TUI UI:

1. Preserve host patterns when possible.
2. Prefer the smallest custom surface that solves the problem.
3. Keep keyboard behavior explicit and predictable.
4. Do not exceed published host limits with hacks or assumptions.
5. Fail safe: if custom interaction becomes fragile, fall back to built-in primitives.

Practical guidance:

- `DialogSelect` is the best default when you need search + keyboard navigation quickly.
- `@opentui/solid` exposes `input`, `select`, `scrollbox`, `box`, and keyboard hooks like `useKeyboard` and `usePaste`.
- If you build a custom selector, handle `up`, `down`, `pageup`, `pagedown`, `home`, `end`, `enter`, and `escape` yourself.
- Use `scrollbox.scrollChildIntoView(...)` to keep the selected row visible.
- Use `api.theme.current` tokens rather than hardcoded colors.
- Prefer reclaiming content width with tighter padding and flatter row structure rather than trying to exceed `xlarge`.

Risks of custom UI:

- more code to maintain
- easier to regress keyboard behavior
- easier to diverge from OpenCode look-and-feel
- harder to guarantee accessibility or consistency without host support

## Output expectations

When using this skill:

1. State which published API surface supports the change.
2. If the request is not supported, say that clearly and explain the nearest supported alternative.
3. Prefer the smallest working integration.
4. Include exact file paths or type names when explaining constraints.
5. Call out host-cached behaviors explicitly when the plugin writes files that OpenCode later consumes.

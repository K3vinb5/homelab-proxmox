# OpenCode Plugin API Reference

This reference is based on the published type surfaces installed in:

- `@opencode-ai/plugin` `1.14.48`
- `@opencode-ai/sdk` `1.14.48`

Local package reference used for verification:

- `/Users/CTW03903/.config/opencode/plugins/opencode-skills-sidebar/node_modules/@opencode-ai/plugin/package.json`

## Main packages

### TUI plugin package

- Module: `@opencode-ai/plugin/tui`
- Types file: `node_modules/@opencode-ai/plugin/dist/tui.d.ts`

Use this for:

- sidebar and prompt slot contributions
- TUI dialogs
- route registration
- TUI state access
- event subscriptions

### Server plugin package

- Module: `@opencode-ai/plugin`
- Types file: `node_modules/@opencode-ai/plugin/dist/index.d.ts`

Use this for:

- chat hooks
- tool hooks
- command preprocessing
- shell env injection
- custom auth/provider hooks
- custom workspace adapters

### Tool helper package

- Module: `@opencode-ai/plugin/tool`
- Types file: `node_modules/@opencode-ai/plugin/dist/tool.d.ts`

Use this for:

- custom tools with Zod args
- strongly-shaped execution context

## TUI plugin shape

Published TUI module shape:

```ts
export type TuiPlugin = (
  api: TuiPluginApi,
  options: PluginOptions | undefined,
  meta: TuiPluginMeta,
) => Promise<void>

export type TuiPluginModule = {
  id?: string
  tui: TuiPlugin
  server?: never
}
```

Typical module shape:

```ts
const plugin: TuiPluginModule & { id: string } = {
  id: "my-plugin",
  tui,
}

export default plugin
```

## Server plugin shape

Published server module shape:

```ts
export type Plugin = (input: PluginInput, options?: PluginOptions) => Promise<Hooks>

export type PluginModule = {
  id?: string
  server: Plugin
  tui?: never
}
```

Typical module shape:

```ts
export default {
  id: "my-plugin",
  server: async (input, options) => ({
    // hooks
  }),
}
```

## Important TUI APIs

### `TuiPluginApi`

Key fields verified in `tui.d.ts`:

- `app`
- `command?`
- `keys`
- `keymap`
- `route`
- `ui`
- `tuiConfig`
- `kv`
- `state`
- `theme`
- `client`
- `event`
- `renderer`
- `slots`
- `plugins`
- `lifecycle`

### `api.state`

Useful published members:

```ts
state.path.directory
state.path.worktree
state.vcs?.branch
state.session.count()
state.session.diff(sessionID)
state.session.todo(sessionID)
state.session.messages(sessionID)
state.session.status(sessionID)
state.session.permission(sessionID)
state.session.question(sessionID)
state.part(messageID)
state.lsp()
state.mcp()
```

Notes:

- `state.session.messages(sessionID)` plus `state.part(messageID)` is enough to reconstruct historical tool usage for a session.
- Do not assume this state is fully hydrated on first render.

### `api.client`

This is an `OpencodeClient`. One verified endpoint relevant to plugin work:

```ts
api.client.app.skills({ directory })
```

Verified SDK schema for `/skill`:

```ts
query?: {
  directory?: string
  workspace?: string
}

200: Array<{
  name: string
  description?: string
  location: string
  content: string
}>
```

### `api.slots.register(...)`

Published host slots:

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

Important implication:

- If there is no host slot for a built-in view, plugins cannot assume they can inject into that view.
- No published `status_content`, `status_section`, or similar slot was found.

### `api.route`

Verified route API:

```ts
route.register(routes)
route.navigate(name, params?)
route.current
```

Published `TuiRouteCurrent`:

```ts
{ name: "home" }
| { name: "session"; params: { sessionID: string; prompt?: unknown } }
| { name: string; params?: Record<string, unknown> }
```

Notes:

- This endpoint tells you what the host currently considers available skills.
- No published `reloadSkills`, `clearSkillCache`, or equivalent TUI API was found in the examined surface.
- If a plugin writes a new skill to `~/.agents/skills` or another scanned directory, the plugin can refresh its own UI by re-calling `api.client.app.skills(...)`, but that does not guarantee the host invalidated its underlying skill cache.
- A restart may still be required for OpenCode-managed skill discovery if the host has cached the skill index.

- Use `"params" in currentRoute` or other explicit guards before reading `params`.
- Custom routes are supported as standalone plugin-owned views.
- No published route composition API was found for injecting into an existing built-in route.

### `api.command?`

Verified legacy command API:

```ts
command?.register(() => TuiCommand[])
command?.trigger(value)
command?.show()
```

Published `TuiCommand` fields:

- `title`
- `value`
- `description?`
- `category?`
- `keybind?`
- `suggested?`
- `hidden?`
- `enabled?`
- `slash?: { name: string; aliases?: string[] }`
- `onSelect?: (dialog?: TuiDialogStack) => void | Promise<void>`

Notes:

- Types mark this as deprecated in favor of `api.keymap`, but it is still the practical published API for slash commands in current environments.
- Guard it with `api.command?.`.

### Dialogs

Published dialog primitives:

- `api.ui.Dialog`
- `api.ui.DialogAlert`
- `api.ui.DialogConfirm`
- `api.ui.DialogPrompt`
- `api.ui.DialogSelect`
- `api.ui.dialog`

Verified `TuiDialogStack` methods:

```ts
replace(render, onClose?)
clear()
setSize("medium" | "large" | "xlarge")
```

Important implementation note:

- When using `dialog.replace(...)`, return the intended dialog body content directly unless you have verified a nested `api.ui.Dialog` is required.
- In practice, wrapping replaced content in another `api.ui.Dialog` can produce nested containers and broken placement/background behavior.
- `xlarge` is the largest published dialog size. No larger host-managed size was found.
- If you need more usable width, the supported approach is to use a custom dialog body with tighter padding inside `xlarge`, not to assume an undocumented size exists.

### Theme and layout

Useful theme tokens verified on `TuiThemeCurrent`:

- `text`
- `textMuted`
- `success`
- `warning`
- `error`
- `background`
- `backgroundPanel`
- `backgroundElement`
- `border`
- `borderActive`

Useful OpenTUI layout props verified in `@opentui/core/Renderable.d.ts`:

- `flexGrow`
- `flexShrink`
- `flexDirection`
- `alignItems`
- `justifyContent`
- `margin*`
- `padding`
- `paddingX`
- `paddingY`
- `paddingTop`
- `paddingRight`
- `paddingBottom`
- `paddingLeft`
- `width`
- `height`
- `minWidth`
- `minHeight`
- `maxWidth`
- `maxHeight`
- `overflow`

Useful box styling from `@opentui/core/renderables/Box.d.ts`:

- `backgroundColor`
- `border`
- `borderStyle`
- `borderColor`

OpenTUI primitives confirmed available through installed packages:

- `box`
- `text`
- `scrollbox`
- `input`
- `select`
- `textarea`

Useful custom UI hooks from `@opentui/solid`:

- `useKeyboard`
- `usePaste`
- `useTerminalDimensions`
- `onFocus`
- `onBlur`

## Verified TUI-side events

The TUI event bus is typed against SDK `Event["type"]`. Verified event types relevant to plugin UI and session hydration include:

- `project.updated`
- `workspace.ready`
- `workspace.status`
- `worktree.ready`
- `message.updated`
- `message.part.updated`
- `session.created`
- `session.updated`
- `session.deleted`
- `session.status`
- `tui.session.select`

Useful event patterns:

- Refresh directory-dependent data after `workspace.ready`, `worktree.ready`, or `project.updated`.
- Refresh session-history-derived UI after `message.updated` or `session.updated`.
- Delete per-session caches on `session.deleted`.
- Use short delayed retries when you know hydration can lag behind route changes.

Important limit:

- These are useful plugin refresh triggers, but they do not prove that OpenCode itself rescans or invalidates any internal skill cache.

## TUI data that exists vs UI that is extensible

Available state for status-like UI:

- `state.mcp()`
- `state.lsp()`
- `state.session.status(sessionID)`
- `state.session.todo(sessionID)`
- `state.session.diff(sessionID)`

Important limitation:

- The published plugin API exposes status-like data, but not a dedicated status-view slot.
- A plugin can build its own dialog or route with this data.
- A plugin cannot assume it can inject a new section into the built-in `/status` dialog unless a host slot or documented extension point exists.

## Server plugin hooks

Verified `Hooks` surface in `@opencode-ai/plugin/dist/index.d.ts` includes:

- `event`
- `config`
- `tool`
- `auth`
- `provider`
- `chat.message`
- `chat.params`
- `chat.headers`
- `permission.ask`
- `command.execute.before`
- `tool.execute.before`
- `shell.env`
- `tool.execute.after`
- `experimental.chat.messages.transform`
- `experimental.chat.system.transform`
- `experimental.session.compacting`
- `experimental.compaction.autocontinue`
- `experimental.text.complete`
- `tool.definition`

Practical use cases:

- preprocess slash commands with `command.execute.before`
- mutate tool inputs with `tool.execute.before`
- annotate tool outputs with `tool.execute.after`
- inject shell environment with `shell.env`
- add or override custom tools with `tool`

## Tool plugin API

Verified helper:

```ts
tool({
  description,
  args,
  execute,
})
```

Useful `ToolContext` fields:

- `sessionID`
- `messageID`
- `agent`
- `directory`
- `worktree`
- `abort`
- `metadata(...)`
- `ask(...)`

Guidance:

- Prefer `directory` and `worktree` from `ToolContext` over ambient cwd.
- Use `metadata(...)` to improve the displayed tool title or metadata.
- Use `ask(...)` when the tool needs explicit permission flow.

## Shell helper API

Verified `PluginInput.$` is a Bun shell helper with:

- template-literal execution
- `.cwd(...)`
- `.env(...)`
- `.nothrow()`
- `.throws(...)`
- `.quiet()`
- `.lines()`
- `.text()`
- `.json()`
- `.arrayBuffer()`
- `.blob()`

Use this in server plugins when invoking shell commands.

## Verified SDK UI-adjacent endpoints and limitations

Published TUI-open endpoints found in SDK types:

- `/tui/open-help`
- `/tui/open-sessions`
- `/tui/open-themes`
- `/tui/open-models`

Notably absent from the published SDK/type surface examined:

- `/tui/open-status`
- any `status_content` slot
- any dedicated status-dialog extension point

Interpretation:

- The built-in status UI exists in OpenCode, but the published plugin surface does not expose a dedicated extension point for it.

## Worked patterns

### Sidebar content plugin

Use `api.slots.register({ order, slots: { sidebar_content: ... } })`.

Inside the slot renderer:

- derive data from `props.session_id`
- subscribe to external refresh signals with a signal like `loadVersion()`
- render a Solid component using `api.theme.current` for colors

### Plugin-owned slash command dialog

Use `api.command?.register(() => [{ slash: { name }, onSelect(dialog) { ... } }])`.

Inside `onSelect`:

1. resolve the active session ID
2. optionally refresh data needed for the dialog
3. call `dialog.setSize(...)`
4. call `dialog.replace(() => <YourDialogBody />)`

When the built-in selector is not enough:

5. build a custom body with `box`/`scrollbox`/`input` only if the layout or interaction truly requires it
6. implement explicit keyboard handling for selection and dismissal
7. keep the content area tight to reclaim width inside `xlarge`

### Skill-install or file-generation plugin

For plugins that install or generate skills/files on disk:

1. treat the install as all-or-nothing when companion files matter
2. verify the full payload before writing into the final destination
3. if using remote GitHub content, prefer a strategy that can fetch the complete directory tree reliably
4. do not silently degrade to partial installs unless the user explicitly accepts that tradeoff
5. after writing files, refresh plugin-owned UI state explicitly
6. if OpenCode-owned discovery still does not update, explain that the host may require restart because no published skill-cache invalidation API was found

### Session-history-derived loaded state

To reconstruct per-session historical state:

1. iterate `api.state.session.messages(sessionID)`
2. iterate `api.state.part(message.id)` for each message
3. inspect `Part` entries for the tool call you care about
4. cache per session if useful
5. refresh from `message.updated`, `session.updated`, and `message.part.updated`

## Cautions

- Do not assume plugin config is hot-reloaded; restart OpenCode after changing plugin code or config.
- Do not assume a built-in UI is extensible unless there is a published slot or route hook.
- Treat `api.command` as optional.
- Treat `route.current.params` as potentially absent unless guarded.
- When styling dialog content, use host-managed dialog containers correctly to avoid nested-dialog layout issues.
- Treat OpenCode-managed skill discovery as potentially cached until proven otherwise.
- If you discover an internal cache clearer in non-published code, do not present it as stable plugin API unless the user accepts the maintenance risk.

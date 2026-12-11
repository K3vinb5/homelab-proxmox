# Agent-Dev Tooling and Skills Design

This is the reviewed implementation specification for bringing `agent-dev`'s manually installed developer tools, skills, and ArtCraft automation into the rebuild path. It records current state, ownership, artifact pins, secret delivery, and acceptance checks before implementation.

## Current state and defects

- The guest has nine active custom OpenCode agent definitions and global `AGENTS.md`, already managed by Ansible.
- `gh 2.100.0`, `tea 0.16.0`, and `uv 0.13.9` were installed manually into `/usr/local/bin`. `bun` is absent. These currently have no Git ownership.
- Eight ArtCraft desktop applications were installed manually from official GitHub `.deb` releases. MailCraft is missing.
- The desktop has selected skills in `~/.agents/skills` and a custom ArtCraft MCP source; only the skills are being ported here.
- `t3code.service` contains `NoNewPrivileges=true`, and the live service reports `NoNewPrivileges=yes`. This is the root cause of shells launched through T3/OpenCode reporting `NoNewPrivs: 1`: the sandbox property is inherited even without privilege inheritance. It contradicts the intended autonomous development sandbox, where `agent` already has passwordless sudo.

## Scope

Include:

1. Nine selected skills: `frontend-design`, `web-design-guidelines`, `qt-ui-design`, `flutter-ui-design`, `gitea`, `opencode-plugin-api`, `repo-dependency-management`, `skill-creator`, and `image-manipulation-image-magick`. The four frontend skills replace the oversized `design-taste-frontend` taste skill; each is pinned to an upstream commit and content-tree hash below. The OpenProject skill and its Go-built CLI are intentionally out of scope.
2. General user tools matching current versions where installed: `gh 2.100.0`, `tea 0.16.0`, `uv 0.13.9`, `bun 1.3.8`, and Bitwarden CLI `bw 2026.11.2`. Go and OpenProject CLI are not included.
3. All nine ArtCraft `.deb` packages, including MailCraft, with every artifact pinned and checksum verified.
4. No MCP configuration in this change. MCP porting is deferred until the exact server list is separately discussed and approved.
5. Existing `gh` and `tea` authentication migrated into the single SOPS JSON and restored without printing credentials.
6. Removal of `NoNewPrivileges=true` from the managed T3 unit, with a regression check on descendant shell status.

Exclude:

- Backup files, desktop-only state, old `tools.yaml`, disabled Horizon/Spaceship MCPs, and the obsolete ImageMagick duplicate skill.
- Any MCP server or MCP configuration, including the desktop ArtCraft server.
- The superseded `design-taste-frontend` taste skill, plus `dart-flutter-tools`, `flutter-desktop-automation`, `obscura`, `asus-router`, `disk-space-audit`, and `imagemagick-conversion`.
- Dynamic release discovery or silent upgrades. Every deployment resolves committed versions and SHA256 values.

## Ownership and layout

| Content | Repository path | Guest destination |
|---|---|---|
| Nine skill trees | `ansible/files/skills/<name>/` | `/etc/opencode/skills/<name>/` |
| OpenCode system config | `ansible/files/opencode.json` | `/etc/opencode/opencode.json` |
| T3 service | `ansible/files/t3code.service` | `/etc/systemd/system/t3code.service` |
| Shared install/verify tasks | `ansible/tasks/` | Invoked by `agent-dev.yml` and `verify.yml` |
| Package/artifact pins | `ansible/vars/` | Controller-only data |

The skills directory is exclusively Ansible-managed: exact-set verification removes unmanaged files, including hidden backups. ArtCraft artifact directories and their downloaded package files are also exact-set managed.

## Artifact pins

All downloaded artifacts use a committed URL and checksum. Existing exact packages are recognized through `dpkg-query`; mismatched package versions stop instead of being silently downgraded.

### ArtCraft release packages

| App | Version | Release archive | SHA256 |
|---|---:|---|---|
| WordCraft | 0.21.0 | `wordcraft-0.21.0-linux-x86_64.deb` | `139cc656e75fb1a4c945dece297877d0c24c09138f58e58a0431965ff4b7b356` |
| GridCraft | 0.20.0 | `gridcraft-0.20.0-linux-x86_64.deb` | `d1ef4643993a770c53bb9b884550dd991c79ba7e8f41174750b8769c6c062958` |
| FilmCraft | 0.21.1 | `filmcraft-0.21.1-linux-x86_64.deb` | `3644393db48d52ce300378ccbae477dd05d0c939b7503cd63b2c588aba8cba81` |
| PhotoCraft | 0.24.4 | `photocraft-0.24.4-linux-x86_64.deb` | `9931619ee6a8a76c42841610ec7c2c97ee9f681d91cd4e4fe07b79746fd40b57` |
| FigCraft | 0.20.0 | `figcraft-0.20.0-linux-x86_64.deb` | `f828022e813801f990fc06b57f1392bb4cb12b0aeb11ba9a009c2be885701a98` |
| DeckCraft | 0.20.0 | `deckcraft-0.20.0-linux-x86_64.deb` | `523211d540a89bf9e9750ed08dfe5b00a35a7c33e8b0fba3175d542601be58b7` |
| VectorCraft | 0.25.3 | `vectorcraft-0.25.3-linux-x86_64.deb` | `5f6833ad9c996fb77666905ea4dc7ac757a5915ad7a0992646601720d63e4ec4` |
| AniCraft | 0.3.0 | `anicraft-0.3.0-linux-x86_64.deb` | `764c5950435a77f84322456edebbba76dd93e274bfce1e05e90a9ce247a28d08` |
| MailCraft | 0.17.1 | `mailcraft-0.17.1-linux-x86_64.deb` | `d1255ce0ae4a9ef4e0223ff844981cedb8ef0b6dcc49a49ac55c547045fe6ad2` |

The eight ArtCraft apps are released under GitHub `storytold/<product>`; MailCraft is released under GitHub `UCSLabs/mailcraft`. Exact URLs and checksums are pinned in `ansible/vars/craft.yml`. Install as `/opt/artcraft/<product>/<archive>`, create `/usr/local/bin/<product>` and `/usr/local/bin/<product>-cli` symlinks, then install the `.deb` with `dpkg -i` and require `apt-get -f install` to produce no dependency fixups.

### Controller-visible tools and build dependencies

| Component | Pin | SHA256 / source integrity |
|---|---|---|
| GitHub CLI | 2.100.0 Linux amd64 tarball | `e4d4bb4498e8d007abe545b6568926793ace1b6447da598294a610018cb164be` |
| Gitea `tea` | 0.16.0 Linux amd64 binary | `9c142c8a0b31485eea2387031c1c404f12b7141075eb4ffbd7ced49441590636` |
| uv | 0.13.9 x86_64 Linux tarball | `a7fbaff2b9a271d85c1bdb540941090fd1ce011797b4abeb48e4dcd39c2471d5` |
| Bun | `bun-v1.3.8` Linux x64 zip | `0322b17f0722da76a64298aad498225aedcbf6df1008a1dee45e16ecb226a3f1` |

Go and `op` are not built or installed in this change.

Skill runtime packages are added for the selected skills: ImageMagick, Python YAML, curl, jq, git, bash, and unzip. The four frontend skills are instruction-only and add no extra runtime dependency in this slice. The ArtCraft decision seam has a local fixture test at `ansible/tests/craft-package-fixtures.yml`. Debian's ImageMagick command may be `magick`, `convert`, or `identify`; verification records the available command set and the skill remains compatible with both ImageMagick 6 and 7.

### Frontend skill source pins

The frontend skills are copied byte-for-byte from pinned upstream commits. The tree
hash is the SHA256 over the newline-joined lines `<file-sha256>  <relative-path>`,
ordered by bytewise relative path over every file in the skill folder (paths relative
to the skill root, no trailing newline), so any checkout can recompute the same value.

| Skill | Upstream | Commit | Tree SHA256 |
|---|---|---|---|
| `frontend-design` | `anthropics/skills` `skills/frontend-design` | `c82f95bc9d46711013adb11f692bcd915f559ce0` | `c98363a1f73622104c8b21816feaa3c6bc8b3c3c24b6ea373cbefe81573b97ed` |
| `web-design-guidelines` | `vercel-labs/agent-skills` `skills/web-design-guidelines` | `18e8440f8e9eebe072fe1617bf19af957e942a97` | `e5f7d837433afbeb67c002d10f50205cce910f1b6cccb7ddcd1cab2a5717b7e2` |
| `qt-ui-design` | `TheQtCompanyRnD/agent-skills` `skills/qt-ui-design` | `6b14b705c2cda548cf7d40d0473320ffea5bb642` | `fa17d784f19a9b868154d2ce6b7f267beeaf7c676d054dd2714546be66ebedf0` |
| `flutter-ui-design` | `thienqo/flutter-skills` `skills/flutter-ui-design` | `a696db8a7768d37c47a3f7d63d8dbf083ddc8b47` | `522a5c7e58a0c9e63ed0414fba32aaef3514384635c8ca5003b3007f06edea29` |

## Authentication and secrets

- The single encrypted source remains `secrets/secrets.json`.
- Existing guest `gh hosts.yml` and `tea config.yml` are encoded as base64 values in that JSON. Ansible restores them to `~/.config/gh/hosts.yml` and `~/.config/tea/config.yml`, mode `0600`, with `no_log`.
- OpenProject credentials are not imported or deployed.
- Only SSH public keys, URLs, usernames, and non-secret configuration may enter Git or normal logs.

## Acceptance checks

Before deployment:

- Artifact download-and-checksum verification.
- Ansible syntax and lint; YAML/JSON validation.
- Skill source comparison and nine valid frontmatters.
- Terraform remains unchanged and expects no infrastructure drift.

After deployment:

1. First Ansible run converges with no failed/unreachable tasks.
2. Second run reports `changed=0`, no reboot, and no package repairs.
3. Nine installed skills match source exactly, including recursive exact-set cleanup.
4. `gh --version`, `tea --version`, `uv --version`, and `bun --version` match their pins.
5. All nine ArtCraft packages report their pinned versions and their `-cli --help` commands execute.
6. `gh auth status` and `tea whoami` succeed using restored credentials without exposing tokens.
8. A T3-launched shell reports `NoNewPrivs: 0` and can execute `sudo -n true`.
9. No VM reboot or data deletion; at most an OpenCode/T3 restart required to load configuration.

## Known gaps

- No MCP server is ported in this change; exact MCP choices remain a separate design decision.
- Optional `skill-creator` evaluation loops require the external `claude` CLI; it is not added as an unapproved dependency.
- Terraform state remains local and unbacked up, and the historical first-boot stall remains unexplained.
- Future upgrade work must update pins and checksums in Git; it must not install floating `latest` releases during deployment.

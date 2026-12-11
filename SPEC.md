# Proxmox Infrastructure Specification

Status: this file specifies the **intended target**, and the target is currently deployed.
On 2026-12-09 a user-approved guided first run created the three resources, the first
boot reached cloud-init and SSH unattended (no reset), Ansible converged and was
idempotent on the second run, core and GUI verification passed with a real screenshot, a
bounded provider request returned `PROVIDER_OK`, and the final plan is `No changes` with
`protection = true` (evidence 38–44).

Before that run the stack had been verified (evidence 22–34), replaced once under guard,
and fully torn down at the user's request (35–36). The 2026-12-09 run rebuilt it from
that empty state. The 2026-11-26 first-boot stall is historical: it did not recur on
2026-12-09, but it was never root-caused, so a fresh boot can still fail and must be
diagnosed rather than retried blindly.

History: a NixOS route was abandoned before deployment after intermittent desktop
read/hash failures (evidence 12–19). No NixOS image or runtime was delivered. That route
is not the current design and imposes no runtime dependency.

Executed evidence is in `STATUS.md`; the ordered rebuild procedure is in `README.md`; the
design rationale is in `docs/agent-dev-design.md`.

Terraform configuration lives in `terraform/`. Run every command from the repository root
through `tools/terraform`, which injects the SOPS-managed provider environment.

## Target versus current implementation

| Area | Intended target | Current implementation |
| --- | --- | --- |
| Deployed resources | Pinned Debian image, API-only seed ISO, one protected VM, declared in `terraform/` | **All three deployed**: VM 100, seed ISO, image; state serial 27; plan exit 0 `No changes`; `protection = true` (38–39, 44) |
| Guest OS | Debian 13 genericcloud plus Ansible-managed configuration, standard kernel | Running standard kernel `6.12.118+deb13-amd64` only (40–42) |
| Bootstrap | One NoCloud CIDATA ISO on `ide3`; no `initialization {}`, snippets or provider SSH | Seed consumed on the 2026-12-09 boot: cloud-init `done`, schema valid, `ide3` only (40); first boot needed no reset |
| Post-boot configuration | Ansible owns packages, files, users and services | Converged `ok=54 changed=33 failed=0` then `ok=46 changed=0 failed=0` (40–41) |
| Default tools | XFCE on X11, LightDM autologin, OpenCode 2.4.1, T3 0.1.12 on loopback, T3 Connect via a pinned relay | Running and verified: OpenCode `2.4.1`, T3 `0.1.12`, screenshot, input, provider request (42–43); Connect link approved, tunnel reachable, `cloudflared` `2026.10.4` managed and spawned by `t3code.service` (47, 50–52) |
| SSH | Key-only `agent`, no root login | Enforced by sshd drop-in and asserted by `verify.yml` on the live guest (42) |
| Secrets | One SOPS ciphertext, controller-only decryption, one delivered key | Verified; secret scans 0 hits (44) |
| Terraform backend | Local backend for now; remote backend/locking deferred | Local Git-ignored state with the three resources; state backup still required |
| Zero-touch rebuild | First boot reaches cloud-init/SSH without manual intervention | **Met on 2026-12-09**: no reset, no manual step (40). The earlier 2026-11-26 stall remains unexplained (30–31) |
| Any other VM | Distribution choice deferred | None |

## Ownership split

| Layer | Owns | Does not own |
| --- | --- | --- |
| Terraform | VM hardware, disk, NIC, `ide3` CD-ROM, pinned image download, seed upload, deletion protection | Guest packages, users, services, secrets |
| Cloud-init seed | One-time `agent` user, sudo, SSH key, `python3`, `qemu-guest-agent`, static network | Any post-boot convergence |
| Ansible | Packages, configuration files, users, enabled/running services, desktop, tools, delivered credential | Proxmox infrastructure, Terraform state |
| SOPS + age | Secret encryption at rest and controller-side decryption | Guest-wide secret distribution |

Ansible runs on the desktop in a project-locked `uv` environment. The guest needs only
Python and SSH; neither Ansible nor SOPS is installed on the VM or Proxmox.

## Image and bootstrap

- Image: `debian-13-genericcloud-amd64-20261123-2671.qcow2`, pinned URL and SHA512,
  downloaded by `proxmox_download_file` with provider checksum verification
  (`verify = true`, `overwrite = false`).
- Seed: `tools/make-cloud-init-seed.py` renders `cloud-init/user-data` with the public key
  from `inventory/agent-dev.pub`, builds an ISO with project-local `pycdlib`, volume ID
  `CIDATA`, and verifies volume ID, Joliet/Rock Ridge names and file contents by
  reopening it. The uploaded seed was consumed on the live guest's boot: cloud-init
  status `done`, schema valid (evidence 22, 40). The built artifact is regenerated with
  `uv run --project ansible --locked --no-sync python tools/make-cloud-init-seed.py`;
  the current seed is the uploaded
  `local:iso/agent-dev-seed-de86dae0cd4089a3.iso` (evidence 39).
- Attachment: `proxmox_virtual_environment_file` uploads the ISO over the API; the VM
  attaches it as `ide3`. There is no `initialization {}` block, no Proxmox snippets
  datastore and no provider SSH connection. A pre-existing legacy `ide2` cloud-init drive
  is retained but unused under the D13 ignore exception; a fresh VM has only `ide3`.
- Bootstrap contents: `agent` user with passwordless sudo, key-only SSH, `python3`,
  `sudo`, `qemu-guest-agent`, and a MAC-matched static `192.168.1.211/24` configuration.
- Readiness: provider `wait_for_ip` is disabled (`disabled = true`; CIDRs cannot be set
  with it). `tools/provision-agent-dev.sh` waits for SSH, runs `cloud-init status --wait`
  and `cloud-init schema`, asserts `qemu-guest-agent`, then invokes Ansible. One apply,
  then readiness — not two provider phases. Used successfully in evidence 22, 32 and on
  the live guest in evidence 40.
- `replace_triggered_by` ties whole-VM replacement to a changed image download, so an
  image swap cannot become a silent in-place disk replacement. The seed is not a
  replacement trigger because Ansible owns post-boot state.

## Rebuild results (evidence 30–34)

A guarded from-scratch replacement was executed once:

- **Three applies.** Unprotect (`100678d`) planned and applied `0/1/0`; the reviewed
  replacement (`c648fd1`) used the exact `-replace=proxmox_virtual_environment_vm.agent_dev`
  and planned/applied `1/0/1`, replacing only VM 100 while image and seed stayed no-ops;
  reprotect (`a82f626`) applied `0/1/0`. The final plan was exit 0, protection was `true`,
  and a non-executing `plan -destroy` was rejected by `prevent_destroy`.
- **Fresh VM shape.** Only `ide3` was present (`ide2` absent), confirming the D13
  exception is inert on a fresh rebuild.
- **First boot did not self-heal.** SSH/cloud-init/guest-agent never came up within 900 s
  even though the kernel answered ICMP. One hard API reset was issued; boot 0 then came up
  healthy. The host was idle with no storage fault, and no deterministic configuration
  error was proven (31, 33).
- **Post-reset acceptance.** Readiness passed; first Ansible `ok=54 changed=33 failed=0`
  with one expected kernel reboot; second `ok=46 changed=0 failed=0`. `verify.yml`
  `ok=19 changed=0 failed=0`; `verify-gui.yml` `ok=31 changed=3 failed=0` with a real
  1280x800 screenshot; bounded provider request returned exact `PROVIDER_OK`; final plan
  exit 0; protection `true` (32).
- **Later cold boots.** 3/3 passed, SSH ~12.2–12.4 s and cloud-init ~12.7–12.8 s, each
  with a new `boot_id` and zero failed units (34).
- **Conclusion.** Functional rebuild is demonstrated. The rebuilt guest's first boot
  needed a reset, which is why the 2026-11-26 stall stays an unexplained caveat even
  though the 2026-12-09 first boot was unattended (evidence 40).

## Approved full teardown and redeploy (evidence 35–36, 38–44)

After that verification the user approved deleting the whole stack. This was a deliberate
clean slate, not a failure:

- **Three guarded applies**, each from a saved and inspected plan, with the same guard
  pattern as a replacement: `8e1745d` unprotect (`0/1/0`), `6baec71` allow destroy
  (`0/0/3`), `b260dda` restore both guards in code only, **not applied**.
- **Exactly three destroys**: VM 100 with its disk, the NoCloud seed ISO and the cached
  Debian image. No host, storage, network, authentication, secrets or tool change.
- **Empty state proven**: `state list` returned nothing, `serial=23`, `resources=[]`; a
  read-only API check showed no VM 100, no `iso`/`import` volumes on `local` and no guest
  disks on `local-lvm`. Host storage configuration was unchanged.
- **Final plan at teardown**: exit 2 with exactly `3 to add, 0 to change, 0 to destroy`.
- **Final code**: file-identical to `d447e3d`; secret scan 0 matches.
- **Redeploy on 2026-12-09** (evidence 38–44): the approved saved plan applied exactly
  `3 added, 0 changed, 0 destroyed`; the first boot reached SSH and cloud-init unattended;
  Ansible was `ok=54 changed=33 failed=0` then `ok=46 changed=0 failed=0` with an
  unchanged boot ID; core verify `ok=19 changed=0`, GUI verify `ok=31 changed=2`; a
  bounded provider request returned `PROVIDER_OK`; the final plan is exit 0 `No changes`
  with `protection = true`. The current state is deployed, so acceptance below describes
  live behaviour as well as recorded history.

## Controller toolchain

- `ansible/uv.lock`: `ansible-core` `2.21.6`, `pycdlib` `1.22.0`; dev pins include
  `ansible-lint` `26.11.1`, `yamllint` `1.38.0`, `shellcheck-py` `0.11.0.1`.
- User-installed `PATH` applications: Terraform `1.17.2` (provider `bpg/proxmox`
  `0.123.1`), uv `0.13.9`, SOPS `3.13.3`.
- Python and Ansible dependencies are managed only by `uv sync --project ansible
  --locked` into the standard `ansible/.venv`. Wrappers run `uv run --project ansible
  --locked --no-sync`, so a missing environment fails with a sync hint instead of
  downloading. No repo-local tool tree, downloader, bootstrap script or Ansible
  collection install exists.
- Decryption stays on the desktop: `tools/with-secrets.sh` requires `sops` on `PATH`
  and passes the `sops exec-env` environment to Terraform and Ansible. The playbook
  reads only `NEURALWATT_API_KEY` with the built-in `env` lookup.

## Guest baseline

1. Debian 13 (trixie) from the pinned image; package archive pinned to
   snapshot.debian.org timestamp `20261124T000000Z` through a deb822 sources template.
2. **Standard Debian kernel only.** The cloud kernel ships no DRM/KMS driver for the QEMU
   stdvga device, so logind reports the seat non-graphical and no X server starts. Ansible
   installs `linux-image-amd64`, preflights VirtIO/bochs/initramfs, then removes the cloud
   kernel packages. No custom GRUB config is used; with one kernel left GRUB selects it.
3. UEFI (`bios = ovmf`, `machine = q35`), Secure Boot keys not pre-enrolled.
4. Static `192.168.1.211/24` on `vmbr0`, gateway `192.168.1.1`, DNS `1.1.1.1`, MAC
   `02:ad:de:00:00:64`.
5. Non-root `agent` user with sudo and the committed SSH public key. OpenSSH is key-only:
   `PasswordAuthentication no`, `KbdInteractiveAuthentication no`, `PermitRootLogin no`,
   managed in `/etc/ssh/sshd_config.d/00-agent.conf`.
6. QEMU guest agent enabled.
7. XFCE on X11 with LightDM autologin of `agent`, `xdotool`, `maim`, `xclip`,
   `firefox-esr`; no KDE, VNC or RDP. Autologin and no `light-locker` are intentional for a
   disposable unattended agent sandbox.
8. OpenCode `2.4.1` and T3 `0.1.12` installed from pinned artifacts with hash checks,
   plus the T3 Connect relay `cloudflared` `2026.10.4` pinned by URL and SHA256.
9. Deletion protection from Proxmox and Terraform.

Resources: 8 vCPU, 12 GiB RAM, 200 GiB thin disk on `local-lvm`.

T3 runs as `t3code.service` under `agent`, `T3CODE_HOME=/home/agent/.t3`, bound to
`--host 127.0.0.1 --port 3773`, with `OPENCODE_CONFIG=/etc/opencode/opencode.json` and a
managed `/etc/t3code/policy.json`. OpenCode's config selects provider `neuralwatt`, model
`mimo-v2.6-pro`, and reads its key through `{file:/home/agent/.config/opencode/neuralwatt.key}`.
The user configuration also includes the global `~/.config/opencode/AGENTS.md` and exactly
nine custom agent definitions (`ask`, `build`, `explore`, `general`, `plan`, `reviewer`,
`summary`, `title`, `worker`). Ansible exclusively manages the `agents/` directory,
including hidden-entry cleanup, and verification compares every managed file's SHA256 and
mode. A real `--agent ask` provider request must return `AGENT_CONFIG_OK` (evidence 58).

T3 Connect is enabled through the same managed policy (`limits.connect: true` and
`clients: ["desktop", "local-browser", "remote"]`). The relay is the pinned Cloudflare
`cloudflared` `2026.10.4`
(`sha256 ae5e8add7884b0531d66bbca4570d1de491ff6da51e4ebe7eb160cdf241d9e42`) installed by
Ansible at `/home/agent/.t3/tools/cloudflared/2026.10.4/linux-x64/cloudflared`; the
existing `t3code.service` spawns it with `--no-autoupdate`, so there is no second
service, no `t3 up`/`t3 service install`, and no relay binary on `PATH`. Enrollment is an
explicit one-time operator step per fresh disk: `t3 connect link --headless`, approval of
the printed URL/code with the user's Google-backed T3 account, then
`sudo -n systemctl restart t3code` for startup reconciliation. Ordinary reboots keep
`/home/agent/.t3/userdata` and reconnect; a rebuilt disk deliberately needs a fresh
enrollment because no Connect identity is backed up. SSH over the LAN is unchanged and
remains the Ansible and recovery path; no router forwarding is required.

## Secrets

One tracked SOPS ciphertext and one shared age identity:

- `secrets/secrets.json`: flat JSON with `PROXMOX_VE_ENDPOINT`,
  `PROXMOX_VE_API_TOKEN`, `PROXMOX_VE_INSECURE`, `NEURALWATT_API_KEY`.
- `secrets/private/age-key.txt`: the single private age identity, mode 0600, Git-ignored.
- `.sops.yaml`: one public age recipient.

Editing (SOPS is a user-installed `PATH` application):

```sh
SOPS_AGE_KEY_FILE=secrets/private/age-key.txt sops edit secrets/secrets.json
```

Decryption happens only on the controller. `tools/with-secrets.sh` runs Terraform and
Ansible with the decrypted values in the process environment. Terraform receives the
Proxmox variables; the playbook uses the built-in `env` lookup for exactly one value,
`NEURALWATT_API_KEY`, and copies it over SSH to
`/home/agent/.config/opencode/neuralwatt.key` (owner `agent`, mode 0600, no trailing
newline, `no_log`). No Ansible SOPS collection, repo-local SOPS binary or controller
tool tree is involved. The age key, full JSON and Proxmox credentials never reach the
guest. Terraform sensitive values would still be plaintext in local state, so provider
credentials stay in the process environment.

`secrets/private/` also holds the active SSH private key `agent-dev_ed25519` (mode 0600);
its public key is committed in `inventory/agent-dev.pub`. The deprecated
`secrets/private/legacy/` directory was deleted after verification. The user backs up
`secrets/private/` separately; it is the only recovery root and is not in Git.

## Decisions

### D1 — Only `agent-dev` is specified

`agent-dev` (VMID 100) is the only VM with an OS and configuration decision. Every other
VM's distribution is deferred and must not be assumed by automation.

### D2 — Ownership split: Terraform for Proxmox, cloud-init for bootstrap, Ansible for the guest

Terraform owns Proxmox resources. The NoCloud seed owns only first-boot bootstrap. Ansible
owns packages, configuration files, users and enabled/running services after bootstrap.
Provider-driven initialization and provider SSH are deliberately not used.

### D3 — Debian 13 is the target guest OS

Debian 13 genericcloud plus Ansible is the selected route. The earlier NixOS design was
abandoned before deployment after intermittent desktop read/hash failures (evidence
12–19); no NixOS image or runtime was delivered, and Nix is not required by this design.
Other VM distributions remain deferred.

### D4 — Deletion guards remain until an approved replacement plan

Proxmox `protection` (default true) and Terraform `lifecycle { prevent_destroy = true }`
stay in place. Removing or weakening either is an explicit-review operation tied to a
specific replacement plan. `tools/deploy-agent-dev.sh` refuses plans containing deletes or
replacements; a destructive replacement requires a separate reviewed workflow. This was
exercised once (evidence 30): guards were lowered only in dedicated commits, the exact
`-replace` plan replaced only VM 100, and both guards were restored immediately. The final
plan was exit 0, protection was `true`, and a `plan -destroy` was rejected.

### D5 — Secrets: SOPS + age, one shared identity, one encrypted file

Encrypted credentials are committed as SOPS ciphertext. One age identity decrypts
everything, and there is exactly one payload, `secrets/secrets.json`, flat JSON so
controller-side consumers need no format conversion. Only public recipient metadata and
ciphertext are committed. Private material lives in Git-ignored `secrets/private/` and must
be backed up offline.

Accepted tradeoff: whoever holds the identity and the ciphertext can decrypt every
secret, including the Proxmox API token. No per-consumer compartmentalisation remains.
The guest receives only the one runtime credential it needs (D8), never the age key or the
full JSON.

### D6 — Terraform backend stays local for now

Local state and local backend remain. Remote state, external locking and state migration
are deferred and require their own reviewed change.

### D7 — No hardening pass in this change

`required_version`, provider constraints, provider privileges/TLS settings, CI and
scanners stay untouched. `PROXMOX_VE_INSECURE=true` and the broad token role remain
documented exceptions with their own follow-ups. The one `ignore_changes` carried is the
separate, source-commented exception in D13.

### D8 — T3 Code server and OpenCode V2 are required default tools

The guest installs T3 Code server and OpenCode V2 by default with non-secret
configuration in Git. T3 uses its OpenCode driver, so OpenCode owns provider
configuration and reads the delivered credential file. Runtime provider authentication is
verified: a real request returns exact `PROVIDER_OK` (evidence 26).

T3 Connect is part of that default: the managed policy allows `remote` clients and
`connect`, and Ansible installs the pinned `cloudflared` `2026.10.4` relay that
`t3code.service` spawns. The relay is deliberately not a second service or a `PATH`
binary — T3 owns its lifecycle and resolves it at its own managed path. Enrollment stays
an explicit, human-approved OAuth step (one per fresh disk) rather than something Ansible
performs, because it is an account identity, not configuration. A real second-client UI
session through Connect has not yet been exercised by the agent (evidence 47, 50–52).

### D9 — Graphical agent sandbox is a hard requirement (XFCE on X11)

`agent-dev` must let the agent build applications and drive/test GUIs over SSH:
launch apps, synthesize input and capture screenshots. This is mandatory runtime
acceptance, not an optional extra.

Selected: a standard lightweight XFCE desktop on X11 with LightDM autologin of `agent`,
plus `xdotool`, `maim`, `xclip` and `firefox-esr`. No KDE/Plasma, VNC or RDP. Any
remote-access path must remain loopback-only or SSH-tunnelled. This is verified: real
1280x800 screenshots show the desktop and typed proof text, and the window disappears
after synthesized `exit` (evidence 28–29).

### D10 — Standard kernel only, no cloud kernel

The Debian cloud kernel has no DRM/KMS driver for the QEMU stdvga device, so the seat is
never graphical and XFCE cannot start. The guest runs the standard Debian kernel only;
Ansible preflights the replacement kernel, installs `linux-image-amd64`, and removes the
cloud kernel packages. No `GRUB_DEFAULT`/`GRUB_TOP_LEVEL` pinning is used. Running
`6.12.118+deb13-amd64`, single kernel, verified with bochs/dev-dri/Xorg/XFCE active
(evidence 28).

### D11 — Autologin and no screen locker are intentional

`agent-dev` is a disposable unattended sandbox. LightDM autologins `agent`, and the
per-user XDG autostart mask `~/.config/autostart/light-locker.desktop` (`Hidden=true`)
prevents idle screen locking. This is a deliberate tradeoff for automation, not an
oversight. No 10-minute idle soak was run; the behaviour is proven by configuration,
process state and a fresh session, not by a long idle test (evidence 29).

### D12 — No root SSH

`/etc/ssh/sshd_config.d/00-agent.conf` sets `PasswordAuthentication no`,
`KbdInteractiveAuthentication no` and `PermitRootLogin no`. Effective `sshd -T` confirms
all three, a root probe is denied, and only the `agent` key works (evidence 25).

### D13 — Legacy cloud-init drive: explicit temporary ignore exception

`bpg/proxmox` `0.123.1` re-imports the pre-existing legacy `ide2` cloud-init drive on read
and has no path to delete it when no `initialization` block is present.
`terraform/main.tf` therefore keeps `ignore_changes = [description, initialization]` with
an in-source citation of the provider code and a removal note. The `ide3` seed stays
authoritative; the legacy drive is retained but unused; a fresh rebuild has only `ide3`,
where the exception is inert. This was confirmed on the executed rebuild, which had `ide3`
only and no `ide2` (evidence 30). This is an explicit temporary exception, not a silent
suppression (evidence 24).

### D14 — Controller applications are user-installed; Python stays uv-locked

Terraform, uv and SOPS are ordinary user-installed `PATH` applications. The repository
contains no bootstrap/downloader, no repo-local controller tool tree and no Ansible
collection dependency. Python and Ansible dependencies remain pinned in
`ansible/uv.lock` and are synced explicitly with `uv sync --project ansible --locked`;
wrappers use `--no-sync`, so a missing environment fails instead of downloading. SOPS
decrypts only into the desktop process environment, which gives Ansible the same
controller-side trust with fewer moving parts. Guest OpenCode/T3 downloads stay pinned in
Ansible and unchanged.

### D15 — Agent tooling, skills, and ArtCraft packages are pinned and code-managed

The agent guest gains nine OpenCode skills (`frontend-design`,
`web-design-guidelines`, `qt-ui-design`, `flutter-ui-design`, `gitea`,
`opencode-plugin-api`, `repo-dependency-management`, `skill-creator`, and
`image-manipulation-image-magick`) under `/etc/opencode/skills`, with exact-set
cleanup. The four frontend skills replace the oversized `design-taste-frontend`
taste skill and are pinned to upstream commits/content-tree hashes in
`docs/agent-dev-tooling-design.md`. The shared tools are pinned upstream
release artifacts: `gh 2.100.0`, `tea 0.16.0`, `uv 0.13.9`, `bun 1.3.8`, and Bitwarden
CLI `bw 2026.11.2`. All nine
ArtCraft/MailCraft `.deb` packages are pinned to exact versions and checksums in
`ansible/vars/craft.yml`; exact installed dpkg versions are preserved and mismatches fail.
`gh`/`tea` auth files are restored from SOPS ciphertext. Go, OpenProject, and MCP
configuration are intentionally out of scope. The `t3code` unit no longer sets
`NoNewPrivileges`, so T3/OpenCode child shells can exercise sudo/setuid workflows in the
development VM.

The four frontend skills are instruction-only in this slice and add no extra runtime
package requirement.

## Acceptance gates

### Before any apply

- `tools/terraform init -input=false -lockfile=readonly`, `fmt -check -diff` and
  `validate` pass.
- The plan shows only intended resources, contains no deletes or replacements, and never
  prints the API token, the SSH private key or a secret value.
- The image SHA512, seed SHA256 and artifact hashes are recorded.
- Tooling pins, nine skill frontmatters, ArtCraft package pins, and SOPS ciphertext-only
  secrets pass their static checks.
- The user reviews the plan and confirms `192.168.1.211`.

### After an approved apply

These were passed in place (evidence 22–29), on the rebuilt guest after the reset
(evidence 32), and again on the 2026-12-09 guided deployment (evidence 40–44), which is
the current live state:

- The VM exists with approved resources, deletion protection enabled, and a follow-up
  plan reports no drift (evidence 24, 30, 44).
- The guest boots Debian 13 on the standard kernel; OpenSSH and `qemu-guest-agent` are
  active; Proxmox reports the expected address (evidence 40, 42).
- `agent` has sudo, working DNS and outbound HTTPS.
- Ansible converges, and a second run reports `changed=0` (evidence 41).
- No plaintext secret exists in Terraform state, cloud-init, logs, or anywhere in the
  guest except the one 0600 credential file; secret scans find 0 hits (evidence 44).

### Zero-touch rebuild gate

A first boot is only accepted when it reaches cloud-init `done`, SSH and the guest agent
**without manual intervention**. The gate is **met** on the 2026-12-09 guided deployment:
the first boot came up unattended, with no reset (evidence 40). The 2026-11-26 failure
remains unexplained (evidence 30–31), so if SSH times out on a future boot the operator
must stop and diagnose rather than re-applying or destroying.

### Runtime acceptance

Every check in the README verification section must pass on a real guest: cloud-init
status/schema, guest agent, Ansible idempotency, XFCE session, observed input and non-blank
screenshot, T3 loopback/policy, an OpenCode provider-authenticated minimal request, zero
failed services, and then the same checks after a rebuild. They passed on the current
guest on 2026-12-09 (evidence 40–43): core `ok=19 changed=0`, GUI `ok=31 changed=2` with
`42-xfce-guided.png`, and exact `PROVIDER_OK`. Static checks alone are never sufficient. The tooling/skills/craft slice still requires a
real guest converge, second-run `changed=0`, and live CLI/package/skill checks before it
can be considered deployed.

With T3 Connect enabled, `verify.yml` additionally asserts the pinned relay binary and
`relayClient.status=available`, `source=managed`, `version=2026.10.4` and the exact managed
`executablePath`; the live guest passes it at `ok=27 changed=0` (evidence 51), and the
enrolled server reports `linked=true`, `reachability.status=reachable` with the relay as a
child of `t3code.service` (evidence 47, 50–52).

The custom OpenCode agent pack has its own acceptance gate: the prechange verification
failed on the missing directory (54), then Ansible converged twice (`ok=53 changed=5`,
then `ok=52 changed=0`), exact content/mode verification passed at `ok=33 changed=0`,
and a real `--agent ask` request returned `AGENT_CONFIG_OK` (55–58). No VM reboot was
required.

## Operational boundary

The agent may inspect and plan autonomously. Initial applies, replacement, destruction,
host power/networking, authentication/permissions, deletion protection and state
migration require user review. A plan is not an apply. One non-destructive in-place apply
occurred under approval (evidence 22), one reviewed three-apply replacement with the guards
restored occurred later (evidence 30), one user-approved three-apply full teardown with the
guards restored in code occurred next (evidence 36), and one user-approved guided
create/apply/verify run redeployed the stack on 2026-12-09 (evidence 38–44). The three
resources exist now and are protected; no further replacement or destruction is authorized
by this document. `README.md` section 4 is the empty-state procedure, not a step to repeat
against the deployed state.

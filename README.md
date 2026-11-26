# homelab-proxmox — `agent-dev` operator guide

This repository builds one disposable Debian 13 desktop VM named `agent-dev` on
Proxmox VE. Terraform creates the Proxmox resources, a NoCloud cloud-init ISO does
the one-time bootstrap, and Ansible owns everything inside the guest afterwards.
The guest runs XFCE on X11, OpenCode `2.4.1` and T3 `0.1.12`.

**Current truth.** The functional implementation is live-verified on the existing
VM: the graphical session accepts synthesized input and produces a real screenshot,
T3 listens on loopback only, a provider request succeeds, and Ansible converges
idempotently. A from-scratch replacement was executed once, but its **first boot did
not come up on its own** and needed one hard Proxmox reset. A clean, zero-touch
rebuild is therefore still an open caveat — see
[section 10](#10-troubleshooting-and-the-fresh-boot-caveat). No urgent repair is
indicated: three later cold boots passed normally.

The binding intent is in [`SPEC.md`](SPEC.md), observed evidence and gaps are in
[`STATUS.md`](STATUS.md), and design rationale is in
[`docs/agent-dev-design.md`](docs/agent-dev-design.md).

## 1. What runs where (ownership)

```text
Desktop (this repo)
  Terraform ── Proxmox API ──> Proxmox host (creates VM/disk/NIC/ide3 seed)
  SOPS + age ── decrypts only on the desktop
  Ansible ───── SSH ────────> guest (packages, files, users, services)

Proxmox host   receives API requests and runs the VM; no Ansible, SOPS or Nix.
cloud-init     one-time first boot only: agent user, SSH key, python3,
               qemu-guest-agent, static network.
Guest VM       needs only Python and SSH; nothing else from this repo runs on it.
```

| Layer | Owns | Does not own |
| --- | --- | --- |
| Terraform | image download, seed upload, VM hardware, disk, NIC, `ide3` CD-ROM, deletion protection | guest packages, users, services, secrets |
| cloud-init | one-time `agent` user, sudo, SSH key, `python3`, guest agent, network | anything after first boot |
| Ansible | packages, config files, users, services, desktop, OpenCode, T3, the one delivered credential | Proxmox infrastructure, Terraform state |
| SOPS + age | encryption at rest and desktop-side decryption | guest-wide secret distribution |

Terraform disables provider `wait_for_ip`; readiness belongs to
`tools/provision-agent-dev.sh`, which waits for SSH, cloud-init completion and
schema validation, and checks `qemu-guest-agent` before Ansible.

## 2. Prerequisites

Run everything from the repository root. You need:

- **Terraform `1.17.2`** on `PATH`; `tools/terraform version` should report provider
  `bpg/proxmox 0.123.1`. Always use `tools/terraform`, not bare `terraform`.
- **`uv`, `git` and `curl`** on the desktop. `uv` supplies the locked Ansible and
  seed-builder environment.
- **Proxmox API access** to `https://192.168.1.210:8006/` with the token stored in
  SOPS. The host needs node `pve`, `local` storage accepting `import` + `iso`,
  `local-lvm`, and `vmbr0`.
- **A router reservation** for `192.168.1.211` on MAC `02:ad:de:00:00:64` before
  any apply. The address is static inside the guest.
- **The private inputs** below, restored from your offline backup.

Controller tooling is **project-local**. `tools/bootstrap-tools.sh` installs pinned
SOPS, the locked `uv` environment, the `community.sops` collection and the seed ISO
under `.tools/` and `build/`. No system Nix, Ansible, SOPS or Python packages are
required or installed by this project.

Terraform state lives at `terraform/terraform.tfstate` (mode `0600`, Git-ignored).
It is **local only and not remotely backed up**; do not run concurrent applies.

## 3. Private inputs and secrets

| Input | Path | In Git? | Notes |
| --- | --- | --- | --- |
| SOPS ciphertext | `secrets/secrets.json` | yes | `PROXMOX_VE_ENDPOINT`, `PROXMOX_VE_API_TOKEN`, `PROXMOX_VE_INSECURE`, `NEURALWATT_API_KEY` |
| age identity | `secrets/private/age-key.txt` | no | mode `0600`; decrypts the ciphertext |
| SSH private key | `secrets/private/agent-dev_ed25519` | no | mode `0600`; logs in as `agent` |
| SSH public key | `inventory/agent-dev.pub` | yes | substituted into the seed |

`secrets/private/` is the only recovery root and is **not in Git**. Back it up
separately and offline. Anyone holding the age key and the ciphertext can decrypt
every secret in the file.

Safe edit command, after `tools/bootstrap-tools.sh` has installed SOPS:

```sh
SOPS_AGE_KEY_FILE=secrets/private/age-key.txt .tools/bin/sops edit secrets/secrets.json
```

Do not run `sops decrypt` casually: it prints plaintext to the terminal. Treat that
output as a secret and never paste, log or commit it. Never put private values in
documentation.

### Secret flow

1. The **desktop** decrypts `secrets/secrets.json` with the local age key.
2. **Terraform** receives only the Proxmox environment variables, injected by
   `tools/terraform` → `tools/with-secrets.sh`; credentials stay out of HCL, state
   config, shell history and logs.
3. **Ansible** reads the same ciphertext with the `community.sops` lookup and
   delivers exactly one value: `NEURALWATT_API_KEY`, written over SSH to
   `/home/agent/.config/opencode/neuralwatt.key` as `agent`, mode `0600`, with no
   trailing newline and `no_log`.
4. The age key, the full JSON and the Proxmox token **never leave the desktop**.
   OpenCode reads its key through `{file:/home/agent/.config/opencode/neuralwatt.key}`;
   T3 drives OpenCode with that config.

## 4. Safe first run against the current VM

This is the low-risk path: the VM already exists and is configured. It teaches the
commands without pretending to be a fresh-boot experience.

```sh
# 1. Install pinned controller tools, collection and seed ISO (idempotent).
tools/bootstrap-tools.sh

# 2. Plan only. Review it. Current expected result: "No changes".
tools/terraform plan -input=false

# 3. Apply only after reviewing that plan. With no changes this is a no-op,
#    not a fresh install.
tools/terraform apply -input=false

# 4. Readiness (SSH, cloud-init, qemu-guest-agent) then Ansible convergence.
tools/provision-agent-dev.sh

# 5. One more configuration pass; expect changed=0.
tools/ansible.sh
```

Expected results:

- `tools/terraform plan -input=false` exits `0` and reports no changes.
- `tools/terraform apply -input=false` re-plans and, with the current state, applies
  nothing (`0 added, 0 changed, 0 destroyed`). If it ever proposes real changes,
  stop and review before continuing.
- `tools/provision-agent-dev.sh` reaches `agent@192.168.1.211`, reports cloud-init
  `done`, a valid schema, `qemu-guest-agent: active`, then runs Ansible.
- `tools/ansible.sh` is the day-2 entrypoint. On an already-converged VM it should
  finish with `changed=0` and `failed=0`.

Running these commands does **not** reproduce a first boot or a rebuild. For that,
read the next section and the optional exercise in section 9.

## 5. Applying to a future NEW or blank VM

On empty Terraform state the plan creates the image download, the seed ISO and the
VM with only the `ide3` seed CD-ROM. The sequence is one apply, then readiness, then
Ansible — not a two-phase provider workflow.

```sh
# 0. Clone the repo and restore secrets/private/ from backup. Confirm the router
#    reservation for 192.168.1.211 / 02:ad:de:00:00:64.

# 1. Controller tools and the NoCloud seed.
tools/bootstrap-tools.sh

# 2. Initialise the local backend; the committed lock file is read-only.
tools/terraform init -input=false -lockfile=readonly

# 3. Save a plan for review.
tools/terraform plan -input=false -out=../build/agent-dev.tfplan
tools/terraform show -no-color ../build/agent-dev.tfplan

# 4. Apply the exact reviewed plan only if it matches expectations.
tools/terraform apply -input=false ../build/agent-dev.tfplan

# 5. Wait for cloud-init/SSH and converge. Use --replace-host-key only when this
#    apply replaced the VM (a new VM mints a new host key).
tools/provision-agent-dev.sh

# 6. Prove idempotency.
tools/ansible.sh
```

Review the plan before applying: on a fresh state expect the image download, the
seed ISO and one VM create, with **zero destroys**, no replacement, and only `ide3`
as the seed device. If a plan ever proposes deleting or replacing a resource, stop.

### Convenience wrapper

`tools/deploy-agent-dev.sh` runs bootstrap, saves a plan, and then:

- **no changes** → continues to readiness and Ansible;
- **changes without `--apply`** → prints the saved plan and stops;
- **changes with `--apply`** → applies only that saved plan, then runs readiness and
  Ansible. `--apply` requires an interactive TTY.

The wrapper refuses any plan containing a delete or replacement, never passes
`-replace`, and never disables Proxmox protection or `prevent_destroy`. It is a
convenience over the individual commands above, not a replacement for reviewing
them.

## 6. Verification

Run the read-only runtime checks and the real GUI test explicitly:

```sh
# Services, kernel, SSH policy, T3 loopback, file modes. Read-only.
ANSIBLE_PLAYBOOK=ansible/playbooks/verify.yml tools/ansible.sh

# Real desktop: requires an already-active agent X11 session. Not read-only.
ANSIBLE_PLAYBOOK=ansible/playbooks/verify-gui.yml tools/ansible.sh
```

Expected recaps:

- `verify.yml`: `ok=19 changed=0 failed=0` on the current guest. It asserts the
  standard kernel only, SSH key-only with no root login, active LightDM/T3/guest
  agent, T3 listening only on `127.0.0.1:3773`, and the managed file modes.
- `verify-gui.yml`: typically `failed=0` with a few changes, because it does real
  work: it opens a terminal titled `HOMELAB_GUI_PROOF`, types a harmless
  `printf 'GUI_INPUT_OK'` with `xdotool`, captures the screen with `maim`, fetches
  the PNG, then types `exit` and asserts the window disappeared. A passing run
  proves observed input and a real desktop, not merely running services.

The screenshot is fetched to
`/tmp/opencode/homelab-proxmox-evidence/29-xfce-unlocked.png` (mode `0600`). Re-running
overwrites that path; the rebuilt-guest acceptance copy is `32-xfce-rebuilt.png`.

### Bounded provider check

This is the verified, bounded command from the acceptance run (timeout `180`). It
prints only the model reply, never the credential:

```sh
ssh -i secrets/private/agent-dev_ed25519 agent@192.168.1.211 \
  'cd /home/agent && timeout 180 opencode run --standalone --archived \
     --model neuralwatt/mimo-v2.6-pro "Reply with exactly the token PROVIDER_OK and nothing else."'
```

Expected output ends with exactly `PROVIDER_OK`. Do not add flags that dump
configuration or environment.

## 7. Day-2 workflow

Ansible is the normal owner of guest state.

1. Edit the Ansible source: `ansible/playbooks/agent-dev.yml`,
   `ansible/vars/main.yml`, `ansible/files/` or `ansible/templates/`.
2. Converge: `tools/ansible.sh`.
3. Re-run the verification playbooks from section 6.

Use Terraform **only** for Proxmox resources: `terraform/main.tf`,
`terraform/variables.tf` and the image/seed pins. Terraform does not configure the
guest OS.

Reading order to learn the implementation:

1. `inventory/agent-dev.json` — the single non-secret source for VMID, name, MAC,
   address, gateway and DNS.
2. `terraform/main.tf` — image, seed upload, VM hardware, `ide3`, protection.
3. `cloud-init/user-data` — what bootstrap does once.
4. `ansible/playbooks/agent-dev.yml` — the full guest convergence.
5. `ansible/vars/main.yml` — pinned package/tool versions.
6. `ansible/playbooks/verify.yml` and `verify-gui.yml` — what “working” means.

## 8. T3 desktop next step

On the desktop T3 client: **Add Environment → SSH → `agent@192.168.1.211`**, using
the local private key `secrets/private/agent-dev_ed25519`. If the VM was replaced,
expect a new SSH host key and accept it explicitly. Desktop pairing has **not** been
tested by the agent, and no pairing token has been minted — there are no token
instructions here; do not invent one. A GUI console is available from the Proxmox UI
(VM `100` → Console) if SSH is unavailable.

## 9. OPTIONAL DESTRUCTIVE: from-scratch rebuild exercise

**Do not run this as part of the safe first run.** It destroys the current VM disk.
Only do it when you deliberately want to rehearse a replacement. The current state
is healthy; a rebuild is not required now.

The three guard commits on `ansible-agent-dev` are the reference pattern:

| Commit | Change |
| --- | --- |
| `100678d` | `vm_protection_enabled` default `true` → `false` (unprotect only) |
| `c648fd1` | `prevent_destroy = true` → `false` (allow the reviewed replacement) |
| `a82f626` | both restored to `true` (reprotect immediately) |

You execute each phase yourself. For every phase: save a plan, inspect it, apply
that exact saved plan with `-input=false`, and **stop if the plan differs** from the
expected summary.

1. **Baseline.** `tools/terraform plan -input=false -detailed-exitcode` must exit
   `0` (no changes). Do not start otherwise.
2. **Unprotect.** Edit `terraform/variables.tf` only: default `false`. Save and apply
   a plan. Expect exactly `0 to add, 1 to change, 0 to destroy` — VM protection
   `true → false` only.
3. **Replace.** Edit `terraform/main.tf` only: `prevent_destroy = false`. Build the
   plan with the exact target:
   `tools/terraform plan -input=false -replace=proxmox_virtual_environment_vm.agent_dev -out=../build/agent-dev-replacement.tfplan`.
   Expect exactly `1 to add, 0 to change, 1 to destroy`: **only VM 100** is
   replaced. The image and seed must be no-ops. **The current disk is destroyed. No
   other resource action is allowed.** Stop if the plan differs, then apply the
   saved plan with `-input=false`.
4. **Reprotect immediately.** Restore defaults to `true` in both files. Apply a plan
   expecting exactly `0 to add, 1 to change, 0 to destroy` — protection
   `false → true` only.
5. **Final guards.** `tools/terraform plan -input=false -detailed-exitcode` must
   exit `0`; read back `protection = true`; and
   `tools/terraform plan -destroy -input=false` must be **rejected** by
   `prevent_destroy`.
6. **Readiness.** If the VM was replaced, run
   `tools/provision-agent-dev.sh --replace-host-key`. Expect the first-boot caveat
   below; one hard reset may be needed before SSH/cloud-init appear. Then run
   `tools/ansible.sh` a second time and require `changed=0`.

Full rationale and the exact observed results are in `SPEC.md` and `STATUS.md`.

## 10. Troubleshooting and the fresh-boot caveat

- **Fresh first boot can stall.** During the one executed replacement, the first
  boot froze in early userspace: the kernel answered ICMP and the network was up,
  but cloud-init never finished and SSH/guest agent never started. One hard Proxmox
  reset (`POST /nodes/pve/qemu/100/status/reset`) brought it up. This is an
  intermittent first-boot failure, **not fixed**.
- **The VGA console can look frozen.** Early getty/status output was partly routed
  to a non-existent `ttyS0`, so AppArmor and boot lines are partly hidden. In the
  failing boot the stall was real, not only a display artifact.
- **Host and storage were clean.** Proxmox logs were idle during the stall; host
  iowait was ~0, `local-lvm` was active, and NVMe SMART reported `PASSED`. No
  `aio`/`iothread` change is justified by the evidence.
- **Three later cold boots passed.** SSH ready in ~12.2–12.4 s and cloud-init done
  in ~12.7–12.8 s, each with a new boot ID and zero failed units. Further rebuild
  testing was stopped deliberately; the zero-touch rebuild acceptance gate stays
  open.
- **Evidence** for this caveat is `30`–`34` in
  `/tmp/opencode/homelab-proxmox-evidence/` (`30-from-scratch-rebuild.log`,
  `31-transient-boot-debug.log`, `32-fresh-acceptance.log`,
  `33-proxmox-stall-logs.log`, `34-cold-boots.log`).
- **No screen locker.** Light-locker is disabled on purpose for this unattended
  sandbox; no 10-minute idle soak was run. Behavior is proven by configuration and a
  fresh session, not a long idle test.

## 11. Glossary and further detail

| Term | Meaning here |
| --- | --- |
| **plan** | Terraform's non-destructive preview of actions. Exit `0` = no changes, `2` = changes pending, `1` = error. |
| **apply** | Executes a reviewed plan. Never equivalent to a plan; review it first. |
| **cloud-init** | First-boot bootstrap from the NoCloud `CIDATA` ISO on `ide3`; no day-2 ownership. |
| **Ansible idempotency** | Re-running the same playbook converges to the same state; a second run reports `changed=0`. |

- [`SPEC.md`](SPEC.md) — intended state, ownership, decisions and acceptance gates.
- [`STATUS.md`](STATUS.md) — dated evidence, current verification table, open gaps.
- [`docs/agent-dev-design.md`](docs/agent-dev-design.md) — why this Debian + Ansible
  design was chosen and which alternatives were rejected.

Open gaps in one line: zero-touch rebuild reliability, T3 desktop pairing, a real
idle soak, the legacy cloud-init `ide2` ignore (inert on a fresh VM with `ide3` only),
remote Terraform state/locking, and deferred hardening.

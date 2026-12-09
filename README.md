# homelab-proxmox — `agent-dev` operator guide

This repository builds one disposable Debian 13 desktop VM named `agent-dev` on
Proxmox VE. Terraform creates the Proxmox resources, a NoCloud cloud-init ISO does
the one-time bootstrap, and Ansible owns everything inside the guest afterwards.
The guest runs XFCE on X11, OpenCode `2.4.1` and T3 `0.1.12`.

**Current truth.** The implementation was functionally verified on a real guest
(evidence 22–34): graphical session with synthesized input and a real screenshot, T3
on loopback only, a successful provider request and idempotent Ansible. It was then
**intentionally torn down at the user's request** (evidence 35–36): VM 100 and its
disk, the NoCloud seed ISO and the cached Debian image were destroyed, Terraform state
holds zero resources, and the guards were restored in code without a final apply. No
`agent-dev` VM exists right now. The next step is **your own deployment from scratch**
using section 4 — the code is proven, the infrastructure is deliberately empty. One
caveat remains open: a clean unattended first boot is not proven (one earlier fresh
boot needed a hard reset); see
[section 9](#9-troubleshooting-and-the-fresh-boot-caveat).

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

Run everything from the repository root. Controller dependencies are ordinary
applications on `PATH`; the project does not download, vendor or bootstrap them. The
tested versions are:

| Application | Tested version | Role |
| --- | --- | --- |
| Terraform | 1.17.2 | `tools/terraform` wraps it; `required_version` and the provider lock in `terraform/` remain the compatibility mechanism |
| uv | 0.13.9 | creates and runs the locked Python/Ansible environment from `ansible/uv.lock` |
| SOPS | 3.13.3 | decrypts `secrets/secrets.json` on the desktop only |

Install those three with your OS package manager or the vendor's documented installer.
Terraform's `required_version` (`>= 1.9.0`) and `terraform/.terraform.lock.hcl` stay the
compatibility gate for the provider, so a version outside the tested row is a
documented mismatch rather than a silently accepted one.

Then, once per clone, sync the controller's Python and Ansible dependencies explicitly.
`ansible/uv.lock` pins this installation:

```sh
uv sync --project ansible --locked
```

Build and verify the seed ISO with that same locked environment:

```sh
uv run --project ansible --locked --no-sync python tools/make-cloud-init-seed.py
sha256sum -c build/agent-dev-seed.iso.sha256
```

`--no-sync` is mandatory in the wrappers and commands here: a missing environment must
fail with a clear message instead of downloading implicitly. No system Nix, Ansible,
SOPS or Python packages are installed or required beyond the three applications above.

You also need:

- **`git` and `sha256sum`** for the checkout and artifact verification.
- **Proxmox API access** to `https://192.168.1.210:8006/` with the token stored in
  SOPS. The host needs node `pve`, `local` storage accepting `import` + `iso`,
  `local-lvm`, and `vmbr0`.
- **A router reservation** for `192.168.1.211` on MAC `02:ad:de:00:00:64` before
  any apply. The address is static inside the guest.
- **The private inputs** below, restored from your offline backup.

Terraform state lives at `terraform/terraform.tfstate` (mode `0600`, Git-ignored). It
is **local only and not remotely backed up**; do not run concurrent applies. The
current state is empty (`resources = []`, serial 23) after the approved teardown. On a
fresh clone, initialise once with `tools/terraform init -input=false -lockfile=readonly`
before the first plan; note that `tools/terraform` passes `-chdir=terraform`, so paths
inside plans are relative to `terraform/` (the repo-root plan is
`../build/agent-dev.tfplan`).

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

Safe edit command (SOPS is installed on `PATH` per section 2):

```sh
SOPS_AGE_KEY_FILE=secrets/private/age-key.txt sops edit secrets/secrets.json
```

Do not run `sops decrypt` casually: it prints plaintext to the terminal. Treat that
output as a secret and never paste, log or commit it. Never put private values in
documentation.

### Secret flow

1. The **desktop** decrypts `secrets/secrets.json` with the local age key.
2. **Terraform** receives only the Proxmox environment variables, injected by
   `tools/terraform` → `tools/with-secrets.sh`; credentials stay out of HCL, state
   config, shell history and logs.
3. **Ansible** gets the same decrypted values only in its controller process
   environment, through `tools/ansible.sh` → `tools/with-secrets.sh`. The built-in
   `env` lookup reads exactly one value, `NEURALWATT_API_KEY`, and delivers it over
   SSH to `/home/agent/.config/opencode/neuralwatt.key` as `agent`, mode `0600`, with
   no trailing newline and `no_log`.
4. The age key and full JSON **never leave the desktop**. The Proxmox token is sent
   only to the Proxmox API for authentication and is never delivered to the guest.
   OpenCode reads its key through `{file:/home/agent/.config/opencode/neuralwatt.key}`;
   T3 drives OpenCode with that config.

## 4. First run: deploy `agent-dev` from scratch

This is the primary path. Proxmox currently has no `agent-dev` VM, disk, seed ISO or
cached image, so a full run creates exactly three resources:

- `proxmox_download_file.debian_13_genericcloud` — the pinned Debian 13 image;
- `proxmox_virtual_environment_file.agent_dev_seed` — the NoCloud `CIDATA` ISO;
- `proxmox_virtual_environment_vm.agent_dev` — VM 100 with `ide3` as the only seed
  device.

Commands, from the repository root, after the section 2 one-time setup and restoring
`secrets/private/`:

```sh
# 1. Generate the seed ISO with the locked environment and verify its sidecar.
uv run --project ansible --locked --no-sync python tools/make-cloud-init-seed.py
sha256sum -c build/agent-dev-seed.iso.sha256

# 2. Save a plan for review. Expected on the current empty state: exactly
#    "3 to add, 0 to change, 0 to destroy".
tools/terraform plan -input=false -out=../build/agent-dev.tfplan

# 3. Read the saved plan itself (not a re-plan): confirm the three creates and
#    zero destroys/replacements.
tools/terraform show ../build/agent-dev.tfplan

# 4. Apply exactly that reviewed plan.
tools/terraform apply -input=false ../build/agent-dev.tfplan

# 5. Wait for cloud-init and SSH, then converge with Ansible. --replace-host-key is
#    correct here because this is a brand-new VM with a new host key.
tools/provision-agent-dev.sh --replace-host-key

# 6. Converge again; this must report changed=0. Then run the verification
#    playbooks from section 5.
tools/ansible.sh
```

The plan paths are written as `../build/agent-dev.tfplan` because `tools/terraform`
runs with `-chdir=terraform`; they refer to `build/agent-dev.tfplan` at the repository
root, the same file `tools/deploy-agent-dev.sh` uses. Treat the three creates and zero
destroys as the review gate.

Expected results:

- `tools/terraform plan -input=false -out=../build/agent-dev.tfplan` exits `2`
  (changes pending) and reports exactly `3 to add, 0 to change, 0 to destroy`.
- `tools/terraform show` lists only those three resources, each `will be created`,
  with no `destroy` and no replacement. Stop and ask if anything else appears.
- `tools/terraform apply -input=false ../build/agent-dev.tfplan` applies the saved
  plan (`3 added, 0 changed, 0 destroyed`) without re-planning.
- `tools/provision-agent-dev.sh --replace-host-key` removes the stale `known_hosts`
  entry, waits for `agent@192.168.1.211` (up to 900 s), reports cloud-init `done`, a
  valid schema and `qemu-guest-agent: active`, then runs Ansible. The flag is
  appropriate **only** because the previous VM was destroyed and this one mints a new
  host key; do not use it routinely.
- `tools/ansible.sh` is the day-2 entrypoint. The second run on a converged VM should
  finish with `changed=0` and `failed=0` (the first run installs the standard kernel
  and may reboot once, which is expected).

### The one-time first-boot anomaly

If step 5 times out waiting for SSH, **do not repeatedly apply or destroy.** There is
no evidence that retrying helps, and each retry costs another disk and boot cycle.
Instead:

1. Stop. Leave the VM running.
2. Look at the Proxmox console (VM `100` → Console) and the task/API logs, and keep
   the readiness output as evidence.
3. Ask for diagnosis before any power action.

During the one executed from-scratch replacement, the first boot froze in early
userspace: the kernel answered ICMP, but cloud-init never finished and SSH/guest
agent never started. One hard Proxmox reset brought it up, and three later cold boots
passed normally (~12–13 s to SSH and cloud-init). A clean unattended first boot is
therefore still an open caveat, not a solved property — details and evidence are in
section 9.

### Convenience wrapper (optional)

The individual commands above are the learning path. Once you understand them,
`tools/deploy-agent-dev.sh` checks the `PATH` applications and the synced uv
environment, regenerates and verifies the seed ISO, saves a plan, and then:

- **no changes** → continues to readiness and Ansible;
- **changes without `--apply`** → prints the saved plan and stops;
- **changes with `--apply`** → applies only that saved plan, then runs readiness and
  Ansible. `--apply` requires an interactive TTY.

On today's empty state the plan is three creates with no deletes or replacements, so
`tools/deploy-agent-dev.sh --apply --replace-host-key` is the one-shot equivalent of
steps 1–6. It is a convenience over the reviewed plan path, not a replacement for
reviewing it. The wrapper refuses any plan containing a delete or replacement, never
passes `-replace`, and never disables Proxmox protection or `prevent_destroy`.

## 5. Verification

After deployment, run the read-only runtime checks and the real GUI test explicitly:

```sh
# Services, kernel, SSH policy, T3 loopback, file modes. Read-only.
ANSIBLE_PLAYBOOK=ansible/playbooks/verify.yml tools/ansible.sh

# Real desktop: requires an already-active agent X11 session. Not read-only.
ANSIBLE_PLAYBOOK=ansible/playbooks/verify-gui.yml tools/ansible.sh
```

Expected recaps:

- `verify.yml`: `ok=19 changed=0 failed=0` on a freshly converged guest. It asserts
  the standard kernel only, SSH key-only with no root login, active
  LightDM/T3/guest agent, T3 listening only on `127.0.0.1:3773`, and the managed file
  modes.
- `verify-gui.yml`: typically `failed=0` with a few changes, because it does real
  work: it opens a terminal titled `HOMELAB_GUI_PROOF`, types a harmless
  `printf 'GUI_INPUT_OK'` with `xdotool`, captures the screen with `maim`, fetches
  the PNG, then types `exit` and asserts the window disappeared. A passing run
  proves observed input and a real desktop, not merely running services.

The screenshot is fetched to
`/tmp/opencode/homelab-proxmox-evidence/29-xfce-unlocked.png` (mode `0600`). Re-running
overwrites that path; the historical rebuilt-guest acceptance copy is
`32-xfce-rebuilt.png`.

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

## 6. Day-2 workflow

Ansible is the normal owner of guest state.

1. Edit the Ansible source: `ansible/playbooks/agent-dev.yml`,
   `ansible/vars/main.yml`, `ansible/files/` or `ansible/templates/`. If you change
   `ansible/pyproject.toml` or `ansible/uv.lock`, re-run
   `uv sync --project ansible --locked` first; the wrappers never sync implicitly.
2. Converge: `tools/ansible.sh`.
3. Re-run the verification playbooks from section 5.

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

## 7. T3 desktop next step (after you deploy)

This step applies **after** section 4 has produced a running VM. On the desktop T3
client: **Add Environment → SSH → `agent@192.168.1.211`**, using the local private key
`secrets/private/agent-dev_ed25519`. A just-deployed VM has a new SSH host key; accept
it explicitly. Desktop pairing has **not** been tested by the agent, and no pairing
token has been minted — there are no token instructions here; do not invent one. A
GUI console is available from the Proxmox UI (VM `100` → Console) if SSH is
unavailable.

## 8. OPTIONAL DESTRUCTIVE: from-scratch rebuild exercise

**Do not run this as part of the first deployment.** It destroys the VM and its disk.
Only do it with a deployed, converged guest when you deliberately want to rehearse a
replacement. Nothing needs rebuilding today: there is no VM at all, and section 4 is
the correct path.

The three guard commits from the earlier replacement on `ansible-agent-dev` are the
reference pattern:

| Commit | Change |
| --- | --- |
| `100678d` | `vm_protection_enabled` default `true` → `false` (unprotect only) |
| `c648fd1` | `prevent_destroy = true` → `false` (allow the reviewed replacement) |
| `a82f626` | both restored to `true` (reprotect immediately) |

The approved full teardown (evidence 35–36) used the same three-phase shape with
commits `8e1745d` (unprotect), `6baec71` (allow destroy) and `b260dda` (restore
guards in code only, no final apply). Its final tree is file-identical to `d447e3d`.

You execute each phase yourself. For every phase: save a plan, inspect it, apply
that exact saved plan with `-input=false`, and **stop if the plan differs** from the
expected summary.

1. **Baseline.** With the VM deployed and converged,
   `tools/terraform plan -input=false -detailed-exitcode` must exit `0` (no changes).
   Do not start otherwise.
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
6. **Readiness.** Run `tools/provision-agent-dev.sh --replace-host-key`. Expect the
   first-boot caveat below; one hard reset may be needed before SSH/cloud-init
   appear. Then run `tools/ansible.sh` a second time and require `changed=0`.

Full rationale and the exact observed results are in `SPEC.md` and `STATUS.md`.

## 9. Troubleshooting and the fresh-boot caveat

- **Fresh first boot can stall.** During the one executed replacement, the first
  boot froze in early userspace: the kernel answered ICMP and the network was up,
  but cloud-init never finished and SSH/guest agent never started. One hard Proxmox
  reset (`POST /nodes/pve/qemu/100/status/reset`) brought it up. This is an
  intermittent first-boot failure, **not fixed**. On your first deployment: if SSH
  times out, stop, inspect the console and evidence, and ask for diagnosis rather
  than re-applying.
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
  `33-proxmox-stall-logs.log`, `34-cold-boots.log`). The teardown is `35`–`36`.
- **No VM right now.** A `terraform state list` returns nothing and Proxmox has no
  VM 100, ISO or import volume. That is intentional, not a failure; section 4
  recreates all of it.
- **No screen locker.** Light-locker is disabled on purpose for this unattended
  sandbox; no 10-minute idle soak was run. Behavior is proven by configuration and a
  fresh session, not a long idle test.

## 10. Glossary and further detail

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

Open gaps in one line: zero-touch first boot, T3 desktop pairing, a real idle soak,
the legacy cloud-init `ide2` ignore (inert on a fresh VM with `ide3` only), remote
Terraform state/locking, and deferred hardening.

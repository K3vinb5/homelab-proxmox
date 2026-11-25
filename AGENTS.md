# Project Agent Rules

## Prime directive: rebuildable infrastructure

This server must be rebuildable from scratch with minimal manual effort. A working
machine is not the end state: the end state is a fresh replacement reaching the
same intended configuration through reviewed, version-controlled automation and
documented recovery inputs.

`SPEC.md` defines the intended state. `STATUS.md` records what is actually
applied, verified, and still manual or untested. Never describe the system as
fully rebuildable while either document contains an unaddressed rebuild gap.

## Source of truth and ownership

1. Git is the source of truth for every persistent configuration. Do not leave
   meaningful state existing only in a Proxmox console, an SSH session, or a
   hand-edited guest file.
2. Terraform owns Proxmox infrastructure and VM resources. Cloud-init owns only
   early guest bootstrap. A version-controlled guest configuration system must
   own packages, configuration files, users, and enabled/running services after
   bootstrap; select and specify that system before expanding the guest.
3. Reconfiguration must be idempotent. Reapplying the same revision must converge
   without duplicating resources or requiring undocumented cleanup.
4. Pin external dependencies and verify supply-chain checksums where available.
   Avoid unpinned images, packages, downloads, and `latest` tags.
5. Separate generated state, secrets, and persistent data from configuration.
   Define how each is backed up and restored; a fresh Git clone alone is not a
   disaster-recovery plan.

## Manual operations

- Read-only inspection over SSH or an API is encouraged for diagnosis and proof.
- A command that changes persistent state must be encoded in the rebuild path or
  recorded immediately in `STATUS.md` as a temporary exception, with its exact
  command, purpose, and codification follow-up. Do not call that work complete.
- Bootstrap credentials and other genuinely external inputs may remain manual,
  but their origin, storage, order of use, and recovery procedure must be documented
  without committing their values.
- Prefer extending an established mechanism over adding another automation layer.
  Any new layer must replace a documented gap, not merely duplicate ownership.

## Rebuild path and verification

1. Maintain an ordered fresh-start procedure in `README.md`, from an empty host
   or replacement VM to the intended running services. Include prerequisites,
   exact commands, external dependencies, state recovery, and data restoration.
2. Before applying changes, run the relevant formatting, validation, tests, and
   non-executing plans. Inspect the actual diff and preserve command output as
   evidence; never substitute a prose success claim for a check.
3. After applying changes, verify the real resulting state and record what was
   and was not tested. Distinguish static validation, idempotency checks, guest
   runtime checks, and an actual from-scratch rebuild.
4. Do not perform a destructive rebuild merely to prove rebuildability. Obtain
   explicit approval for replacement, deletion, host changes, or state migration,
   and record any remaining unverified recovery steps as gaps.
5. Update `SPEC.md` and `STATUS.md` in the same change as the automation and
   evidence they describe. Keep the committed procedure executable, not aspirational.

## Safety boundary

Existing approval requirements remain in force: initial applies and destructive
operations require review, and host power/networking, authentication or
permissions, deletion protection, and Terraform state migration are explicit-review
operations. Rebuildability must never weaken deletion protection or secret hygiene.

# VM / OVA -- Layers

Guest OS: **Ubuntu Server 24.04 LTS** (official cloud image), via
QEMU/KVM + cloud-init (NoCloud). Native build -- the box's own real
Flask app runs as a systemd service, no Docker anywhere, matching this
box's own Dockerfile's package list exactly (`python3`, `python3-venv`,
`python3-pip`, `openssh-server`, `sudo`, `gawk`, with `awk` explicitly
pinned to `gawk` via `update-alternatives`, same reasoning as the
Docker build: Debian/Ubuntu's `update-alternatives` system picks
whichever `awk` provider registered most recently, and flag 8's
sudoers rule is written against `/usr/bin/awk` specifically).

Flags are **static**, baked in once at provisioning time from a fixed
release secret (not a per-deployment secret like the Docker build
uses) -- every copy of the exported OVA has the same flags. The
release secret itself is never committed; `organizer/release-secret.txt`
(gitignored) holds it, and `organizer/verify.py` uses it to check
submissions.

This box's headline technique is Docker image **layer archaeology**:
`remote-provision.sh` hand-synthesizes a build-artifact tarball
containing several numbered layer directories that genuinely mimic
Docker's own real OverlayFS layer-diff convention -- a file a layer
adds just sits there as a plain file, and a file a *later* layer
"deletes" is a real zero-length `.wh.<name>` whiteout marker (the
actual AUFS/OCI convention `docker save` itself produces, not an
invented stand-in). A secret added in an early layer is still sitting
in that layer's own directory even though a later layer whites it out.

`verify.sh` downloads the real tarball and genuinely opens it with
Python's `tarfile` module (run on the guest, not assumed from the
build script's own logic) before extracting each flag. The final
privesc uses `awk`'s real GTFOBins escape: a `BEGIN`-only program never
reads stdin (POSIX: a program consisting solely of `BEGIN` actions
never reads input), so `sudo awk -f <file>` containing only `BEGIN {
system("...") }` runs the given command as root and exits immediately
-- no marker trick needed, unlike e.g. this game's own nmap-based
escape elsewhere. Both that `.awk` file and the tarball-inspection
Python script are written to the guest over the *outer* SSH session's
own stdin (`ssh ... <<< "$content"`) rather than inlined as shell
arguments -- this already nests three levels of shell quoting (local
-> the outer provisioning SSH session -> the inner `sshpass`/`ssh` as
`ci-bot`), and a real file sidesteps that rather than trying to
out-escape it (confirmed directly on an earlier box in this series:
inlining a Python/Lua payload's own quote characters at that nesting
depth gets silently mangled by an outer shell's own parsing).

## Layout

```
vm/
    images/            base cloud image (downloaded, gitignored, large)
    cloud-init/        user-data.yaml, meta-data.yaml, network-config.yaml
                       (committed -- this IS the reproducible setup)
    seed/              generated cloud-init seed.img (gitignored)
    disks/             the VM's writable qcow2 disk (gitignored, large)
    keys/              build-only SSH keypair (gitignored -- never shared
                       with players; regenerate your own if rebuilding)
    scripts/
        box.sh                full build in one command (create -> boot
                               -> provision -> verify -> export -> OVA)
        create-disk.sh         build the disk + seed from the base image
        boot-vm.sh             start the VM (host-only networking)
        stop-vm.sh             clean shutdown
        provision.sh           (host) deploy the challenge via SSH
        remote-provision.sh    (runs inside the VM) actual setup logic --
                               a direct translation of this box's own
                               docker/entrypoint.sh, no Docker involved
        verify.sh               proves all 10 flags work, over SSH, incl.
                               genuinely opening the layer tarball and
                               the awk GTFOBins escape
        export-vm.sh            snapshot + flatten to a standalone qcow2
        export-ova.sh            package that into a standard OVA
```

## Build from source

```
cd vm
# put ubuntu-24.04-server-cloudimg-amd64.img in images/ first
# put your own ed25519 keypair in keys/ctfbuilder_ed25519[.pub],
# and reference the .pub in cloud-init/user-data.yaml
# generate a release secret: openssl rand -hex 32 > ../organizer/release-secret.txt
./scripts/box.sh
```

Or run the individual steps by hand (same sequence `box.sh` runs):
`create-disk.sh` -> `boot-vm.sh` -> `provision.sh` -> `verify.sh` ->
`export-vm.sh` -> `export-ova.sh`.

Before committing or uploading, run `../scripts/check-flag-leak.sh`
from the repo root to confirm no real flag value ever landed in the
tracked source tree.

## Using the pre-built OVA

Download the `.ova` from this repo's Releases page, then File > Import
Appliance in VirtualBox (or Open in VMware Workstation/Fusion). Power
it on and wait for boot (a minute or so) -- everything is already set
up, nothing to configure. Find its IP (depends on your chosen
networking mode) and browse to HTTP (5000) or SSH (22).

**This is an intentionally vulnerable machine. Import it only on an
isolated network.**

#!/usr/bin/env bash
# remote-provision.sh — runs INSIDE the guest (invoked by provision.sh
# over SSH as ctfbuilder, with sudo). Native build: the box's own real
# Flask app runs as a systemd service, no Docker anywhere -- a direct
# translation of this same box's own docker/entrypoint.sh (see
# ctf-orchestrator/boxes-src/cloudbreak-veteran-layers/docker/).
# Idempotent (rebuilds the layer tarball from scratch each run).
#
# Flags are STATIC (same convention as every other Halcyon-series VM):
# derived once from a fixed release secret at provisioning time, baked
# into this image -- not per-deployment-secret like the Docker build.
# Reuses the box's own real flags/generate_flags.py verbatim (scp'd in
# by provision.sh), so there's exactly one place the HMAC formula lives.
set -euo pipefail

: "${RELEASE_SECRET:?RELEASE_SECRET must be passed in (never hardcode it here -- this script is public)}"
FLAG_PREFIX="${FLAG_PREFIX:-HLC}"
export CTF_SECRET="$RELEASE_SECRET"

echo "== Python venv + the app's real pip dependency (Flask) =="
sudo python3 -m venv /opt/venv
sudo /opt/venv/bin/pip install -q --no-cache-dir -r /tmp/app/requirements.txt

echo "== Deploying the app source =="
sudo mkdir -p /opt/app
sudo cp /tmp/app/app.py /tmp/app/generate_flags.py /opt/app/
sudo cp -r /tmp/app/templates /tmp/app/static /opt/app/

flag() { /opt/venv/bin/python3 /opt/app/generate_flags.py "$1"; }

echo "[*] Bringing up Nimbus Freight CI build-artifact server..."

echo "== The layer-archaeology mechanic: a hand-synthesized tarball mimicking =="
echo "== Docker's own real OverlayFS layer-diff convention (see docker/entrypoint.sh) =="
BUILD_ROOT="/tmp/nimbus-build"
sudo rm -rf "$BUILD_ROOT"
mkdir -p "$BUILD_ROOT"

DEPLOY_SECRET_VALUE="$(flag 5)"

# layer-00: base rootfs snapshot. Nothing interesting -- just confirms
# the numbering convention starts at the bottom of the stack.
mkdir -p "$BUILD_ROOT/layer-00/etc/nimbus"
cat << EOF > "$BUILD_ROOT/layer-00/etc/nimbus/README.txt"
Nimbus Freight CI build base image.
This is layer-00, the base rootfs snapshot this build started from.
EOF

# layer-01: an early build step adds the deploy secret. This is the
# flag-5 headline: the real secret, sitting in an early layer.
mkdir -p "$BUILD_ROOT/layer-01/etc/nimbus"
cat << EOF > "$BUILD_ROOT/layer-01/etc/nimbus/deploy-secrets.env"
# Nimbus Freight CI -- deploy secrets (added by build step 1)
DEPLOY_API_KEY=${DEPLOY_SECRET_VALUE}
EOF

# layer-02: a middle build step adds a pipeline config file that
# references where the secret lived -- the flag-4 hint pointing at the
# exact path that gets whited out two layers later.
mkdir -p "$BUILD_ROOT/layer-02/etc/nimbus"
cat << EOF > "$BUILD_ROOT/layer-02/etc/nimbus/build.conf"
# Nimbus Freight CI pipeline config (build step 2)
ARTIFACT_VERSION=2026.10.3
# secrets_path was wired up to /etc/nimbus/deploy-secrets.env here --
# that file gets removed in a later "security cleanup" build step, but
# removing a file in a later layer doesn't touch THIS layer's own copy
# of the path it referenced.

# Flag 4: $(flag 4)
EOF

# layer-03: the "security cleanup" build step. Whites out the secrets
# file -- a real OverlayFS/Docker whiteout marker, not a deletion of the
# earlier layer's own copy (which is still sitting in layer-01/ above).
mkdir -p "$BUILD_ROOT/layer-03/etc/nimbus"
touch "$BUILD_ROOT/layer-03/etc/nimbus/.wh.deploy-secrets.env"
cat << 'EOF' > "$BUILD_ROOT/layer-03/etc/nimbus/CHANGELOG-internal.txt"
Security cleanup pass: removed deploy-secrets.env before shipping to
prod (ticket OPS-881). Final merged image no longer shows this file.
EOF

# layer-04: the latest/top layer -- a simple build-info stamp, just to
# confirm a player is actually opening the tar and reading individual
# layer directories correctly before the real puzzle underneath.
mkdir -p "$BUILD_ROOT/layer-04/var/nimbus"
cat << EOF > "$BUILD_ROOT/layer-04/var/nimbus/build-info.txt"
Nimbus Freight CI Build Artifact
Build: 2026.10.3 (final layer)
This is the top layer of the exported build image.

Flag 3: $(flag 3)
EOF

ARTIFACT_DIR="/opt/app/static/artifacts"
sudo mkdir -p "$ARTIFACT_DIR"
( cd "$BUILD_ROOT" && sudo tar -cf "$ARTIFACT_DIR/nimbus-build-artifact.tar" layer-00 layer-01 layer-02 layer-03 layer-04 )
rm -rf "$BUILD_ROOT"

echo "== ci-bot account (SSH foothold -- the recovered deploy secret IS the SSH password) =="
sudo id -u ci-bot >/dev/null 2>&1 || sudo useradd -m -s /bin/bash ci-bot
echo "ci-bot:${DEPLOY_SECRET_VALUE}" | sudo chpasswd

# Simplified stand-in for a real /etc/motd banner (same reasoning as
# the Docker build -- real PAM/motd session machinery depends on pty
# allocation and isn't reliably shown for a non-interactive `ssh host
# cmd`): a plain file read right after SSH login succeeds.
sudo tee /etc/nimbus-ci-welcome.txt >/dev/null <<EOF
Nimbus Freight CI runner -- authenticated session confirmed.

Flag 6: $(flag 6)
EOF
sudo chmod 644 /etc/nimbus-ci-welcome.txt

HOME_DIR="/home/ci-bot"
flag 7 | sudo tee "$HOME_DIR/user.txt" >/dev/null
sudo tee "$HOME_DIR/notes.txt" >/dev/null <<'EOF'
To-do:
- Ops left me passwordless sudo on 'awk' for a one-off log-reformatting
  script, ages ago. Never got around to asking for anything narrower.
EOF
sudo chown -R ci-bot:ci-bot "$HOME_DIR"
sudo chmod 600 "$HOME_DIR/user.txt"
sudo chmod 644 "$HOME_DIR/notes.txt"

echo "== A root-only file, reachable via the 'awk' GTFOBins trick (flag 8) =="
sudo tee /var/log/ci-pipeline-audit.log >/dev/null <<EOF
[audit] deploy-secrets.env removal didn't scrub it from the build's
        earlier layer -- it's still sitting in layer-01/ of every
        exported artifact
[audit] ci-bot's sudo awk rule has never been scoped down

Flag 8: $(flag 8)
EOF
sudo chown root:root /var/log/ci-pipeline-audit.log
sudo chmod 600 /var/log/ci-pipeline-audit.log

echo "== sudoers: ci-bot may run 'awk' as root, no password =="
echo "ci-bot ALL=(ALL) NOPASSWD: /usr/bin/awk" | sudo tee /etc/sudoers.d/ci-bot >/dev/null
sudo chmod 440 /etc/sudoers.d/ci-bot

echo "== Post-escalation checkpoint (flag 9) + final root flag (flag 10) =="
sudo mkdir -p /root
sudo tee /root/decommission_notes.txt >/dev/null <<EOF
This build pipeline is getting replaced next quarter. Nobody's gone
back through old exported artifacts to check whether "removed" secrets
are still sitting in their original layers -- which is probably how you
got this far.

Flag 9: $(flag 9)
EOF
sudo chmod 600 /root/decommission_notes.txt

flag 10 | sudo tee /root/root.txt >/dev/null
sudo chmod 600 /root/root.txt

echo "== systemd service for the Flask app (replaces supervisord) =="
sudo tee /etc/systemd/system/cb-layers-app.service >/dev/null <<EOF
[Unit]
Description=cloudbreak-veteran-layers -- Nimbus Freight CI build-artifact server
After=network.target

[Service]
ExecStart=/opt/venv/bin/python3 /opt/app/app.py
WorkingDirectory=/opt/app
Environment=CTF_SECRET=${CTF_SECRET}
Restart=always
User=root

[Install]
WantedBy=multi-user.target
EOF
sudo systemctl daemon-reload
sudo systemctl enable --now cb-layers-app

echo "== Enabling SSH password auth for ci-bot only (everyone else stays key-only) =="
sudo tee /etc/ssh/sshd_config.d/90-ci-bot-password-auth.conf >/dev/null <<'EOF'
Match User ci-bot
    PasswordAuthentication yes
EOF
sudo chmod 644 /etc/ssh/sshd_config.d/90-ci-bot-password-auth.conf
sudo sshd -t

echo "== Restarting services =="
# Same sshd socket-activation gotcha confirmed on earlier boxes: kill
# any stray listener before restarting, or roughly half of new
# connections can be served by a stale process running an old sshd_config.
sudo pkill -9 -f 'sshd: /usr/sbin/sshd -D \[listener\]' 2>/dev/null || true
sleep 1
sudo systemctl restart ssh
sudo systemctl enable ssh

echo "Done."

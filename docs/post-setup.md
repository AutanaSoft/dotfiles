# Post-Setup

Run-once manual steps that `./setup --profile omarchy --dots` cannot finish for you — sudo tweaks, partition mounts,
secrets, and service auth. Each section is independent; rerun any single one without touching the rest.

## Limine OS Selection

For the manual dual-boot menu procedure after installation or reinstallation, see the
[Limine setup runbook](limine-setup.md). Repository setup does not manage boot configuration.

## Sudo Password Feedback

By default, sudo prints nothing while you type the password. A sudoers drop-in restores asterisks:

```bash
# 1. Drop in the sudoers file
sudo tee /etc/sudoers.d/10-pwfeedback >/dev/null <<'EOF'
Defaults pwfeedback
EOF

# 2. Lock permissions
sudo chmod 0440 /etc/sudoers.d/10-pwfeedback

# 3. Validate
sudo visudo -c
```

Reload the shell and verify with `sudo -K && sudo true`.

## Personal fstab

The personal `fstab` lives in the repo at [`omarchy/etc/fstab`](../omarchy/etc/fstab). It holds only the user data
partitions, so never install it over `/etc/fstab`: that would drop the system entries (`/`, `/home`, `/boot`, swap).
Edit it there, then add its entries to the host's `/etc/fstab`:

```bash
# 1. Back up, then add the repo entries (skip any line already present on the host)
sudo cp /etc/fstab /etc/fstab.bak
grep '^UUID=' omarchy/etc/fstab | sudo tee -a /etc/fstab

# 2. Check the result, then reload systemd
sudo findmnt --verify
sudo systemctl daemon-reload

# 3. Mount everything
sudo mount -a
```

Use `nofail` for any drive that may be detached, so a missing disk does not block boot.

Use `x-gvfs-trash` on every entry. These partitions are separate mounts from the home trash, and GLib treats fstab
mounts as system-internal: without the option, deleting a file in Folio (or `gio trash`) fails with "Copy
(reflink/clone) between mounts is not supported". With it, deleted files go to `<mount>/.Trash-1000` and show in Folio's
Trash. To add it to existing entries without reinstalling, edit `/etc/fstab` and remount each folder with
`sudo mount -o remount ~/<Folder>`. Upstream report: https://github.com/omacom/folio/issues/408

## SSH

The Omarchy manifest does not currently manage `~/.ssh/config`; create and maintain that file locally so host names and
key paths stay machine-specific. This repository does not provide an SSH template. If you use direct key files, the
files should have the right permissions:

```bash
chmod 700 ~/.ssh
chmod 600 ~/.ssh/id_ed25519_*
chmod 644 ~/.ssh/id_ed25519_*.pub
```

## GitHub CLI Auth

`./setup --profile omarchy --dots` does not authenticate against GitHub. Run:

```bash
gh auth login
```

Pick SSH or HTTPS and follow the prompts. Confirm:

```bash
gh auth status
ssh -T git@github.com   # if SSH
```

## WireGuard

Install the declared tools with `--deps`, then place your private peer configuration on the host; never add `wg0.conf`
or private keys to this repository. The services phase integrates the approved boot behavior without bringing the tunnel
up during setup:

```bash
./setup --profile omarchy --deps
sudo install -m 600 /path/to/wg0.conf /etc/wireguard/wg0.conf
./setup --profile omarchy --services
```

`--services` enforces root ownership and mode `0600`, installs the tracked non-secret systemd connectivity/retry
drop-in, then reloads systemd after installing it or verifying an identical existing copy. Reruns therefore retry a
previously failed reload before enabling `wg-quick@wg0.service` for boot. It does not start, stop, or restart WireGuard.
If the config is absent, setup reports the skip and leaves any existing unit enablement state unchanged; the non-secret
drop-in may still be installed. Rerun `--services` after placing the config to enable boot. A symlink or other unsafe
config path is rejected. An identical local drop-in is reused, but a differing one is preserved and reported as a
conflict. Required tools must already be available; the services phase does not install packages.

The unit checks for full NetworkManager connectivity before starting and retries a failed start after 15 seconds. Review
the host's `/etc/wireguard/wg0.conf` separately when verifying the tunnel.

For a second profile, install its private configuration separately as `/etc/wireguard/wg1.conf`, owned by root with mode
`0600`. Keep `wg-quick@wg0.service` enabled at boot and `wg-quick@wg1.service` disabled. The dotfiles manifest links
`vpn-switch` to `~/.local/bin/vpn-switch`; ensure that directory is on your PATH. Switch manually with:

```bash
vpn-switch wg1
vpn-switch wg0
```

The command stops the other active service before starting the requested one, without changing boot enablement. If the
start fails, it attempts to restart the previous service and reports whether that also failed. It refuses to switch if
both services are already active or another invocation holds its system-wide lock. Switching may interrupt connectivity.
The boot connectivity check and retry policy apply to `wg0` only.

## Databases through Docker DB

Manage PostgreSQL and Redis instances through Omarchy Docker DB, independently of this repository. The Omarchy profile
does not install, initialize, configure, or start native database servers; `./setup --profile omarchy --services`
manages only the WireGuard boot unit.

Removing packages from the profile does not uninstall servers already on a machine. Before retiring native PostgreSQL or
Valkey, inventory their databases and dependencies, create and verify backups, and establish a recovery path. Stop and
disable only the identified native services, then remove only their server packages. Preserve data directories and
configuration; do not remove shared client libraries or touch Docker containers and volumes. Data migration is a
separate manual operation.

## Related Files

- `setup` — dispatcher run before this checklist.
- `omarchy/etc/fstab` — repo source for personal `/etc/fstab`.
- `omarchy/home/ssh/config` — SSH client template (placeholders; copied to `~/.ssh/config` once).

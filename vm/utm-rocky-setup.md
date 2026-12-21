# UTM Rocky Linux 9/10 VM Setup Guide

> **Goal:** Prepare a clean, safe, snapshot-ready Rocky Linux 9/10 VM in **UTM (macOS)** so every Stage 1 mission runs against a real Linux kernel (`systemd`, `LVM`, `XFS/ext4`, `firewalld`, `SELinux`).

---

## 1. Recommended VM Specs in UTM

- **OS:** Rocky Linux 9 or 10 (Minimal or Server ISO — ARM64 on Apple Silicon, x86_64 on Intel Mac)
- **CPU / RAM:** 2+ vCPU, 2–4 GB RAM
- **Primary Disk (`/dev/vda`):** 20 GB+ (OS disk — **`lt-lab` will NEVER touch this disk**)
- **Network:** Shared Network (default) or Bridged — must allow SSH from your Mac Terminal

---

## 2. Add a Dedicated 2 GB Secondary Lab Disk (Recommended for Storage/LVM Labs)

Having a real second disk lets you practice genuine `lsblk`, `pvcreate`, `vgcreate`, `lvextend`, and `xfs_growfs` without risking your OS disk (missions also fall back to isolated `/var/tmp/lt_*` loop devices if no extra disk is attached):

1. Power off your Rocky Linux VM in UTM.
2. Right-click VM → **Edit** → **Drives** → **New…**
3. Set **Interface:** `VirtIO`, **Size:** `2 GiB` → **Create** → **Save**.
4. Boot the VM and verify the new empty disk appears (usually `/dev/vdb`):
   ```bash
   lsblk -o NAME,SIZE,TYPE,FSTYPE,MOUNTPOINTS
   ```
   Confirm `/dev/vdb` shows `2G` and has **no** partitions or mountpoints.

---

## 3. Connect via Mac Terminal SSH (Better UX Than UTM Console)

Inside the UTM console, find the VM IP:
```bash
ip -br addr
```

From your **Mac Terminal**:
```bash
ssh <your-user>@<VM-IP>

# Optional: copy your SSH key so you don't type a password every time
ssh-copy-id <your-user>@<VM-IP>
```

---

## 4. Take a Clean Baseline Snapshot

Before running any labs:
- Shut down or pause the VM in UTM and duplicate/snapshot a clean backup copy (or note that every `lt-lab` mission also includes an idempotent `clean.sh`).
- If you ever break the OS badly while experimenting, restoring your clean copy takes seconds.

---

## 5. Clone `linuxtro-labs` & Run Bootstrap Inside the VM

Inside your Rocky Linux VM (via SSH):

```bash
sudo dnf install -y git
git clone <YOUR_GITHUB_REPO_URL> ~/linuxtro-labs
cd ~/linuxtro-labs
sudo bash vm/bootstrap.sh
```

What `vm/bootstrap.sh` does safely:
- Installs standard Rocky Linux troubleshooting/sysadmin packages (`lvm2`, `xfsprogs`, `firewalld`, `nginx`, `policycoreutils-python-utils`, `strace`, `sysstat`, `bind-utils`, `rsync`, `jq`, `curl`, `python3`).
- Creates `/opt/lt-lab` (`root:root`, `chmod 700`) and `/var/lib/lt-lab` (`root:root`, `chmod 700`) so mission `setup`/`break`/`check` scripts stay hidden from normal users (**anti-spoiler**).
- Syncs `cli/` and `missions/` into `/opt/lt-lab` and links `/usr/bin/lt-lab` (in Rocky Linux's default `sudo` `secure_path`, once Fraction 3 adds `cli/lt-lab`).

Whenever you pull new missions later inside the VM, just refresh with:
```bash
cd ~/linuxtro-labs && git pull && sudo bash vm/bootstrap.sh --sync-only
```

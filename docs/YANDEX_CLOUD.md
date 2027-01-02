# Yandex Cloud: SSH Server for SolAgent (setup and pitfalls)

Practical notes on the test server in Yandex Cloud (Ubuntu, OpenSSH 10.2),
on which the SSH module and password-based key bootstrap were tested (including from Android).
Much of this is "pitfalls" we have already encountered.

## 1. VM may be stopped (cheap tier / auto-stop / balance)

**Symptom in the app:** `Failed to install key` →
`SocketException: Connection timed out (OS Error: Connection timed out, errno = 110),
address = 153.51.177.106, port = 45462`.

- **Port `45462` is NOT the server port!** This is the phone's local ephemeral port:
  Dart VM (`sdk/lib/_internal/vm/bin/socket_patch.dart`, `reportError` → `localPort`)
  inserts it into the `SocketException` text. The real target port is `22`
  (in the log `[Bootstrap] _installKeyViaPassword START ... port=22`).
  In the current code, the message shows an explicit `host:22` and strips `, port = N`.
- If port 22 is unavailable **from both laptop and phone** — the problem is not in the app:
  check that the VM is running in the Yandex Cloud console, and wait ~30–60 seconds after startup.

```bash
# с ноутбука
nc -w 5 -v 153.51.177.106 22 </dev/null   # ожидаем "SSH-2.0-OpenSSH..." / succeeded
# с Android по USB
adb -s <serial> shell 'nc -w 5 153.51.177.106 22 </dev/null; echo rc=$?'
```

`ping` may not work (ICMP is often filtered) — rely on TCP 22.

## 2. Public IP and DNS after stop/start

- If the VM does **not have a reserved** static IP, it may change after stop/start.
  Check: `getent hosts sip.solplatform.pro` — the A-record should match the VM's public IP.
  In our case, `153.51.177.106` was preserved, but this is not guaranteed.
- The host in the app is resolved on each connection (`resolveHost`), so after
  DNS update, you do not need to reinstall the profile.

## 3. Security Group and firewall on VM

- In Yandex Cloud, the VM must have a **Security Group** allowing ingress TCP 22
  (for `0.0.0.0/0` or for the client IP). Egress is allowed by default.
- On the VM itself: `sudo ufw status`; if ufw is enabled — `sudo ufw allow 22/tcp`.
- If `nc` from outside does not see `SSH-2.0-...` — first look here and at the VM status,
  not at the app.

## 4. OpenSSH 10.2 (Ubuntu): no `password` method, only `keyboard-interactive`

A typical picture on fresh Ubuntu in Yandex Cloud: in `/etc/ssh/sshd_config.d/*.conf`
(cloud-init) `PasswordAuthentication no` is set, but PAM prompts work via
`keyboard-interactive`. Check methods without password:

```bash
ssh -v -o BatchMode=yes -o PreferredAuthentications=none \
  -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null \
  user@host true 2>&1 | grep 'that can continue'
# пример вывода: Authentications that can continue: publickey,keyboard-interactive
```

- SolAgent supports this: in `SshBootstrapService` and `SshClientService.connectWithPassword`,
  **both** dartssh2 callbacks are set — `onPasswordRequest` and `onUserInfoRequest`
  (the second answers passwords to PAM prompts `keyboard-interactive`).
  With only `onPasswordRequest`, dartssh2 gets `SSHAuthFailError(All authentication methods failed)`.
- Changing sshd is not required. If you need classic `password`:
  `PasswordAuthentication yes` in `/etc/ssh/sshd_config.d/...` and `sudo systemctl reload ssh`.
- If both methods are disabled (`AuthenticationMethods publickey`, `KbdInteractiveAuthentication no`) —
  password bootstrap is impossible, use the manual path (see `docs/README.md`).
- Bootstrap does not use `sshpass`/`ssh`/`sh` on the device — everything is on dartssh2 (pure Dart),
  so it works on Android without installing anything on the phone.

### If there's no password on the server (key-only login)

Sometimes on a fresh VM, the user can only log in via SSH key from a laptop
(password not set). Then password bootstrap will not work — but the app can
use **local keys** from the machine (`~/.ssh/id_ed25519`, `id_ecdsa`,
`id_rsa`, as well as other `~/.ssh/id_*` without `.pub`; desktop only —
Linux/macOS/Windows):

1. In the "Add server" / "Reinstall key" dialog, **leave the password field
   empty** (or enter a wrong password — on `bootstrapAuthFailed` there will be
   a fallback).
2. Bootstrap will connect with a local key (like regular `ssh`), idempotently
   append the app's public key to `~/.ssh/authorized_keys` and verify login
   with the new key.

In `debug.log` this appears as `[LocalSshKeys] loaded ...`,
`[Bootstrap] Step 1b: install public key via local SSH keys`, then
`[Bootstrap] key install (local key) SUCCESS`.

> The app has a help button **ⓘ** (next to the password field and in the error dialog
> for bootstrap) — localized text (RU/EN) with all causes and fix commands
> (locked password, missing user, PAM, etc.).

On Android/iOS there are no local `~/.ssh` — there you need either a password or the manual path
(add the public key to `authorized_keys`).

### If `SSHAuthFailError(All authentication methods failed)` on a fresh server

This message means: TCP/SSH connection is established, dartssh2 tried
`password` (OpenSSH 10.2 does not offer it), then `keyboard-interactive`
(the server sent a PAM prompt `Password: `), sent the entered password — and the server
**rejected** it. The app is not to blame: the credentials were rejected.

What to check:

0. **The user's password may be locked (common case on a fresh VM).**
   Cloud-init creates the user with `lock_passwd: true` — in `/etc/shadow` the hash has
   prefix `!`, `passwd -S <user>` shows status `L`. In this case, PAM rejects **any** password:
   in `/var/log/auth.log` there will be `pam_unix(sshd:auth): authentication failure ... user=<user>`
   and **no** `Accepted keyboard-interactive/pam` (all successful logins are only
   `Accepted publickey`). The app is not to blame.
   ```bash
   sudo passwd -S <user>    # P = password active, L = locked, NP = not set
   sudo passwd -u <user>    # unlock, password remains the same
   sudo passwd <user>       # or set a new password (also unlocks)
   ```

   > **Why "works on Linux in the app, but not on the phone".** On desktop,
   > bootstrap also first gets a password rejection (`bootstrapAuthFailed`), but then
   > the fallback to local keys `~/.ssh/id_*` (step 1b) is triggered — and the key
   > is installed (`Accepted publickey` instead of `keyboard-interactive`). On Android/iOS
   > there are no local `~/.ssh`, so the password error is visible as-is. If on Linux it "works",
   > this does not mean the password is accepted by the server — check `passwd -S <user>` and `auth.log`.

1. **Login and password.** On a fresh Yandex Cloud VM, the user may be named
   `ubuntu`/`yc-user`, not `serj`. In the Yandex Cloud console:
   ```bash
   id <user>                       # does the user exist?
   sudo passwd <user>              # set/change password (if not set)
   sudo sshd -T | grep -Ei 'passwordauthentication|kbdinteractiveauthentication|pubkeyauthentication'
   ```
   Should be `passwordauthentication yes` or `kbdinteractiveauthentication yes`
   (see drop-in `99-solagent.conf` in §8.2).
2. **Check from laptop** (interactive password entry):
   ```bash
   ssh-keygen -f "$HOME/.ssh/known_hosts" -R 'sip.solplatform.pro'   # if VM was reinstalled
   ssh -o PubkeyAuthentication=no -o PreferredAuthentications=keyboard-interactive \
     <user>@sip.solplatform.pro true
   ```
   If it does not let you in — the problem is with the account/PAM, the app cannot help.
3. **App logs.** In `debug.log` you can now see which methods are tried:
   `[Bootstrap-SSH] _currentAuthMethod = SSHAuthMethod.password`,
   `... SSHAuthMethod.keyboardInteractive`, `... SSHAuthMethod.none` and
   `[Bootstrap] Host key ... fingerprint=...`.
4. **Host key in console.** After VM reinstallation, the host key also changed: for
   system `ssh`, delete the old entry (`ssh-keygen -f "$HOME/.ssh/known_hosts"
   -R 'sip.solplatform.pro'`). The app does not need this — it checks the host key
   via `HostKeyStore` and automatically updates the fingerprint during bootstrap.

## 5. Host key changes after VM reinstallation/recreation

- The app stores the fingerprint in `HostKeyStore`; during bootstrap and in `SshClientService.connect`,
  the changed fingerprint is logged and automatically updated.
- The system `~/.ssh/known_hosts` is not touched by bootstrap (key verification is via `HostKeyStore`).

## 6. Quick Diagnostics Checklist

```bash
# 1) DNS and TCP 22 availability (laptop)
getent hosts <host>
nc -w 5 -v <ip> 22 </dev/null

# 2) From phone (Android via USB)
adb -s <serial> shell 'nc -w 5 <ip> 22 </dev/null; echo rc=$?'

# 3) Server authentication methods
ssh -v -o BatchMode=yes -o PreferredAuthentications=none \
  -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null user@host true 2>&1 \
  | grep 'that can continue'

# 4) Bootstrap logs in the app
adb -s <serial> logcat -d | grep 'flutter : \[Bootstrap\]'
# look for: _installKeyViaPassword START ... port=22, password auth OK,
#           remote install exitCode=0, key install SUCCESS

# 5) Key check on the server
grep 'solagent@' ~/.ssh/authorized_keys   # comment = solagent@<deviceId>, permissions 600
ls -ld ~/.ssh                              # permissions 700
```

## 7. What is already configured and working

- Password bootstrap: dartssh2 connects via `password`/`keyboard-interactive`,
  performs idempotent key installation in `~/.ssh/authorized_keys` (without `sshpass`),
  then verifies login by key.
- The entered password is not lost during the session (in-memory `SshSessionPasswordCache`),
  the "Retry" button really retries the attempt.
- Android build tested on `moto g 9 play` (Android 11 / API 30).

## 8. Server preparation: password, sshd, known_hosts, key copying (depersonalized)

The commands below are executed **on the VM itself** (via Yandex Cloud console or existing
SSH access). Replace `<user>` with your user,
`<server-host>` / `<server-ip>` — with the server host/IP.

### 8.1. Set a password for the user

```bash
sudo passwd <user>
```

Needed if the password is not yet set or forgotten — without it, password bootstrap in the app
will not be able to connect.

### 8.2. Enable password / keyboard-interactive / key login

```bash
sudo sed -i 's/^#*PasswordAuthentication.*/PasswordAuthentication yes/' /etc/ssh/sshd_config
sudo sed -i 's/^#*KbdInteractiveAuthentication.*/KbdInteractiveAuthentication yes/' /etc/ssh/sshd_config
sudo sed -i 's/^#*PubkeyAuthentication.*/PubkeyAuthentication yes/' /etc/ssh/sshd_config

sudo systemctl restart ssh

# Verify that values were saved (should be yes)
sudo grep -E 'PasswordAuthentication|KbdInteractiveAuthentication|PubkeyAuthentication' /etc/ssh/sshd_config
```

> **Important for Ubuntu / Yandex Cloud:** `sshd_config` usually has
> `Include /etc/ssh/sshd_config.d/*.conf`, and drop-ins are read **before** the main
> file (the first encountered value wins). Cloud-init may place there
> `50-cloud-init.conf` with `PasswordAuthentication no`, which means editing
> `/etc/ssh/sshd_config` will have no effect. It is more reliable to create your own drop-in and check
> the final configuration:

```bash
sudo tee /etc/ssh/sshd_config.d/99-solagent.conf >/dev/null <<'EOF'
PasswordAuthentication yes
KbdInteractiveAuthentication yes
PubkeyAuthentication yes
EOF

# First check syntax, then restart (so you don't lose SSH access)
sudo sshd -t && sudo systemctl restart ssh

# Actually effective values:
sudo sshd -T | grep -E 'passwordauthentication|kbdinteractiveauthentication|pubkeyauthentication'
```

> **Security:** `PasswordAuthentication yes` opens password login for brute force.
> After installing keys and configuring NOPASSWD, it is better to revert `PasswordAuthentication no`
> (or restrict access via Security Group / fail2ban). For bootstrap,
> the app only needs `keyboard-interactive` (PAM) — it supports that too.

### 8.3. Remove old known_hosts (if VM was reinstalled / host key changed)

```bash
ssh-keygen -f "$HOME/.ssh/known_hosts" -R '<server-host>'
```

`$HOME` must be in double quotes (in single quotes it will not be expanded — see "Pitfalls and Lessons"
in `docs/README.md`). The app does not need this: it checks the host key via `HostKeyStore`.

### 8.4. Copy public key from laptop (manual path)

```bash
ssh-copy-id <user>@<server-host>
```

This is a manual scenario **from your machine**: `ssh-copy-id` takes the local `~/.ssh/id_*.pub`
(this is its standard behavior). The app itself does **not use** `ssh-copy-id` —
it installs its generated key via dartssh2 and a remote command,
because `ssh-copy-id` does not read stdin and would send the wrong key.

### 8.5. Verification after setup

```bash
# From laptop/phone: is SSH available?
nc -w 5 -v <server-ip> 22 </dev/null

# From laptop: what methods does the server offer (without entering a password)?
ssh -v -o BatchMode=yes -o PreferredAuthentications=none \
  -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null \
  <user>@<server-host> true 2>&1 | grep 'that can continue'

# Password login from laptop (should let you in)
ssh -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null <user>@<server-host> 'whoami'

# Installed keys on the server
grep 'solagent@' ~/.ssh/authorized_keys
```

## 9. Login via command from Yandex Cloud console (`ssh -l serj 153.51.189.196`)

The Yandex Cloud VM card shows a ready-made connection command:
`ssh -l serj 153.51.189.196`. There is no need to retype it into fields —
in the "Add server" dialog there is a field **"SSH Command (paste)"**:

1. "Servers" → **+** ("Add server").
2. Paste the command from the console in full (you can include the text
   "To connect to the machine via SSH, use the following command:" —
   the parser will find `ssh …` on its own). The button to the right of the field pastes from clipboard.
3. The parser (`lib/ssh/ssh_command_parser.dart`) will fill:
   - `-l <user>` / `user@host` / `-o User=` → "Username";
   - host, port (`-p`, `host:port`, `ssh://user@host:port`) → "Host"/"Port";
   - `-i <file>` / `-o IdentityFile=` → key path (used during bootstrap).
4. Leave the password empty if `ssh -l serj …` already works from this machine
   (meaning there is a key in `~/.ssh`): bootstrap will take local keys
   `~/.ssh/id_*` + files from `-i` (see §4 "If there's no password on the server"),
   idempotently append the SolAgent key to `authorized_keys`, then the app
   works with its own key.

What the parser does not support and skips with a warning in the dialog:
`-J` (jump host), `-L`/`-R`/`-D` (port forwarding), `-F` (custom ssh-config),
`-W`; the remote command after the host is ignored. Boolean flags (`-4`, `-v`,
`-t`, `-A`, …) are skipped without warning.

Limitations: on Android/iOS there is no local `~/.ssh` — for initial
login you need a password (or a key added to the server manually, see §8.4);
`-i <file>` on the phone will work only if the file is actually accessible
to the app. After bootstrap, SolAgent connects only with its own key.


# ichain

**Your AI agent can use your API keys without ever seeing them.**

Claude Code, Cursor or Codex runs `ichain myapp/stripe npm run deploy`. The key goes
into that one process's environment, and the chat transcript never gets the value. No
pasting keys into chat, no `.env` for the agent to `cat`. The secrets live in iCloud
Keychain and sync to all your Macs.

![ichain demo: set two secrets with masked input, list them as a folder, run a command with both](assets/demo.gif)

You type a secret once, on one Mac, with masked input. Once iCloud Keychain syncs it, the
same command works on your other Macs. Works like [envchain](https://github.com/sorah/envchain).

## Why

Agents read files. A key in `.env` or `.zshrc` sits on disk in plain text, so one
`cat .env` or a stray `grep` puts it in the transcript, in the logs and in the
model provider's history. ichain keeps the key in the keychain and puts it in the
environment of one command, only when you name the namespace.

## Add it to your agent

Put one line in `CLAUDE.md`, `AGENTS.md` or `.cursorrules`:

```
Secrets: run commands as `ichain <namespace> <cmd>` (see `ichain --list`). Never use `ichain --get`, never read .env files.
```

## Install

```sh
brew install --cask nrepeat/tap/ichain
```

The app is signed with a Developer ID and notarized. It needs only iCloud Keychain turned
on, no Apple Developer account. To build it yourself, see [Build from source](#build-from-source).

## For agents

An agent (Claude Code, Codex, Cursor, a cron job) can use a secret without ever seeing it:

```sh
ichain --list                 # namespaces
ichain --list aws             # key names, never values
ichain aws terraform plan     # the value goes into the child's environment, not the transcript
```

You put values in yourself, through the no-echo prompt or a pipe, so they never pass
through the chat. Tell your agent to use `ichain NS cmd` and never `--get`, which prints
the value to stdout.

## Why it is an .app

envchain keeps secrets in the file-based login keychain, and that keychain does not sync.
iCloud Keychain does sync, but only *synchronizable* items in the *data protection*
keychain, and macOS lets a process touch those only if it is signed with an
`application-identifier` entitlement.

Measured on macOS 27:

| What runs | Result |
|---|---|
| Plain CLI binary, no entitlements | `errSecMissingEntitlement` (-34018) |
| Plain CLI binary with the entitlement, no profile | killed by AMFI on launch (exit 137) |
| The same binary inside an `.app` with an embedded provisioning profile | works |

So ichain is a ~200-line Swift CLI inside a minimal `ichain.app` that carries a
provisioning profile. The `ichain` on your PATH is a symlink to the binary inside the
bundle, and that symlink works.

## Usage

```sh
ichain --set NS KEY [KEY...]    # prompt for each value (no echo)
cat sa.json | ichain --set NS KEY   # piped: all of stdin becomes one value, newlines kept
ichain --get NS KEY             # print one value
ichain --unset NS KEY [KEY...]
ichain --list                   # tree of namespaces
ichain --list NS                # key names in a namespace (never values)
ichain --list FOLDER            # a folder's namespaces with their key names
ichain --mv NS NEW              # rename a namespace, e.g. into a folder
ichain NS[,NS2] CMD [ARGS...]   # exec CMD with those namespaces in its environment
```

A `/` in a namespace makes folders, so one project's secrets stay together:

```
$ ichain --list
dotfiles
miomio/
  google
  meta
$ ichain --list miomio
google
  GOOGLE_SA_JSON
meta
  META_ACCESS_TOKEN
  META_CAPI_TOKEN
$ ichain miomio/meta,miomio/google ./report.sh
```

```
$ ichain aws,github env | grep -E 'AWS_|GH_'
AWS_ACCESS_KEY_ID=…
AWS_SECRET_ACCESS_KEY=…
GH_TOKEN=…
```

## Coming from envchain

Same commands, same namespaces. Differences:

| envchain | ichain |
|---|---|
| `--set --noecho` | always no echo on a terminal |
| `--require-passphrase` | not supported: no per-access prompt |
| flat namespaces | folders: `project/service` |
| one Mac | every Mac on your iCloud account |
| Linux (gnome-keyring) | macOS only |
| any key name | plain identifiers; `PATH`, `DYLD_*` and similar are refused |

Move a whole namespace without any value showing up in your terminal:

```sh
NS=aws
for k in $(envchain --list "$NS"); do
  envchain "$NS" sh -c 'printf %s "$(printenv "$0")"' "$k" | ichain --set "$NS" "$k"
done
```

## Build from source

You need a paid Apple Developer account, because the keychain entitlement comes from a
provisioning profile. You also need Xcode command line tools, [uv](https://docs.astral.sh/uv/),
an *Apple Development* certificate in your login keychain, and an App Store Connect
API **team** key with the Developer role.

```sh
cp local.env.example local.env       # fill in your key id, issuer, bundle id, identity
set -a; . ./local.env; set +a
uv run provision.py                  # registers this Mac, creates the profile
sh build.sh                          # builds, signs, installs ~/Applications/ichain.app
```

`provision.py` registers the Mac it runs on as a device and issues a profile that lists
every Mac on your team. Development profiles only run on listed devices, so **run both
steps again on each new Mac**. Copying the `.app` across does not work.

## How it stores things

- Generic password items, service `ichain-<NS>`, account `<KEY>`.
- Each item is synchronizable and set to `kSecAttrAccessibleAfterFirstUnlock`, so cron and
  launchd jobs can read secrets while the screen is locked.
- Every item is pinned to the app's own access group, `TEAMID.<bundle id>`, which is read
  from the binary's entitlements at runtime.

## Security model

Read this before you put anything important in it.

- **Same as envchain:** any process running as you can run `ichain NS env` and read the
  secrets. There is no per-access prompt and no `--require-passphrase`.
- **No access log:** macOS keeps no record of which process read which item, and ichain
  does not write one. You cannot find out afterwards who used a secret. Checked on macOS 27:
  a read leaves nothing in the unified log, `secd` and `securityd` included.
- **Wider blast radius:** a secret lives on every Mac in your iCloud account, so one
  compromised Mac exposes all of them.
- **Readable while the screen is locked**, by design (see above).
- **Same-team apps:** any app signed by your team can claim `TEAMID.<bundle id>` and read
  these items. Use a team that only you sign with.
- **Key names are filtered:** a key name must be a plain identifier. `PATH`, `IFS`,
  `SHELL`, `HOME`, `ENV`, `BASH_ENV`, `DYLD_*` and `LD_*` are refused when you set them and
  again before exec, because a synced item could have been written elsewhere. A denylist
  cannot cover every interpreter hook (`NODE_OPTIONS`, `PYTHONSTARTUP`, …). If a Mac on
  your account can write to the group, treat it as able to run code on the others.
- **Signing:** the binary runs with the hardened runtime and has no `get-task-allow`, so
  another process cannot attach a debugger to it or inject a dylib.
- **Dependencies:** `provision.py` handles your App Store Connect key. Its dependencies are
  pinned, and `provision.py.lock` holds their hashes.

## Files

| File | What |
|---|---|
| `main.swift` | the CLI |
| `provision.py` | App Store Connect API: bundle id, device, Mac App Development profile |
| `build.sh` | builds `ichain.app`, embeds the profile and icon, signs it, installs it |
| `release.sh` | Developer ID build, notarization, GitHub Release, Homebrew cask |
| `ichain.rb.in` | the cask template |
| `assets/icon.png` | the app icon |

## License

MIT

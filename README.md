<p align="center"><img src="assets/icon.png" width="160" alt="ichain icon"></p>

<h1 align="center">ichain</h1>

<p align="center"><a href="https://github.com/sorah/envchain">envchain</a>, but your secrets sync to all your Macs through iCloud Keychain.</p>

```sh
ichain --set aws AWS_ACCESS_KEY_ID AWS_SECRET_ACCESS_KEY   # prompts, no echo
ichain aws terraform plan                                  # runs with both in its env
```

Set a secret on one Mac, and once iCloud Keychain syncs it, the same command works on your other Macs.

## Why it exists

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

So ichain is a ~170-line Swift CLI inside a minimal `ichain.app` that carries a
Mac App Development profile. `~/.local/bin/ichain` is a symlink to the binary inside
the bundle, and that symlink works.

## Usage

```sh
ichain --set NS KEY [KEY...]    # prompt for each value (no echo)
cat sa.json | ichain --set NS KEY   # piped: all of stdin becomes one value, newlines kept
ichain --get NS KEY             # print one value
ichain --unset NS KEY [KEY...]
ichain --list                   # namespaces
ichain --list NS                # key names in a namespace (never values)
ichain NS[,NS2] CMD [ARGS...]   # exec CMD with those namespaces in its environment
```

To move a namespace over from envchain without the value ever touching your terminal:

```sh
envchain NS sh -c 'printf %s "$KEY"' | ichain --set NS KEY
```

## Install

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
| `assets/` | app icon and alternatives, generated with Gemini |

The icon is a flat ouroboros, a platinum chain biting its own tail, the keychain
that comes back around to every Mac. Its colors come from the last three Pantone Colors of the
Year: Mocha Mousse `#A47864` (2025), Cloud Dancer `#F0EEE9` (2026) and Aqua Splash
`#85CED1` (2027), the snake's eye. The hex values are screen approximations of the TCX
swatches. `ouro-*.png` are the other arrangements.

## License

MIT

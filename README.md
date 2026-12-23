# DevKit

[Türkçe](README.tr.md)

Just formatted your PC? Paste one line into CMD, tick your developer tools, and install them all in their latest versions with one click.

> **Early version.** DevKit is still being developed and has not been tried on a freshly installed Windows yet. Tell us what is missing or broken in [Issues](https://github.com/keremuss/dev-kit/issues).

![DevKit window](docs/screenshot-en.png)

## Start

Open CMD or PowerShell and paste:

```
powershell -NoProfile -ExecutionPolicy Bypass -Command "irm https://github.com/keremuss/dev-kit/releases/latest/download/devkit.ps1 | iex"
```

Windows asks for permission once, then the window opens. Needs Windows 10 (1809 or later) or Windows 11. Nothing else has to be installed first: if Windows Package Manager (winget) is missing, DevKit sets it up.

> **Know what you run.** This command downloads a script and runs it as administrator. That means trusting this repository. To read it first, see [Check before running](#check-before-running).

## Your own list

Save your selection once, and get it back after every format.

1. Select your apps, type your GitHub user name and choose **Save my list**.
2. The first time, GitHub asks you to create a public repository named `devkit-list`. Create it, go back to DevKit and choose **Repository is ready, continue**.
3. GitHub opens with the list filled in. Choose **Commit changes**.

To change your list, select apps and choose **Save my list** again. This time GitHub shows your old list; the new one is on the clipboard. Click inside the box, press Ctrl+A and Ctrl+V, then choose **Commit changes**.

After a format: run the command, type your user name, choose **Get my list**, then **Install**.

DevKit never asks for a password or token. Your list is public and holds only app names from the catalog, never commands, so opening someone else's list cannot run code on your computer.

## Check before running

```
curl.exe -LO https://github.com/keremuss/dev-kit/releases/latest/download/devkit.ps1
curl.exe -LO https://github.com/keremuss/dev-kit/releases/latest/download/devkit.ps1.sha256
certutil -hashfile devkit.ps1 SHA256
type devkit.ps1.sha256
```

With [GitHub CLI](https://cli.github.com) you can also prove that the file was built from this repository by GitHub, not on someone's computer:

```
gh attestation verify devkit.ps1 --repo keremuss/dev-kit
```

The two hashes must match. This catches a damaged download; it does not protect you if this repository itself is taken over. Read `devkit.ps1`, then run it with `powershell -ExecutionPolicy Bypass -File devkit.ps1`.

## Good to know

- Apps come from [winget](https://learn.microsoft.com/windows/package-manager/), Microsoft's package manager. DevKit hosts no installers.
- An app you already have is updated if a newer version exists; otherwise it is left alone. Running DevKit twice is safe.
- If one app fails, the rest continue. **Try again** repeats only the failed ones.
- PostgreSQL is installed without asking for a password. Change the password of the `postgres` user before you use it.
- MongoDB runs in the background without a password and accepts connections only from this computer. Turn on access control before you open it to a network.
- Docker Desktop may need a restart.
- Logs stay on your computer, in `%LOCALAPPDATA%\DevKit\logs`. DevKit collects no usage data.
- Not included: Mac and Linux, backing up app settings, removing apps, choosing an older version.

## Contributing

Missing an app? See [CONTRIBUTING.md](CONTRIBUTING.md). Security problem? See [SECURITY.md](SECURITY.md). [MIT License](LICENSE).

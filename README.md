# javaman-win

Native Windows port of [SDKMAN](https://sdkman.io). It installs and switches JDKs, Maven, Gradle, Kotlin and every other SDKMAN candidate with the same `sdk` command, without WSL or Git Bash.

It uses the SDKMAN API, so the candidates and versions are the same as upstream, and new releases show up as soon as SDKMAN lists them.

## Install

Requires Windows 10 1803 or later, which ships `curl.exe` and `tar.exe`. In PowerShell:

```powershell
irm https://raw.githubusercontent.com/Project516/javaman-win/master/install.ps1 | iex
```

Or run `.\install.ps1` from a clone. Then open a new terminal.

If PowerShell blocks scripts, allow local ones:

```powershell
Set-ExecutionPolicy -ExecutionPolicy RemoteSigned -Scope CurrentUser
```

## Usage

The commands and aliases match SDKMAN:

```
sdk install java                 # latest default JDK
sdk install java 21.0.5-tem      # a specific version
sdk install java my-jdk C:\jdk   # link a JDK that is already on disk
sdk list java
sdk use java 21.0.5-tem          # this shell only
sdk default java 21.0.5-tem      # every terminal
sdk current
sdk uninstall java 21.0.5-tem
sdk upgrade
sdk env init | install | clear   # per-project versions from .sdkmanrc
sdk update                       # refresh the candidate list
sdk selfupdate                   # update javaman-win itself
sdk config                       # edit settings
sdk flush
sdk help
```

Settings live in `%USERPROFILE%\.sdkman\etc\config`:

* `sdkman_auto_answer=true` skips prompts.
* `sdkman_auto_env=true` applies `.sdkmanrc` when you `cd` into a folder that has one, and restores the defaults when you leave it. This works in PowerShell, Git Bash and MSYS2. Open a new terminal after you change it. Windows PowerShell 5.1 has no hook that fires on `cd`, so there it runs from `prompt`. A prompt theme such as oh-my-posh replaces `prompt`, so if you use one in 5.1, move the `sdkman-init` line below the theme setup in your profile.

## How it works in each terminal

The default version of each candidate is a directory junction, for example `%USERPROFILE%\.sdkman\candidates\java\current`. The user `PATH` and `JAVA_HOME` (`MAVEN_HOME`, `GRADLE_HOME` and so on) point at that junction. So:

* PowerShell, cmd, Git Bash, Windows Terminal, the VS Code terminal and IDEs all get the default version.
* `sdk default` moves the junction, so terminals that are already open switch too.
* `sdk use` and `sdk env` change only the current session. cmd has no automatic `.sdkmanrc` switching, so run `sdk env` there yourself.
* The first install of a candidate works right away in the terminal that ran it. Other terminals that are already open need a restart.

Windows puts the system `PATH` before the user `PATH`. If another JDK is on the system `PATH`, for example Oracle's `javapath`, new terminals run that `java` first. `sdk` prints a warning when it finds one. Remove that entry from the system `PATH` (this needs admin rights). `JAVA_HOME` points at the SDKMAN version either way.

The installer adds a line to your PowerShell profiles and to `~/.bashrc` for Git Bash. MSYS2 keeps its own home folder and does not pass the Windows `PATH` through by default, so add this line to `~/.bashrc` in MSYS2:

```bash
source "$(cygpath "$SDKMAN_DIR")/bin/sdkman-init.sh"
```

## Differences from SDKMAN

* When the SDKMAN API is unreachable, `sdk list <candidate>` shows installed versions, and use, default, current, home, env and uninstall keep working. Commands that need the API say the internet is unreachable.
* `sdk selfupdate` updates from this repository, not from the SDKMAN API.
* Upstream post-install hooks are bash scripts and do not run here. Archives are extracted with `tar.exe`, which covers every candidate except JDK Mission Control from Azul (`jmc *-zulu`): it installs, but `jmc` is not added to `PATH`.

`javaman-win` uses the same `%USERPROFILE%\.sdkman` layout as SDKMAN, so it can share a folder with SDKMAN in Git Bash.

## Uninstall

1. Delete `%USERPROFILE%\.sdkman`.
2. Remove the `sdkman-init` line from `Documents\WindowsPowerShell\profile.ps1`, `Documents\PowerShell\profile.ps1` and `%USERPROFILE%\.bashrc`.
3. In "Edit environment variables for your account", remove the `.sdkman` entries from `Path`, and remove `SDKMAN_DIR` and each `*_HOME` variable that points into `.sdkman`.

## License

[AGPL-3.0](LICENSE). javaman-win talks to the SDKMAN API but contains no SDKMAN code. SDKMAN is a separate project under the Apache License 2.0.

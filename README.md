# forms-launcher

Open Oracle E-Business Suite (EBS) Forms on Linux, natively, without a
Windows machine or remote desktop.

When you open a form in EBS, the browser downloads a small file called
`frmservlet`. On Windows and macOS, Java Web Start opens it. On Linux nothing
works out of the box: the file either does nothing, shows an error, opens a
blank window, closes after a few seconds, or freezes when a dialog appears.

forms-launcher fixes each of those problems and turns the whole thing into a
single command:

```sh
forms-launcher
```

It opens your EBS login page, waits for the Forms download and starts it.

![forms-launcher starting an Oracle Forms session](docs/demo.gif)

**The story behind it:** [Oracle EBS Forms doesn't support Linux desktops, so
we made it work ourselves](https://arunrawat404.vercel.app/blog/oracle-ebs-forms-on-linux/)

## Contents

- [Supported systems](#supported-systems)
- [Install](#install)
- [Configure](#configure)
- [Use](#use)
- [How it works](#how-it-works)
- [Limitations](#limitations)
- [Troubleshooting](#troubleshooting)
- [Uninstall](#uninstall)
- [Development](#development)
- [Authors](#authors)
- [License](#license)

## Supported systems

| Distribution family | Examples | Package manager |
|---|---|---|
| Debian / Ubuntu | Ubuntu, Linux Mint, Debian, Pop!_OS, Zorin, elementary | `apt` |
| Arch | Arch, Manjaro, EndeavourOS, CachyOS | `pacman` + AUR |
| Fedora / RHEL | Fedora, RHEL, Rocky, AlmaLinux, Nobara | `dnf` |

Other distributions work too if you install the two dependencies yourself
(see [Manual install](#manual-install)).

Works on X11 and on Wayland (through Xwayland). Tested on x86_64.

### Tested on

| Distribution | Desktop | Browser | EBS | Java 8 from | Result |
|---|---|---|---|---|---|
| Linux Mint 22.3 | Cinnamon (X11) | Chrome | 12.2 | Distribution package | Works |
| Arch Linux (Docker) | Openbox (X11) | Chromium | 12.2 | Distribution package | Works |
| Debian 12 (Docker) | Openbox (X11) | Chromium | 12.2 | Temurin 8 | Works |
| Fedora 45 (Docker) | Openbox (X11) | Firefox | 12.2 | Temurin 8 | Works |

Got it working on another setup? Open a
[Works on my system](https://github.com/ArunRawat404/forms-launcher/issues/new?template=works_on_my_system.yml)
report and it will be added here.

What it needs:

- **Java 8** (OpenJDK 8 or Eclipse Temurin 8). See [Limitations](#limitations)
  for why newer Java does not work.
- **[OpenWebStart](https://github.com/karakun/OpenWebStart)**, a free, open-source Java Web Start implementation. Only
  its engine is used.
- A browser. Any browser works.

## Install

```sh
git clone https://github.com/ArunRawat404/forms-launcher.git
cd forms-launcher
./install.sh
```

The installer:

1. Installs Java 8 with your package manager. Debian 12 and Fedora do not
   package Java 8, so there the installer asks whether to add the
   [Adoptium](https://adoptium.net/) repository and install Eclipse Temurin 8
   from it. Answer `n` to [install it yourself](#install-temurin-8-yourself).
2. Installs OpenWebStart: with `apt` on Debian/Ubuntu, from the AUR on Arch
   when `yay` or `paru` is available, and otherwise by unpacking the official
   OpenWebStart package into `/opt/OpenWebStart`.
3. Copies `forms-launcher` to `~/.local/bin`.
4. Registers it as the program that opens Forms downloads, and adds a
   file-type rule so `frmservlet` files are recognised by name. Without the
   rule, the desktop sees them as plain XML and opens a text editor.
5. Creates `~/.config/forms-launcher/config` and asks for your EBS login URL.
6. Runs `forms-launcher doctor` to check that everything is in place.

Steps 1 and 2 ask before installing anything and show the commands they run.
`sudo` is used only for those two steps. The installer needs `curl`.

Non-interactive install:

```sh
./install.sh --yes --instance prod=https://ebs.example.com:8000/
```

| Option | Meaning |
|---|---|
| `--instance NAME=URL` | Add an EBS instance to the config |
| `--prefix DIR` | Install under `DIR/bin` instead of `~/.local/bin` |
| `--no-deps` | Skip installing Java 8 and OpenWebStart |
| `-y`, `--yes` | Do not ask before installing packages or adding the Adoptium repository |

If `~/.local/bin` is not in your `PATH`, the installer tells you. Most
distributions add it automatically after you log out and back in.

### Install Temurin 8 yourself

Only needed on Debian 12 and Fedora, and only if you answered `n` in the
installer or it could not find a package for your release.

1. Follow the [Adoptium instructions](https://adoptium.net/installation/linux/)
   to add their repository.
2. Install the package: `sudo apt install temurin-8-jre` on Debian, or
   `sudo dnf install temurin-8-jre` on Fedora.
3. Run `./install.sh` again. It finds Java 8 and continues.

### Manual install

If your distribution is not listed, or you prefer to do it yourself:

1. Install an OpenJDK 8 runtime. If your distribution no longer ships one
   (Debian 12, Fedora), [use Temurin 8](#install-temurin-8-yourself).
2. Install [OpenWebStart](https://openwebstart.com/) so that
   `/opt/OpenWebStart/openwebstart.jar` exists. On Arch it is
   `openwebstart-bin` in the AUR.
3. Run `./install.sh --no-deps`.

## Configure

Settings live in one file:

```
~/.config/forms-launcher/config
```

The format is `KEY=value`, one per line, like a `.env` file. Lines starting
with `#` are comments. `config.example` in this repository lists every
setting with an explanation.

A minimal config:

```sh
FL_INSTANCES="prod=https://ebs.example.com:8000/"
```

Several instances:

```sh
FL_INSTANCES="prod=https://ebs.example.com:8000/ test=https://ebs-test.example.com:8000/"
FL_DEFAULT=prod
```

If the browser shows the login page even though you are already logged in,
point the instance at the EBS home page instead of the server root. It reuses
your existing session:

```sh
FL_INSTANCES="prod=https://ebs.example.com:8000/OA_HTML/OA.jsp?OAFunc=OAHOMEPAGE"
```

| Setting | Default | What it does |
|---|---|---|
| `FL_INSTANCES` | (none) | Your EBS instances as `NAME=URL` pairs, separated by spaces. The URL is the page you log in on. |
| `FL_DEFAULT` | first instance | Instance opened by plain `forms-launcher` |
| `FL_JAVA` | found automatically | Path to the Java 8 `java` binary |
| `FL_OWS_DIR` | `/opt/OpenWebStart` | OpenWebStart install folder |
| `FL_DOWNLOAD_DIRS` | Downloads and Desktop | Folders to watch for Forms downloads, separated by `:` |
| `FL_BROWSER` | `xdg-open` (your default browser) | Command used to open the EBS page, e.g. `firefox` |
| `FL_WAIT_TIMEOUT` | `300` | Seconds to wait for a Forms download |
| `FL_JAVA_OPTS` | (none) | Extra JVM options |
| `FL_DISABLE_ATK` | `yes` | Turns off the Java accessibility bridge that freezes Forms (see below) |
| `FL_EXIT_ON_CLOSE` | `yes` | Stops Java when the Forms session ends (see below) |
| `FL_LOG` | `~/.local/state/forms-launcher/forms.log` | Log of the last Forms session |

Every setting can also be given as an environment variable for a single run.
The environment wins over the file:

```sh
FL_DEFAULT=test forms-launcher
```

The config file is read, never executed. Only `~` and `$HOME` are expanded.

Do not put usernames or passwords in it. You log in through your browser as
usual, and forms-launcher never sees your credentials.

## Use

```sh
forms-launcher              # open the default instance, wait for Forms, start it
forms-launcher test         # same, for the instance named "test"
forms-launcher wait         # only wait for the next Forms download
forms-launcher last         # start the newest Forms download already on disk
forms-launcher run FILE     # start a specific downloaded file
forms-launcher list         # show configured instances
forms-launcher doctor       # check the installation
forms-launcher clean        # delete old Forms downloads
```

A typical session:

1. Run `forms-launcher`. Your browser opens the EBS login page.
2. Log in and open a form.
3. The browser downloads `frmservlet`. If it asks, choose **Keep** or **Save**.
4. Forms opens a few seconds later.

The first time you use a server, Java shows a **Security Warning** asking
whether to run the application from it. Check the server name, tick the
option to remember the decision, and click **Run**. Later sessions on that
server start without asking. If you do not tick it, a second warning can appear
while Forms is loading and leave you with an empty grey window.

You can also skip the terminal. The installer makes forms-launcher the
handler for Forms downloads, so clicking the download in your browser starts
Forms. In Chrome or Brave, click the menu next to the download and choose
**Always open files of this type** once, and every later download opens by
itself.

## How it works

Getting Forms to run well on Linux takes five fixes. forms-launcher applies
all of them every time.

**1. The browser check.** Each Forms download contains a `clientBrowser`
setting. The Forms client checks it against a list of browsers that only
includes Windows and macOS browsers, so on Linux it always fails with
*"Applet Parameter clientBrowser is not valid"*. The check is skipped when
the setting is missing, so forms-launcher removes that one line from the file
before starting it.

**2. The window that closes by itself.** OpenWebStart's own launcher shuts
Java down as soon as its engine hands control back. Normal Web Start
applications run in a separate process and are not affected, but Forms runs
inside the same process, so it closes three or four seconds after opening.
forms-launcher starts the OpenWebStart engine directly and skips that
launcher.

**3. The freeze on dialogs.** Some distributions, including Ubuntu and Linux
Mint, enable a Java accessibility bridge for screen readers by default. With
Forms, it deadlocks the moment a dialog opens (for example *View > Requests*):
the window stops responding and has to be killed. forms-launcher turns the
bridge off for Forms only. Set `FL_DISABLE_ATK=no` if you rely on a screen
reader.

**4. Single-use files.** Each Forms download carries one-time session tickets
that expire quickly. A reused or old file fails with a misleading
*"MalformedURLException: Illegal character in URL"*. forms-launcher always
waits for a fresh download, and starts each download only once even if both
the browser and the terminal pick it up.

**5. Java that keeps running after you close Forms.** When a Forms session
ends, some of its background threads keep running, so Java never exits. On
Windows, Oracle's own launcher force-quits Java at that point; the
OpenWebStart engine does not. Without a fix, every session you close leaves a
hidden Java process using 300 to 400 MB of memory. forms-launcher watches each
session it starts and stops Java a few seconds after the session ends. It
only acts once a session has actually connected, so a Java window showing an
error is never closed behind your back. Set `FL_EXIT_ON_CLOSE=no` to turn
this off.

## Limitations

**Java 8 only.** EBS 12.1 and 12.2 use the Forms 10g client, which calls Java
functions that were removed in Java 9. On Java 11, 17 or newer, Forms shows an
empty white window or nothing at all. This is a limit of Oracle's client and
applies on every operating system, not only Linux. Java 8 is still
maintained: OpenJDK 8 and Temurin 8 receive regular security updates.

**Not supported by Oracle.** Oracle supports EBS Forms clients on Windows and
macOS. Running them on Linux works well in practice, but if you open a
support request with Oracle, reproduce the problem on a supported client
first.

**Oracle Forms 12c and later are untested.** Standalone Oracle Forms
applications outside EBS may work, but they have not been tested, and newer
Forms releases ship their own launcher.

**OpenWebStart updates.** forms-launcher uses the OpenWebStart engine from
`/opt/OpenWebStart`. If a future OpenWebStart release moves or renames its
files, set `FL_OWS_DIR` or open an issue.

**Other limits.**
- Each Forms download works once and expires within minutes. Always open the
  form again in the browser instead of reusing an old file.
- Only x86_64 has been tested. ARM64 should work if your distribution has a
  Java 8 build for it.
- Speed depends mostly on the network and the EBS server, as on Windows. The
  first launch is slower because the Forms client is downloaded and cached.

## Troubleshooting

Start with:

```sh
forms-launcher doctor
```

It checks the config, Java 8, OpenWebStart, the browser handler and whether
each instance is reachable.

| What you see | Likely cause | What to do |
|---|---|---|
| `no instances configured` | `FL_INSTANCES` is not set | Add it to `~/.config/forms-launcher/config` |
| `Java 8 not found` | Java 8 is not installed, or is in an unusual place | Install it, or set `FL_JAVA` |
| `OpenWebStart not found` | OpenWebStart is missing or moved | Install it, or set `FL_OWS_DIR` |
| `... does not resolve` | The EBS server name is not known on this network | Connect to your VPN, or check the URL |
| `no Forms download within 300s` | The download went to another folder, or was blocked | Check the browser's download folder and add it to `FL_DOWNLOAD_DIRS` |
| `is not a JNLP file` | The session expired and the server sent a web page instead | Log in again and reopen the form |
| *Illegal character in URL* in the log | The file was already used or expired | Open the form again in the browser |
| *clientBrowser is not valid* | The file was opened by something other than forms-launcher | Open it with `forms-launcher run FILE` |
| Clicking the download opens a text editor | The `frmservlet` file-type rule is missing | Re-run `./install.sh --no-deps`, then check `forms-launcher doctor` |
| Download happens but no Forms window appears | Java is waiting for you to answer a **Security Warning**, which may have opened on another workspace or behind other windows | Check other workspaces or press Alt+Tab, then answer the prompt |
| Window closes after a few seconds | Opened with `javaws` or by double-clicking | Use forms-launcher |
| Window freezes on a dialog | Accessibility bridge active | Make sure `FL_DISABLE_ATK` is `yes` |
| White or empty window | Java newer than 8 | Use Java 8 (see Limitations) |
| Empty grey window after a second **Security Warning** | The first warning was accepted without remembering the decision | Close Forms, open the form again, and tick the option to remember the decision |
| `clean` keeps some files | A Forms session started from them is still running | Close that Forms window; Java stops a few seconds later and `clean` can remove the file |

The log of the last session is `~/.local/state/forms-launcher/forms.log`, and
the one before it is `forms.log.1`. To see only the Forms client's own
messages:

```sh
grep -v ITW-CORE ~/.local/state/forms-launcher/forms.log
```

These log lines are harmless and can be ignored:

- `Failed to parse property file .../deployment.properties` on first run
- `Unable to validate root ca cert`
- `Error while activating jars` or messages about `JarIndex`

For detailed Forms client logging, add this to your config:

```sh
FL_JAVA_OPTS="-DAFLOG_ENABLED=TRUE -DAFLOG_LEVEL=STATEMENT"
```

## Uninstall

```sh
./uninstall.sh            # keeps your config
./uninstall.sh --purge    # also deletes config and logs
```

Java 8 and OpenWebStart are left installed. Remove them with your package
manager if nothing else uses them. If the installer unpacked OpenWebStart
itself (Fedora, or Arch without an AUR helper), remove it with
`sudo rm -r /opt/OpenWebStart`.

## Development

The launcher is a single Bash script, `bin/forms-launcher`, with no
dependencies beyond coreutils, `grep`, `sed`, `flock` and `xdg-utils`.

Run the tests (no Java, OpenWebStart or network needed):

```sh
tests/run-tests.sh
```

CI runs ShellCheck and the tests on Ubuntu, Debian, Arch and Fedora.

Contributions are welcome, especially reports from distributions and EBS
versions not listed above. When reporting a problem, include the output of
`forms-launcher doctor` and the relevant part of the log. Remove session
tickets, server names and anything else private from logs before posting
them.

## Authors

- Arun Rawat ([@ArunRawat404](https://github.com/ArunRawat404))
- Sachin Aralapura ([@sachinaralapura](https://github.com/sachinaralapura))

Bug reports and pull requests are welcome at
[github.com/ArunRawat404/forms-launcher](https://github.com/ArunRawat404/forms-launcher).

## License

[MIT](LICENSE)

Oracle, Java and E-Business Suite are trademarks of Oracle and/or its
affiliates. This project is not affiliated with, endorsed by or supported by
Oracle. It contains no Oracle code; the Forms client is downloaded from your
own EBS server at run time.

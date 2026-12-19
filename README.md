# Scribble Protection

A shell script for the ChromeOS VT2 terminal that walks you through turning off hardware Write Protection (WP) on your Chromebook. It works on both **Cr50** and **Ti50** security chips, which is where the name comes from.

You run it, it tells you what to do next, and you follow along. It doesn't flip anything on its own.

## Quick start

Open VT2 with `Ctrl + Alt + F2` (the "forward" key on the top row, not F2). Log in as `chronos`, then run:

```bash
curl -LO https://raw.githubusercontent.com/skidinc/ScribbleProtection/main/ScribbleProtection.sh
sudo bash ScribbleProtection.sh
```

Or in one line:

```bash
sudo bash <(curl -fsSL https://raw.githubusercontent.com/skidinc/ScribbleProtection/main/ScribbleProtection.sh)
```

> Don't use `curl ... | sudo bash`. The script asks you questions, and piping it into bash eats the input.

## What you need

- A Chromebook in developer mode
- A working internet connection (Wi-Fi is fine in VT2)
- Physical access to the device
- A few minutes and a bit of patience

## Files

| File | Use it for |
| --- | --- |
| `ScribbleProtection.sh` | The main script, for ChromeOS (bash) |
| `ScribbleProtection.posix.sh` | Plain `sh` version, for testing on iSH |

## Testing outside ChromeOS

You can try the script on other systems to see how it behaves. It won't change anything on a non-Chromebook.

```bash
# Termux (Android)
bash ScribbleProtection.sh

# iSH (iOS)
sh ScribbleProtection.posix.sh
```

## Troubleshooting

**`curl: could not resolve host`**
You're not online. Connect to Wi-Fi from the normal ChromeOS UI first, then go back to VT2.

**`Permission denied`**
Run it with `sudo`, and call it with `bash` instead of `./`.

**`$'\r': command not found`**
The file has Windows line endings. Download it again straight from the raw link instead of copying it through another editor.

**Nothing happens on `Ctrl + Alt + F2`**
Your Chromebook needs to be in developer mode, and on some models the key combo is `Ctrl + Alt + Refresh`.

## Heads up

Changing write protection is a hardware-level change. Only do this on a device you own or have permission to modify. It can void your warranty, and a mistake can leave the device unbootable. Read each prompt before you continue, and back up anything you care about first.

This project isn't affiliated with Google.

## Contributing

Found a bug, or a Chromebook model where it behaves differently? Open an issue and include your board name and which chip it has (Cr50 or Ti50).
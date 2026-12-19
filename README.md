# Scribble Protection [W.I.P.]

A Work-In-Progress shell script for the ChromeOS VT2 terminal that walks you through turning off hardware Write Protection (WP) on your Chromebook. It works on both **Cr50** and **Ti50** security chips, which is where the name comes from.

This simple script flips all the switches that it can flip on its own, everything else it guides you through.

> [!NOTE]  
> This project is NOT affiliated with Google.
> 
## Requirments

- An unenrolled chromebook that natively has ChromeOS installed
- Developer Mode enabled
- A working internet connection (Wi-Fi or Ethernet)
- A brain

## Quick start

1. Login to your ChromeOS profile
2. Open Crosh with `Ctrl + Alt + T` and type `shell`
4. Now on the new Linux shell, open VT2 with `Ctrl + Alt + F2` (either "→" or "↻" on the top row, not actually "F2"). 
5. Log in as `chronos`
6. Run the below command line:
```bash
curl -LO https://raw.githubusercontent.com/skidinc/ScribbleProtection/main/ScribbleProtection.sh
sudo bash ScribbleProtection.sh
```

Or in one line:

```bash
sudo bash <(curl -fsSL https://raw.githubusercontent.com/skidinc/ScribbleProtection/main/ScribbleProtection.sh)
```

> Don't use `curl ... | sudo bash`. The script asks you questions, and piping it into bash eats the input.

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
You're not online. Connect to Wi-Fi or Ethernet from the normal ChromeOS UI first, then go back to VT2.

**`Permission denied`**
Run it with `sudo`, and call it with `bash` instead of `./`.

**`$'\r': command not found`**
The file has Windows line endings. Download it again straight from the raw link instead of copying it through another editor.

**Nothing happens on `Ctrl + Alt + F2`**
Your Chromebook needs to be in developer mode, sometimes you need to enter straight from the OOBE ("Welcome to your Chromebook" screen after powerwash).

## Contributing

Found a bug, or a Chromebook model where it behaves differently? Open an issue and include your board name, what Chromium and platform versions you are on, what kervner you are (ex: 0x00010008 = kervner 8), and which chip it has (Cr50 or Ti50).

#!/bin/bash
# Scribble Protection (SP)
# A ChromeOS VT2 helper that walks you through turning off hardware write
# protect (WP) on Cr50 and Ti50 Chromebooks.
#
# Run it from VT2:   sudo bash ScribbleProtection.sh
#
# Reference: ChromiumOS "Google Security Chip (GSC) Case Closed Debugging (CCD)"
# https://chromium.googlesource.com/chromiumos/platform/ec/+/gsc_utils/docs/case_closed_debugging_gsc.md
PATH=/bin:/sbin:/usr/bin:/usr/sbin

# ---------- colors (only when stdout is a terminal) ----------
if [ -t 1 ]; then
    BOLD=$'\033[1m'; DIM=$'\033[2m'; REV=$'\033[7m'; RST=$'\033[0m'
    RED=$'\033[31m'; GRN=$'\033[32m'; YEL=$'\033[33m'; CYN=$'\033[36m'
else
    BOLD=""; DIM=""; REV=""; RST=""; RED=""; GRN=""; YEL=""; CYN=""
fi

ok()      { printf '%s[  OK  ]%s %s\n' "$GRN" "$RST" "$1"; }
warn()    { printf '%s[ WARN ]%s %s\n' "$YEL" "$RST" "$1"; }
err()     { printf '%s[ FAIL ]%s %s\n' "$RED" "$RST" "$1"; }
info()    { printf '%s[ INFO ]%s %s\n' "$CYN" "$RST" "$1"; }
sep()     { printf '%58s\n' '' | tr ' ' '-'; }
nl()      { printf '\n'; }
pause()   { printf '\n[enter to continue] '; read -r _ || true; }
confirm() {
    printf '%s [y/N]: ' "$1"
    read -r _a || return 1
    [ "$_a" = "y" ] || [ "$_a" = "Y" ]
}

# ---------- sanity checks ----------
if [ "$(id -u)" -ne 0 ]; then
    err "Please run as root:  sudo bash $0"
    exit 1
fi
if [ ! -t 0 ] || [ ! -t 1 ]; then
    err "This needs an interactive terminal. Download it first, then run it from VT2 (don't pipe it into bash)."
    exit 1
fi

# ---------- terminal state: always put it back ----------
STTY_ORIG=$(stty -g 2>/dev/null)
restore_tty() {
    if [ -n "$STTY_ORIG" ]; then stty "$STTY_ORIG" 2>/dev/null; else stty sane 2>/dev/null; fi
    printf '\033[?25h'
}
trap restore_tty EXIT
trap 'exit 130' INT TERM

# ---------- screen helpers ----------
step_header() {
    clear
    printf '%s' "$CYN"
    cat <<'LOGO'
  ____  ____
 / ___||  _ \
 \___ \| |_) |
  ___) |  __/
 |____/|_|
LOGO
    printf '%s' "$RST"
    printf '  Scribble Protection  |  WP Assistant\n'
    sep
    if [ -n "$1" ]; then
        printf '\n  %s%s%s\n\n' "$BOLD" "$1" "$RST"
        sep
        nl
    fi
}

# Arrow-key menu. Result goes in ARROW_RESULT (0-based index, -1 = back/quit).
arrow_menu() {
    local _title="$1"; shift
    local _items=("$@")
    local _n=$#
    local _sel=0 _key _esc _br _i

    printf '\033[?25l'
    stty -echo -icanon min 1 time 0 2>/dev/null

    while true; do
        step_header "$_title"
        printf '  %sarrows or j/k to move, enter to select, q to go back%s\n\n' "$DIM" "$RST"
        for ((_i = 0; _i < _n; _i++)); do
            if [ "$_i" -eq "$_sel" ]; then
                printf '  %s> %-50s%s\n' "$REV" "${_items[_i]}" "$RST"
            else
                printf '    %-50s\n' "${_items[_i]}"
            fi
        done
        nl

        IFS= read -r -s -n1 _key || { _sel=-1; break; }
        case "$_key" in
            $'\033')
                _esc=""; _br=""
                IFS= read -r -s -n1 -t 0.05 _esc || true
                if [ "$_esc" = "[" ]; then
                    IFS= read -r -s -n1 -t 0.05 _br || true
                    case "$_br" in
                        A) _sel=$(( (_sel + _n - 1) % _n )) ;;
                        B) _sel=$(( (_sel + 1) % _n )) ;;
                    esac
                else
                    _sel=-1; break          # bare Esc = back
                fi
                ;;
            k) _sel=$(( (_sel + _n - 1) % _n )) ;;
            j) _sel=$(( (_sel + 1) % _n )) ;;
            q|Q) _sel=-1; break ;;
            "") break ;;                    # Enter
        esac
    done

    restore_tty
    ARROW_RESULT=$_sel
}

# ---------- GSC / WP helpers ----------
have_gsctool() { command -v gsctool >/dev/null 2>&1; }

check_wp() { crossystem wpsw_cur 2>/dev/null; }

wp_report() {
    local _wp
    _wp=$(check_wp)
    case "$_wp" in
        0) ok "wpsw_cur=0  hardware WP is OFF" ;;
        1) warn "wpsw_cur=1  hardware WP is ON" ;;
        *) warn "wpsw_cur unreadable (crossystem gave: '${_wp}')" ;;
    esac
}

devmode_check() {
    local _t
    _t=$(crossystem mainfw_type 2>/dev/null)
    if [ "$_t" = "developer" ]; then
        ok "firmware reports developer mode"
    elif [ -n "$_t" ]; then
        warn "mainfw_type=$_t - CCD open needs developer mode"
    fi
}

# Run a command directly on the terminal (no pipes, so prompts show up live).
run_cmd() {
    local _rc
    printf '\n  $ %s\n\n' "$*"
    "$@"
    _rc=$?
    nl
    if [ "$_rc" -eq 0 ]; then ok "exited 0"; else warn "exited $_rc"; fi
}

offer() {
    have_gsctool || { warn "gsctool not found"; return; }
    if confirm "Run: $*  ?"; then run_cmd "$@"; fi
}

# Chip detection. Cr50 = "H1", Ti50 = "DT" or "NT" in the device line of
# "gsctool -a -f". Falls back to the RW version number.
#   Cr50: 0.3.x - 0.6.x     Ti50: 0.23.x 0.24.x 0.33.x 0.34.x
detect_gsc() {
    local _r="unknown" _out _dev _h=0 _t=0
    if have_gsctool; then
        _out=$(gsctool -a -f 2>/dev/null)
        _dev=$(printf '%s\n' "$_out" | grep -i '^ *device:' | head -n 1)
        printf '%s' "$_dev" | grep -qE '(^|[^A-Za-z0-9])H1([^A-Za-z0-9]|$)' && _h=1
        printf '%s' "$_dev" | grep -qE '(^|[^A-Za-z0-9])(DT|NT)([^A-Za-z0-9]|$)' && _t=1
        if [ "$_h" -eq 1 ] && [ "$_t" -eq 0 ]; then
            _r="cr50"
        elif [ "$_t" -eq 1 ] && [ "$_h" -eq 0 ]; then
            _r="ti50"
        else
            if printf '%s\n' "$_out" | grep 'RW' | grep -qE '0\.(23|24|33|34)\.'; then
                _r="ti50"
            elif printf '%s\n' "$_out" | grep 'RW' | grep -qE '0\.[3-6]\.'; then
                _r="cr50"
            fi
        fi
    fi
    echo "$_r"
}

# ---------- Cr50 screens ----------
cr50_battery_disconnect() {
    step_header "CR50 - Battery Disconnect"
    cat <<'EOF'
  Cr50 follows battery presence for WP by default, so with the
  battery unplugged, hardware WP drops to off.

  1. Shut down fully (hold power until it is dead).
  2. Open the bottom cover.
  3. Disconnect the battery connector. Pull straight up,
     don't yank the wires.
  4. Plug in AC power and boot to VT2.
  5. Check:   crossystem wpsw_cur      (0 = WP off)

  Only works while GSC is set to follow_batt_pres. If it was
  set to "enabled", WP stays on without a battery.
  Boards with a WP screw (Bob, Chromeboxes) also need it removed.
EOF
    nl
    sep
    nl
    warn "Do all flash work before reconnecting the battery."
    nl
    wp_report
    pause
}

cr50_ccd_suzyq() {
    step_header "CR50 - CCD via SuzyQ"
    cat <<'EOF'
  Needs a SuzyQable and a second machine.

  1. Plug the SuzyQ into the Chromebook's debug USB-C port
     (varies by board) and into the host.
  2. On the host:   ls /dev/ttyUSB*
     The GSC, AP and EC consoles each get a ttyUSB device. The
     order can vary. GSC is normally the lowest one. If you get
     no prompt, try the next.
  3. minicom -D /dev/ttyUSB0 -b 115200
  4. In the GSC console:   ccd      (check state)
  5. On the Chromebook (dev mode on):   gsctool -a -o
     Press the power button when asked (within 5 minutes).
     If the device can't boot but the battery is out,
     "ccd open" from the GSC console also works.
  6. Once Open, in the GSC console:
       wp disable atboot     persists across GSC reboots
       wp disable            until GSC reboots or loses power
  7. On the Chromebook:   crossystem wpsw_cur     (0 = WP off)
EOF
    nl
    sep
    nl
    warn "Open state is lost if GSC reboots, power is lost or the battery is removed."
    warn "'ccd reset factory' opens everything AND permanently disables WP."
    pause
}

cr50_ccd_gsctool() {
    step_header "CR50 - CCD via gsctool"
    cat <<'EOF'
  Opens CCD from the Chromebook itself. No cable needed.

  1. gsctool -a -I          check CCD state
  2. gsctool -a -o          start the open
  3. Press the power button each time it asks (5 minute window).
     The device reboots after the last press.
  4. Re-enter recovery and developer mode (see warning).
  5. gsctool -a -w          show the WP state
  6. To turn WP off: use the SuzyQ console (wp disable atboot)
     or the battery method.
  7. crossystem wpsw_cur    (0 = WP off)
EOF
    nl
    sep
    nl
    warn "Needs REAL developer mode (a GBB flag won't work)."
    warn "Opening CCD makes GSC forget dev mode. After the reboot you may"
    warn "see 'OS image invalid' or a bootloop: use recovery, re-enable dev mode."
    nl
    wp_report
    devmode_check
    nl
    offer gsctool -a -o
    pause
}

cr50_status() {
    step_header "WP Status"
    wp_report
    if have_gsctool; then
        nl
        info "gsctool -a -w"
        gsctool -a -w 2>&1 | sed 's/^/  /'
        nl
        info "gsctool -a -I"
        gsctool -a -I 2>&1 | sed 's/^/  /'
    else
        warn "gsctool not found"
    fi
    pause
}

menu_cr50() {
    while true; do
        arrow_menu "CR50 - WP Method" \
            "Battery disconnect" \
            "CCD via SuzyQ (needs 2nd machine + cable)" \
            "CCD via gsctool" \
            "Check WP status" \
            "Back"
        case "$ARROW_RESULT" in
            0) cr50_battery_disconnect ;;
            1) cr50_ccd_suzyq ;;
            2) cr50_ccd_gsctool ;;
            3) cr50_status ;;
            4|-1) return ;;
        esac
    done
}

# ---------- Ti50 screens ----------
ti50_ccd_gsctool() {
    step_header "TI50 - CCD via gsctool"
    cat <<'EOF'
  Ti50 forces WP on and ignores WP changes until AllowUnverifiedRo
  is set to Always. After that it follows battery presence.

  1. gsctool -a -o                          open CCD (5 min window)
     Press power when asked. The device reboots at the end.
  2. Re-enter recovery and dev mode (see warning).
  3. gsctool -a -I AllowUnverifiedRo:Always   (tap power when asked)
  4. gsctool -a -w                          expect "at boot: follow_batt_pres"
  5. gsctool -a -w follow_batt_pres         apply it right now
  6. Disconnect the battery (WP now follows it), or use the SuzyQ
     console:  wp disable atboot
  7. crossystem wpsw_cur                    (0 = WP off)
EOF
    nl
    sep
    nl
    warn "Opening CCD makes GSC forget dev mode: expect 'OS image invalid'"
    warn "or a bootloop until you redo recovery + dev mode."
    nl
    wp_report
    devmode_check
    nl
    offer gsctool -a -o
    offer gsctool -a -I AllowUnverifiedRo:Always
    offer gsctool -a -w follow_batt_pres
    pause
}

ti50_ccd_suzyq() {
    step_header "TI50 - CCD via SuzyQ"
    cat <<'EOF'
  Same cable and port as Cr50.

  1. Plug the SuzyQ into the debug USB-C port and into the host.
  2. On the host:   ls /dev/ttyUSB*
     GSC, AP, EC (and FPMCU on Ti50) each get a ttyUSB device.
     GSC is normally the lowest one. If no prompt, try the next.
  3. minicom -D /dev/ttyUSB0 -b 115200
  4. Open CCD from the Chromebook:   gsctool -a -o
  5. In the GSC console, in this order:
       ccd set AllowUnverifiedRo Always
       wp disable atboot
     (WP changes are ignored until AllowUnverifiedRo is Always.)
  6. On the Chromebook:   crossystem wpsw_cur     (0 = WP off)
EOF
    nl
    sep
    pause
}

ti50_verify() {
    step_header "TI50 - Verify State"
    wp_report
    if have_gsctool; then
        nl
        info "gsctool -a -w"
        gsctool -a -w 2>&1 | sed 's/^/  /'
        nl
        info "gsctool -a -I"
        gsctool -a -I 2>&1 | sed 's/^/  /'
        nl
        info "gsctool -a -f"
        gsctool -a -f 2>&1 | sed 's/^/  /'
    else
        warn "gsctool not found"
    fi
    pause
}

ti50_vs_cr50() {
    step_header "TI50 vs CR50"
    printf '  %-26s %s\n' "gsctool device line" "Cr50 = H1    Ti50 = DT or NT"
    printf '  %-26s %s\n' "Version (RW)" "Cr50 0.3-0.6.x   Ti50 0.23/0.24/0.33/0.34.x"
    printf '  %-26s %s\n' "WP at boot (default)" "Cr50 follow_batt_pres   Ti50 forced enabled"
    printf '  %-26s %s\n' "Battery disconnect" "Cr50 works   Ti50 only after AllowUnverifiedRo"
    printf '  %-26s %s\n' "CCD open" "same: gsctool -a -o, several power presses"
    printf '  %-26s %s\n' "After CCD open" "device reboots, dev mode is forgotten"
    printf '  %-26s %s\n' "Extra console" "Ti50 has an FPMCU console"
    printf '  %-26s %s\n' "SuzyQ" "same cable, same port"
    nl
    sep
    pause
}

menu_ti50() {
    while true; do
        arrow_menu "TI50 - WP Method" \
            "CCD via gsctool" \
            "CCD via SuzyQ (needs 2nd machine + SuzyQable)" \
            "Verify CCD + WP state" \
            "TI50 vs CR50 differences" \
            "Back"
        case "$ARROW_RESULT" in
            0) ti50_ccd_gsctool ;;
            1) ti50_ccd_suzyq ;;
            2) ti50_verify ;;
            3) ti50_vs_cr50 ;;
            4|-1) return ;;
        esac
    done
}

# ---------- startup + main menu ----------
GSC_TYPE=""

startup_detect() {
    step_header "Detecting GSC..."
    GSC_TYPE=$(detect_gsc)
    case "$GSC_TYPE" in
        cr50) ok "Cr50 (H1)" ;;
        ti50) ok "Ti50" ;;
        *)    warn "GSC not detected - you'll pick manually" ;;
    esac
    nl
    wp_report
    devmode_check
    pause
}

main() {
    startup_detect
    while true; do
        if [ "$GSC_TYPE" = "cr50" ]; then
            arrow_menu "Scribble Protection  [CR50]" \
                "CR50 write-protect methods" \
                "Exit"
            case "$ARROW_RESULT" in
                0) menu_cr50 ;;
                1|-1) break ;;
            esac
        elif [ "$GSC_TYPE" = "ti50" ]; then
            arrow_menu "Scribble Protection  [TI50]" \
                "TI50 write-protect methods" \
                "Exit"
            case "$ARROW_RESULT" in
                0) menu_ti50 ;;
                1|-1) break ;;
            esac
        else
            arrow_menu "Scribble Protection  [select chip]" \
                "CR50" \
                "TI50" \
                "Exit"
            case "$ARROW_RESULT" in
                0) GSC_TYPE="cr50"; menu_cr50 ;;
                1) GSC_TYPE="ti50"; menu_ti50 ;;
                2|-1) break ;;
            esac
        fi
    done
    clear
}

main

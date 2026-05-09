#!/bin/bash

# ─────────────────────────────────────────────
#  File Permission Manager
#  Navigate with arrow keys, ESC to exit
# ─────────────────────────────────────────────

# Colors & styles
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
CYAN='\033[0;36m'
BOLD='\033[1m'
DIM='\033[2m'
RESET='\033[0m'

# ── Helpers ──────────────────────────────────

clear_screen() { clear; }

print_header() {
    echo -e "${CYAN}${BOLD}"
    echo "  ╔══════════════════════════════════════╗"
    echo "  ║       FILE PERMISSION MANAGER        ║"
    echo "  ╚══════════════════════════════════════╝"
    echo -e "${RESET}"
}

print_file_info() {
    local file="$1"
    local perms owner group size
    perms=$(stat -c "%A" "$file" 2>/dev/null)
    owner=$(stat -c "%U" "$file" 2>/dev/null)
    group=$(stat -c "%G" "$file" 2>/dev/null)
    size=$(stat -c "%s" "$file" 2>/dev/null)

    echo -e "  ${BOLD}File  :${RESET} ${CYAN}$file${RESET}"
    echo -e "  ${BOLD}Perms :${RESET} ${YELLOW}$perms${RESET}"
    echo -e "  ${BOLD}Owner :${RESET} $owner  ${DIM}(group: $group)${RESET}"
    echo -e "  ${BOLD}Size  :${RESET} ${size} bytes"
    echo ""
}

# Check which permissions the current user is missing
check_missing_permissions() {
    local file="$1"
    local missing=()

    [ ! -r "$file" ] && missing+=("read")
    [ ! -w "$file" ] && missing+=("write")
    [ ! -x "$file" ] && missing+=("execute")

    echo "${missing[@]}"
}

# ── ESC-aware read_key ────────────────────────
read_key() {
    local key
    IFS= read -rsn1 key
    if [[ "$key" == $'\x1b' ]]; then
        local extra
        IFS= read -rsn2 -t 0.1 extra 2>/dev/null
        if [[ -z "$extra" ]]; then
            echo "ESC"
        else
            case "$extra" in
                '[A') echo "UP"   ;;
                '[B') echo "DOWN" ;;
                *)    echo ""     ;;
            esac
        fi
    elif [[ "$key" == "" || "$key" == $'\n' ]]; then
        echo "ENTER"
    else
        echo "$key"
    fi
}

# ── Interactive menu ──────────────────────────
show_menu() {
    local file="$1"
    local -a options=("$@")
    shift  # remove file from args
    local -a menu_items=("$@")

    local selected=0
    local total=${#menu_items[@]}

    while true; do
        clear_screen
        print_header
        print_file_info "$file"

        echo -e "  ${BOLD}Select a permission to change:${RESET}"
        echo -e "  ${DIM}↑↓ navigate · Enter select · ESC exit${RESET}"
        echo ""

        for i in "${!menu_items[@]}"; do
            if [[ $i -eq $selected ]]; then
                echo -e "  ${CYAN}${BOLD}▶  ${menu_items[$i]}${RESET}"
            else
                echo -e "     ${DIM}${menu_items[$i]}${RESET}"
            fi
        done

        echo ""

        local key
        key=$(read_key)

        case "$key" in
            ESC)  return 255 ;;
            UP)   (( selected = (selected - 1 + total) % total )) ;;
            DOWN) (( selected = (selected + 1) % total )) ;;
            ENTER) return "$selected" ;;
        esac
    done
}

# ── Apply chmod and show result ───────────────
apply_permission() {
    local file="$1"
    local mode="$2"
    local label="$3"

    local missing
    missing=$(check_missing_permissions "$file")

    # Check if user can write to the file or is root
    if [[ $EUID -ne 0 && ! -w "$file" ]]; then
        echo ""
        echo -e "  ${RED}${BOLD}✖  Permission denied!${RESET}"
        echo -e "  You are missing ${YELLOW}write${RESET} permission on this file."
        echo -e "  ${DIM}Hint: run the script as root, or use sudo chmod${RESET}"
        echo ""
        echo -e "  Press any key to go back..."
        read -rsn1
        return
    fi

    if chmod "$mode" "$file" 2>/dev/null; then
        echo ""
        echo -e "  ${GREEN}${BOLD}✔  $label applied successfully!${RESET}"
        echo -e "  New permissions: ${YELLOW}$(stat -c '%A' "$file")${RESET}"
    else
        echo ""
        echo -e "  ${RED}${BOLD}✖  Failed to apply permissions.${RESET}"
        if [[ -n "$missing" ]]; then
            echo -e "  You are missing: ${YELLOW}$missing${RESET} permission(s)."
        fi
    fi

    echo ""
    echo -e "  Press any key to continue..."
    read -rsn1
}

# ── Custom octal input ────────────────────────
custom_permission() {
    local file="$1"
    clear_screen
    print_header
    print_file_info "$file"

    echo -e "  ${BOLD}Enter octal permission (e.g. 755, 644, 600):${RESET}"
    echo -e "  ${DIM}Press ESC then Enter to cancel${RESET}"
    echo ""
    echo -n "  > "
    read -r input

    if [[ "$input" == $'\x1b' || -z "$input" ]]; then
        return
    fi

    if [[ ! "$input" =~ ^[0-7]{3,4}$ ]]; then
        echo -e "\n  ${RED}Invalid format. Use 3–4 octal digits (e.g. 755).${RESET}"
        sleep 2
        return
    fi

    apply_permission "$file" "$input" "Permission $input"
}

# ── Main ──────────────────────────────────────
main() {
    clear_screen
    print_header

    # ── Step 1: Ask for filename ──────────────
    echo -e "  ${BOLD}Enter the file path:${RESET}"
    echo -e "  ${DIM}Press ESC then Enter to quit${RESET}"
    echo ""
    echo -n "  > "
    read -r filepath

    # Check for ESC embedded in input
    if [[ "$filepath" == $'\x1b' || -z "$filepath" ]]; then
        echo -e "\n  ${DIM}Exiting. Goodbye!${RESET}\n"
        exit 0
    fi

    # ── Step 2: Validate file ─────────────────
    if [[ ! -e "$filepath" ]]; then
        echo ""
        echo -e "  ${RED}${BOLD}✖  File not found:${RESET} $filepath"
        echo -e "  ${DIM}Check the path and try again.${RESET}"
        echo ""
        exit 1
    fi

    # ── Step 3: Warn about missing permissions ─
    missing=$(check_missing_permissions "$filepath")
    if [[ -n "$missing" ]]; then
        clear_screen
        print_header
        print_file_info "$filepath"
        echo -e "  ${YELLOW}${BOLD}⚠  Warning:${RESET} You are missing the following permissions on this file:"
        for perm in $missing; do
            echo -e "     ${RED}•${RESET} ${BOLD}$perm${RESET}"
        done
        echo ""
        echo -e "  ${DIM}Some operations may fail unless you run as root.${RESET}"
        echo ""
        echo -e "  Press any key to continue anyway, or ESC to exit..."
        key=$(read_key)
        [[ "$key" == "ESC" ]] && { echo -e "\n  ${DIM}Exiting. Goodbye!${RESET}\n"; exit 0; }
    fi

    # ── Step 4: Menu loop ─────────────────────
    local menu_options=(
        "755  →  rwxr-xr-x  (standard executable / directory)"
        "644  →  rw-r--r--  (standard file, owner can write)"
        "600  →  rw-------  (private file)"
        "777  →  rwxrwxrwx  (full access for all — use carefully)"
        "400  →  r--------  (read-only, owner only)"
        "000  →  ---------  (no permissions)"
        "Custom  →  enter your own octal value"
        "Exit"
    )

    while true; do
        show_menu "$filepath" "${menu_options[@]}"
        choice=$?

        if [[ $choice -eq 255 ]]; then
            echo -e "\n  ${DIM}Exiting. Goodbye!${RESET}\n"
            exit 0
        fi

        case $choice in
            0) apply_permission "$filepath" "755" "755 (rwxr-xr-x)" ;;
            1) apply_permission "$filepath" "644" "644 (rw-r--r--)" ;;
            2) apply_permission "$filepath" "600" "600 (rw-------)" ;;
            3) apply_permission "$filepath" "777" "777 (rwxrwxrwx)" ;;
            4) apply_permission "$filepath" "400" "400 (r--------)" ;;
            5) apply_permission "$filepath" "000" "000 (---------)" ;;
            6) custom_permission "$filepath" ;;
            7)
                echo -e "\n  ${DIM}Exiting. Goodbye!${RESET}\n"
                exit 0
                ;;
        esac
    done
}

main#!/bin/bash

# ─────────────────────────────────────────────
#  File Permission Manager
#  Navigate with arrow keys, ESC to exit
# ─────────────────────────────────────────────

# Colors & styles
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
CYAN='\033[0;36m'
BOLD='\033[1m'
DIM='\033[2m'
RESET='\033[0m'

# ── Helpers ──────────────────────────────────

clear_screen() { clear; }

print_header() {
    echo -e "${CYAN}${BOLD}"
    echo "  ╔══════════════════════════════════════╗"
    echo "  ║       FILE PERMISSION MANAGER        ║"
    echo "  ╚══════════════════════════════════════╝"
    echo -e "${RESET}"
}

print_file_info() {
    local file="$1"
    local perms owner group size
    perms=$(stat -c "%A" "$file" 2>/dev/null)
    owner=$(stat -c "%U" "$file" 2>/dev/null)
    group=$(stat -c "%G" "$file" 2>/dev/null)
    size=$(stat -c "%s" "$file" 2>/dev/null)

    echo -e "  ${BOLD}File  :${RESET} ${CYAN}$file${RESET}"
    echo -e "  ${BOLD}Perms :${RESET} ${YELLOW}$perms${RESET}"
    echo -e "  ${BOLD}Owner :${RESET} $owner  ${DIM}(group: $group)${RESET}"
    echo -e "  ${BOLD}Size  :${RESET} ${size} bytes"
    echo ""
}

# Check which permissions the current user is missing
check_missing_permissions() {
    local file="$1"
    local missing=()

    [ ! -r "$file" ] && missing+=("read")
    [ ! -w "$file" ] && missing+=("write")
    [ ! -x "$file" ] && missing+=("execute")

    echo "${missing[@]}"
}

# ── ESC-aware read_key ────────────────────────
read_key() {
    local key
    IFS= read -rsn1 key
    if [[ "$key" == $'\x1b' ]]; then
        local extra
        IFS= read -rsn2 -t 0.1 extra 2>/dev/null
        if [[ -z "$extra" ]]; then
            echo "ESC"
        else
            case "$extra" in
                '[A') echo "UP"   ;;
                '[B') echo "DOWN" ;;
                *)    echo ""     ;;
            esac
        fi
    elif [[ "$key" == "" || "$key" == $'\n' ]]; then
        echo "ENTER"
    else
        echo "$key"
    fi
}

# ── Interactive menu ──────────────────────────
show_menu() {
    local file="$1"
    local -a options=("$@")
    shift  # remove file from args
    local -a menu_items=("$@")

    local selected=0
    local total=${#menu_items[@]}

    while true; do
        clear_screen
        print_header
        print_file_info "$file"

        echo -e "  ${BOLD}Select a permission to change:${RESET}"
        echo -e "  ${DIM}↑↓ navigate · Enter select · ESC exit${RESET}"
        echo ""

        for i in "${!menu_items[@]}"; do
            if [[ $i -eq $selected ]]; then
                echo -e "  ${CYAN}${BOLD}▶  ${menu_items[$i]}${RESET}"
            else
                echo -e "     ${DIM}${menu_items[$i]}${RESET}"
            fi
        done

        echo ""

        local key
        key=$(read_key)

        case "$key" in
            ESC)  return 255 ;;
            UP)   (( selected = (selected - 1 + total) % total )) ;;
            DOWN) (( selected = (selected + 1) % total )) ;;
            ENTER) return "$selected" ;;
        esac
    done
}

# ── Apply chmod and show result ───────────────
apply_permission() {
    local file="$1"
    local mode="$2"
    local label="$3"

    local missing
    missing=$(check_missing_permissions "$file")

    # Check if user can write to the file or is root
    if [[ $EUID -ne 0 && ! -w "$file" ]]; then
        echo ""
        echo -e "  ${RED}${BOLD}✖  Permission denied!${RESET}"
        echo -e "  You are missing ${YELLOW}write${RESET} permission on this file."
        echo -e "  ${DIM}Hint: run the script as root, or use sudo chmod${RESET}"
        echo ""
        echo -e "  Press any key to go back..."
        read -rsn1
        return
    fi

    if chmod "$mode" "$file" 2>/dev/null; then
        echo ""
        echo -e "  ${GREEN}${BOLD}✔  $label applied successfully!${RESET}"
        echo -e "  New permissions: ${YELLOW}$(stat -c '%A' "$file")${RESET}"
    else
        echo ""
        echo -e "  ${RED}${BOLD}✖  Failed to apply permissions.${RESET}"
        if [[ -n "$missing" ]]; then
            echo -e "  You are missing: ${YELLOW}$missing${RESET} permission(s)."
        fi
    fi

    echo ""
    echo -e "  Press any key to continue..."
    read -rsn1
}

# ── Custom octal input ────────────────────────
custom_permission() {
    local file="$1"
    clear_screen
    print_header
    print_file_info "$file"

    echo -e "  ${BOLD}Enter octal permission (e.g. 755, 644, 600):${RESET}"
    echo -e "  ${DIM}Press ESC then Enter to cancel${RESET}"
    echo ""
    echo -n "  > "
    read -r input

    if [[ "$input" == $'\x1b' || -z "$input" ]]; then
        return
    fi

    if [[ ! "$input" =~ ^[0-7]{3,4}$ ]]; then
        echo -e "\n  ${RED}Invalid format. Use 3–4 octal digits (e.g. 755).${RESET}"
        sleep 2
        return
    fi

    apply_permission "$file" "$input" "Permission $input"
}

# ── Main ──────────────────────────────────────
main() {
    clear_screen
    print_header

    # ── Step 1: Ask for filename ──────────────
    echo -e "  ${BOLD}Enter the file path:${RESET}"
    echo -e "  ${DIM}Press ESC then Enter to quit${RESET}"
    echo ""
    echo -n "  > "
    read -r filepath

    # Check for ESC embedded in input
    if [[ "$filepath" == $'\x1b' || -z "$filepath" ]]; then
        echo -e "\n  ${DIM}Exiting. Goodbye!${RESET}\n"
        exit 0
    fi

    # ── Step 2: Validate file ─────────────────
    if [[ ! -e "$filepath" ]]; then
        echo ""
        echo -e "  ${RED}${BOLD}✖  File not found:${RESET} $filepath"
        echo -e "  ${DIM}Check the path and try again.${RESET}"
        echo ""
        exit 1
    fi

    # ── Step 3: Warn about missing permissions ─
    missing=$(check_missing_permissions "$filepath")
    if [[ -n "$missing" ]]; then
        clear_screen
        print_header
        print_file_info "$filepath"
        echo -e "  ${YELLOW}${BOLD}⚠  Warning:${RESET} You are missing the following permissions on this file:"
        for perm in $missing; do
            echo -e "     ${RED}•${RESET} ${BOLD}$perm${RESET}"
        done
        echo ""
        echo -e "  ${DIM}Some operations may fail unless you run as root.${RESET}"
        echo ""
        echo -e "  Press any key to continue anyway, or ESC to exit..."
        key=$(read_key)
        [[ "$key" == "ESC" ]] && { echo -e "\n  ${DIM}Exiting. Goodbye!${RESET}\n"; exit 0; }
    fi

    # ── Step 4: Menu loop ─────────────────────
    local menu_options=(
        "755  →  rwxr-xr-x  (standard executable / directory)"
        "644  →  rw-r--r--  (standard file, owner can write)"
        "600  →  rw-------  (private file)"
        "777  →  rwxrwxrwx  (full access for all — use carefully)"
        "400  →  r--------  (read-only, owner only)"
        "000  →  ---------  (no permissions)"
        "Custom  →  enter your own octal value"
        "Exit"
    )

    while true; do
        show_menu "$filepath" "${menu_options[@]}"
        choice=$?

        if [[ $choice -eq 255 ]]; then
            echo -e "\n  ${DIM}Exiting. Goodbye!${RESET}\n"
            exit 0
        fi

        case $choice in
            0) apply_permission "$filepath" "755" "755 (rwxr-xr-x)" ;;
            1) apply_permission "$filepath" "644" "644 (rw-r--r--)" ;;
            2) apply_permission "$filepath" "600" "600 (rw-------)" ;;
            3) apply_permission "$filepath" "777" "777 (rwxrwxrwx)" ;;
            4) apply_permission "$filepath" "400" "400 (r--------)" ;;
            5) apply_permission "$filepath" "000" "000 (---------)" ;;
            6) custom_permission "$filepath" ;;
            7)
                echo -e "\n  ${DIM}Exiting. Goodbye!${RESET}\n"
                exit 0
                ;;
        esac
    done
}

main#!/bin/bash

# ─────────────────────────────────────────────
#  File Permission Manager
#  Navigate with arrow keys, ESC to exit
# ─────────────────────────────────────────────

# Colors & styles
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
CYAN='\033[0;36m'
BOLD='\033[1m'
DIM='\033[2m'
RESET='\033[0m'

# ── Helpers ──────────────────────────────────

clear_screen() { clear; }

print_header() {
    echo -e "${CYAN}${BOLD}"
    echo "  ╔══════════════════════════════════════╗"
    echo "  ║       FILE PERMISSION MANAGER        ║"
    echo "  ╚══════════════════════════════════════╝"
    echo -e "${RESET}"
}

print_file_info() {
    local file="$1"
    local perms owner group size
    perms=$(stat -c "%A" "$file" 2>/dev/null)
    owner=$(stat -c "%U" "$file" 2>/dev/null)
    group=$(stat -c "%G" "$file" 2>/dev/null)
    size=$(stat -c "%s" "$file" 2>/dev/null)

    echo -e "  ${BOLD}File  :${RESET} ${CYAN}$file${RESET}"
    echo -e "  ${BOLD}Perms :${RESET} ${YELLOW}$perms${RESET}"
    echo -e "  ${BOLD}Owner :${RESET} $owner  ${DIM}(group: $group)${RESET}"
    echo -e "  ${BOLD}Size  :${RESET} ${size} bytes"
    echo ""
}

# Check which permissions the current user is missing
check_missing_permissions() {
    local file="$1"
    local missing=()

    [ ! -r "$file" ] && missing+=("read")
    [ ! -w "$file" ] && missing+=("write")
    [ ! -x "$file" ] && missing+=("execute")

    echo "${missing[@]}"
}

# ── ESC-aware read_key ────────────────────────
read_key() {
    local key
    IFS= read -rsn1 key
    if [[ "$key" == $'\x1b' ]]; then
        local extra
        IFS= read -rsn2 -t 0.1 extra 2>/dev/null
        if [[ -z "$extra" ]]; then
            echo "ESC"
        else
            case "$extra" in
                '[A') echo "UP"   ;;
                '[B') echo "DOWN" ;;
                *)    echo ""     ;;
            esac
        fi
    elif [[ "$key" == "" || "$key" == $'\n' ]]; then
        echo "ENTER"
    else
        echo "$key"
    fi
}

# ── Interactive menu ──────────────────────────
show_menu() {
    local file="$1"
    local -a options=("$@")
    shift  # remove file from args
    local -a menu_items=("$@")

    local selected=0
    local total=${#menu_items[@]}

    while true; do
        clear_screen
        print_header
        print_file_info "$file"

        echo -e "  ${BOLD}Select a permission to change:${RESET}"
        echo -e "  ${DIM}↑↓ navigate · Enter select · ESC exit${RESET}"
        echo ""

        for i in "${!menu_items[@]}"; do
            if [[ $i -eq $selected ]]; then
                echo -e "  ${CYAN}${BOLD}▶  ${menu_items[$i]}${RESET}"
            else
                echo -e "     ${DIM}${menu_items[$i]}${RESET}"
            fi
        done

        echo ""

        local key
        key=$(read_key)

        case "$key" in
            ESC)  return 255 ;;
            UP)   (( selected = (selected - 1 + total) % total )) ;;
            DOWN) (( selected = (selected + 1) % total )) ;;
            ENTER) return "$selected" ;;
        esac
    done
}

# ── Apply chmod and show result ───────────────
apply_permission() {
    local file="$1"
    local mode="$2"
    local label="$3"

    local missing
    missing=$(check_missing_permissions "$file")

    # Check if user can write to the file or is root
    if [[ $EUID -ne 0 && ! -w "$file" ]]; then
        echo ""
        echo -e "  ${RED}${BOLD}✖  Permission denied!${RESET}"
        echo -e "  You are missing ${YELLOW}write${RESET} permission on this file."
        echo -e "  ${DIM}Hint: run the script as root, or use sudo chmod${RESET}"
        echo ""
        echo -e "  Press any key to go back..."
        read -rsn1
        return
    fi

    if chmod "$mode" "$file" 2>/dev/null; then
        echo ""
        echo -e "  ${GREEN}${BOLD}✔  $label applied successfully!${RESET}"
        echo -e "  New permissions: ${YELLOW}$(stat -c '%A' "$file")${RESET}"
    else
        echo ""
        echo -e "  ${RED}${BOLD}✖  Failed to apply permissions.${RESET}"
        if [[ -n "$missing" ]]; then
            echo -e "  You are missing: ${YELLOW}$missing${RESET} permission(s)."
        fi
    fi

    echo ""
    echo -e "  Press any key to continue..."
    read -rsn1
}

# ── Custom octal input ────────────────────────
custom_permission() {
    local file="$1"
    clear_screen
    print_header
    print_file_info "$file"

    echo -e "  ${BOLD}Enter octal permission (e.g. 755, 644, 600):${RESET}"
    echo -e "  ${DIM}Press ESC then Enter to cancel${RESET}"
    echo ""
    echo -n "  > "
    read -r input

    if [[ "$input" == $'\x1b' || -z "$input" ]]; then
        return
    fi

    if [[ ! "$input" =~ ^[0-7]{3,4}$ ]]; then
        echo -e "\n  ${RED}Invalid format. Use 3–4 octal digits (e.g. 755).${RESET}"
        sleep 2
        return
    fi

    apply_permission "$file" "$input" "Permission $input"
}

# ── Main ──────────────────────────────────────
main() {
    clear_screen
    print_header

    # ── Step 1: Ask for filename ──────────────
    echo -e "  ${BOLD}Enter the file path:${RESET}"
    echo -e "  ${DIM}Press ESC then Enter to quit${RESET}"
    echo ""
    echo -n "  > "
    read -r filepath

    # Check for ESC embedded in input
    if [[ "$filepath" == $'\x1b' || -z "$filepath" ]]; then
        echo -e "\n  ${DIM}Exiting. Goodbye!${RESET}\n"
        exit 0
    fi

    # ── Step 2: Validate file ─────────────────
    if [[ ! -e "$filepath" ]]; then
        echo ""
        echo -e "  ${RED}${BOLD}✖  File not found:${RESET} $filepath"
        echo -e "  ${DIM}Check the path and try again.${RESET}"
        echo ""
        exit 1
    fi

    # ── Step 3: Warn about missing permissions ─
    missing=$(check_missing_permissions "$filepath")
    if [[ -n "$missing" ]]; then
        clear_screen
        print_header
        print_file_info "$filepath"
        echo -e "  ${YELLOW}${BOLD}⚠  Warning:${RESET} You are missing the following permissions on this file:"
        for perm in $missing; do
            echo -e "     ${RED}•${RESET} ${BOLD}$perm${RESET}"
        done
        echo ""
        echo -e "  ${DIM}Some operations may fail unless you run as root.${RESET}"
        echo ""
        echo -e "  Press any key to continue anyway, or ESC to exit..."
        key=$(read_key)
        [[ "$key" == "ESC" ]] && { echo -e "\n  ${DIM}Exiting. Goodbye!${RESET}\n"; exit 0; }
    fi

    # ── Step 4: Menu loop ─────────────────────
    local menu_options=(
        "755  →  rwxr-xr-x  (standard executable / directory)"
        "644  →  rw-r--r--  (standard file, owner can write)"
        "600  →  rw-------  (private file)"
        "777  →  rwxrwxrwx  (full access for all — use carefully)"
        "400  →  r--------  (read-only, owner only)"
        "000  →  ---------  (no permissions)"
        "Custom  →  enter your own octal value"
        "Exit"
    )

    while true; do
        show_menu "$filepath" "${menu_options[@]}"
        choice=$?

        if [[ $choice -eq 255 ]]; then
            echo -e "\n  ${DIM}Exiting. Goodbye!${RESET}\n"
            exit 0
        fi

        case $choice in
            0) apply_permission "$filepath" "755" "755 (rwxr-xr-x)" ;;
            1) apply_permission "$filepath" "644" "644 (rw-r--r--)" ;;
            2) apply_permission "$filepath" "600" "600 (rw-------)" ;;
            3) apply_permission "$filepath" "777" "777 (rwxrwxrwx)" ;;
            4) apply_permission "$filepath" "400" "400 (r--------)" ;;
            5) apply_permission "$filepath" "000" "000 (---------)" ;;
            6) custom_permission "$filepath" ;;
            7)
                echo -e "\n  ${DIM}Exiting. Goodbye!${RESET}\n"
                exit 0
                ;;
        esac
    done
}

main#!/bin/bash

# ─────────────────────────────────────────────
#  File Permission Manager
#  Navigate with arrow keys, ESC to exit
# ─────────────────────────────────────────────

# Colors & styles
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
CYAN='\033[0;36m'
BOLD='\033[1m'
DIM='\033[2m'
RESET='\033[0m'

# ── Helpers ──────────────────────────────────

clear_screen() { clear; }

print_header() {
    echo -e "${CYAN}${BOLD}"
    echo "  ╔══════════════════════════════════════╗"
    echo "  ║       FILE PERMISSION MANAGER        ║"
    echo "  ╚══════════════════════════════════════╝"
    echo -e "${RESET}"
}

print_file_info() {
    local file="$1"
    local perms owner group size
    perms=$(stat -c "%A" "$file" 2>/dev/null)
    owner=$(stat -c "%U" "$file" 2>/dev/null)
    group=$(stat -c "%G" "$file" 2>/dev/null)
    size=$(stat -c "%s" "$file" 2>/dev/null)

    echo -e "  ${BOLD}File  :${RESET} ${CYAN}$file${RESET}"
    echo -e "  ${BOLD}Perms :${RESET} ${YELLOW}$perms${RESET}"
    echo -e "  ${BOLD}Owner :${RESET} $owner  ${DIM}(group: $group)${RESET}"
    echo -e "  ${BOLD}Size  :${RESET} ${size} bytes"
    echo ""
}

# Check which permissions the current user is missing
check_missing_permissions() {
    local file="$1"
    local missing=()

    [ ! -r "$file" ] && missing+=("read")
    [ ! -w "$file" ] && missing+=("write")
    [ ! -x "$file" ] && missing+=("execute")

    echo "${missing[@]}"
}

# ── ESC-aware read_key ────────────────────────
read_key() {
    local key
    IFS= read -rsn1 key
    if [[ "$key" == $'\x1b' ]]; then
        local extra
        IFS= read -rsn2 -t 0.1 extra 2>/dev/null
        if [[ -z "$extra" ]]; then
            echo "ESC"
        else
            case "$extra" in
                '[A') echo "UP"   ;;
                '[B') echo "DOWN" ;;
                *)    echo ""     ;;
            esac
        fi
    elif [[ "$key" == "" || "$key" == $'\n' ]]; then
        echo "ENTER"
    else
        echo "$key"
    fi
}

# ── Interactive menu ──────────────────────────
show_menu() {
    local file="$1"
    local -a options=("$@")
    shift  # remove file from args
    local -a menu_items=("$@")

    local selected=0
    local total=${#menu_items[@]}

    while true; do
        clear_screen
        print_header
        print_file_info "$file"

        echo -e "  ${BOLD}Select a permission to change:${RESET}"
        echo -e "  ${DIM}↑↓ navigate · Enter select · ESC exit${RESET}"
        echo ""

        for i in "${!menu_items[@]}"; do
            if [[ $i -eq $selected ]]; then
                echo -e "  ${CYAN}${BOLD}▶  ${menu_items[$i]}${RESET}"
            else
                echo -e "     ${DIM}${menu_items[$i]}${RESET}"
            fi
        done

        echo ""

        local key
        key=$(read_key)

        case "$key" in
            ESC)  return 255 ;;
            UP)   (( selected = (selected - 1 + total) % total )) ;;
            DOWN) (( selected = (selected + 1) % total )) ;;
            ENTER) return "$selected" ;;
        esac
    done
}

# ── Apply chmod and show result ───────────────
apply_permission() {
    local file="$1"
    local mode="$2"
    local label="$3"

    local missing
    missing=$(check_missing_permissions "$file")

    # Check if user can write to the file or is root
    if [[ $EUID -ne 0 && ! -w "$file" ]]; then
        echo ""
        echo -e "  ${RED}${BOLD}✖  Permission denied!${RESET}"
        echo -e "  You are missing ${YELLOW}write${RESET} permission on this file."
        echo -e "  ${DIM}Hint: run the script as root, or use sudo chmod${RESET}"
        echo ""
        echo -e "  Press any key to go back..."
        read -rsn1
        return
    fi

    if chmod "$mode" "$file" 2>/dev/null; then
        echo ""
        echo -e "  ${GREEN}${BOLD}✔  $label applied successfully!${RESET}"
        echo -e "  New permissions: ${YELLOW}$(stat -c '%A' "$file")${RESET}"
    else
        echo ""
        echo -e "  ${RED}${BOLD}✖  Failed to apply permissions.${RESET}"
        if [[ -n "$missing" ]]; then
            echo -e "  You are missing: ${YELLOW}$missing${RESET} permission(s)."
        fi
    fi

    echo ""
    echo -e "  Press any key to continue..."
    read -rsn1
}

# ── Custom octal input ────────────────────────
custom_permission() {
    local file="$1"
    clear_screen
    print_header
    print_file_info "$file"

    echo -e "  ${BOLD}Enter octal permission (e.g. 755, 644, 600):${RESET}"
    echo -e "  ${DIM}Press ESC then Enter to cancel${RESET}"
    echo ""
    echo -n "  > "
    read -r input

    if [[ "$input" == $'\x1b' || -z "$input" ]]; then
        return
    fi

    if [[ ! "$input" =~ ^[0-7]{3,4}$ ]]; then
        echo -e "\n  ${RED}Invalid format. Use 3–4 octal digits (e.g. 755).${RESET}"
        sleep 2
        return
    fi

    apply_permission "$file" "$input" "Permission $input"
}

# ── Main ──────────────────────────────────────
main() {
    clear_screen
    print_header

    # ── Step 1: Ask for filename ──────────────
    echo -e "  ${BOLD}Enter the file path:${RESET}"
    echo -e "  ${DIM}Press ESC then Enter to quit${RESET}"
    echo ""
    echo -n "  > "
    read -r filepath

    # Check for ESC embedded in input
    if [[ "$filepath" == $'\x1b' || -z "$filepath" ]]; then
        echo -e "\n  ${DIM}Exiting. Goodbye!${RESET}\n"
        exit 0
    fi

    # ── Step 2: Validate file ─────────────────
    if [[ ! -e "$filepath" ]]; then
        echo ""
        echo -e "  ${RED}${BOLD}✖  File not found:${RESET} $filepath"
        echo -e "  ${DIM}Check the path and try again.${RESET}"
        echo ""
        exit 1
    fi

    # ── Step 3: Warn about missing permissions ─
    missing=$(check_missing_permissions "$filepath")
    if [[ -n "$missing" ]]; then
        clear_screen
        print_header
        print_file_info "$filepath"
        echo -e "  ${YELLOW}${BOLD}⚠  Warning:${RESET} You are missing the following permissions on this file:"
        for perm in $missing; do
            echo -e "     ${RED}•${RESET} ${BOLD}$perm${RESET}"
        done
        echo ""
        echo -e "  ${DIM}Some operations may fail unless you run as root.${RESET}"
        echo ""
        echo -e "  Press any key to continue anyway, or ESC to exit..."
        key=$(read_key)
        [[ "$key" == "ESC" ]] && { echo -e "\n  ${DIM}Exiting. Goodbye!${RESET}\n"; exit 0; }
    fi

    # ── Step 4: Menu loop ─────────────────────
    local menu_options=(
        "755  →  rwxr-xr-x  (standard executable / directory)"
        "644  →  rw-r--r--  (standard file, owner can write)"
        "600  →  rw-------  (private file)"
        "777  →  rwxrwxrwx  (full access for all — use carefully)"
        "400  →  r--------  (read-only, owner only)"
        "000  →  ---------  (no permissions)"
        "Custom  →  enter your own octal value"
        "Exit"
    )

    while true; do
        show_menu "$filepath" "${menu_options[@]}"
        choice=$?

        if [[ $choice -eq 255 ]]; then
            echo -e "\n  ${DIM}Exiting. Goodbye!${RESET}\n"
            exit 0
        fi

        case $choice in
            0) apply_permission "$filepath" "755" "755 (rwxr-xr-x)" ;;
            1) apply_permission "$filepath" "644" "644 (rw-r--r--)" ;;
            2) apply_permission "$filepath" "600" "600 (rw-------)" ;;
            3) apply_permission "$filepath" "777" "777 (rwxrwxrwx)" ;;
            4) apply_permission "$filepath" "400" "400 (r--------)" ;;
            5) apply_permission "$filepath" "000" "000 (---------)" ;;
            6) custom_permission "$filepath" ;;
            7)
                echo -e "\n  ${DIM}Exiting. Goodbye!${RESET}\n"
                exit 0
                ;;
        esac
    done
}

main#!/bin/bash

# ─────────────────────────────────────────────
#  File Permission Manager
#  Navigate with arrow keys, ESC to exit
# ─────────────────────────────────────────────

# Colors & styles
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
CYAN='\033[0;36m'
BOLD='\033[1m'
DIM='\033[2m'
RESET='\033[0m'

# ── Helpers ──────────────────────────────────

clear_screen() { clear; }

print_header() {
    echo -e "${CYAN}${BOLD}"
    echo "  ╔══════════════════════════════════════╗"
    echo "  ║       FILE PERMISSION MANAGER        ║"
    echo "  ╚══════════════════════════════════════╝"
    echo -e "${RESET}"
}

print_file_info() {
    local file="$1"
    local perms owner group size
    perms=$(stat -c "%A" "$file" 2>/dev/null)
    owner=$(stat -c "%U" "$file" 2>/dev/null)
    group=$(stat -c "%G" "$file" 2>/dev/null)
    size=$(stat -c "%s" "$file" 2>/dev/null)

    echo -e "  ${BOLD}File  :${RESET} ${CYAN}$file${RESET}"
    echo -e "  ${BOLD}Perms :${RESET} ${YELLOW}$perms${RESET}"
    echo -e "  ${BOLD}Owner :${RESET} $owner  ${DIM}(group: $group)${RESET}"
    echo -e "  ${BOLD}Size  :${RESET} ${size} bytes"
    echo ""
}

# Check which permissions the current user is missing
check_missing_permissions() {
    local file="$1"
    local missing=()

    [ ! -r "$file" ] && missing+=("read")
    [ ! -w "$file" ] && missing+=("write")
    [ ! -x "$file" ] && missing+=("execute")

    echo "${missing[@]}"
}

# ── ESC-aware read_key ────────────────────────
read_key() {
    local key
    IFS= read -rsn1 key
    if [[ "$key" == $'\x1b' ]]; then
        local extra
        IFS= read -rsn2 -t 0.1 extra 2>/dev/null
        if [[ -z "$extra" ]]; then
            echo "ESC"
        else
            case "$extra" in
                '[A') echo "UP"   ;;
                '[B') echo "DOWN" ;;
                *)    echo ""     ;;
            esac
        fi
    elif [[ "$key" == "" || "$key" == $'\n' ]]; then
        echo "ENTER"
    else
        echo "$key"
    fi
}

# ── Interactive menu ──────────────────────────
show_menu() {
    local file="$1"
    local -a options=("$@")
    shift  # remove file from args
    local -a menu_items=("$@")

    local selected=0
    local total=${#menu_items[@]}

    while true; do
        clear_screen
        print_header
        print_file_info "$file"

        echo -e "  ${BOLD}Select a permission to change:${RESET}"
        echo -e "  ${DIM}↑↓ navigate · Enter select · ESC exit${RESET}"
        echo ""

        for i in "${!menu_items[@]}"; do
            if [[ $i -eq $selected ]]; then
                echo -e "  ${CYAN}${BOLD}▶  ${menu_items[$i]}${RESET}"
            else
                echo -e "     ${DIM}${menu_items[$i]}${RESET}"
            fi
        done

        echo ""

        local key
        key=$(read_key)

        case "$key" in
            ESC)  return 255 ;;
            UP)   (( selected = (selected - 1 + total) % total )) ;;
            DOWN) (( selected = (selected + 1) % total )) ;;
            ENTER) return "$selected" ;;
        esac
    done
}

# ── Apply chmod and show result ───────────────
apply_permission() {
    local file="$1"
    local mode="$2"
    local label="$3"

    local missing
    missing=$(check_missing_permissions "$file")

    # Check if user can write to the file or is root
    if [[ $EUID -ne 0 && ! -w "$file" ]]; then
        echo ""
        echo -e "  ${RED}${BOLD}✖  Permission denied!${RESET}"
        echo -e "  You are missing ${YELLOW}write${RESET} permission on this file."
        echo -e "  ${DIM}Hint: run the script as root, or use sudo chmod${RESET}"
        echo ""
        echo -e "  Press any key to go back..."
        read -rsn1
        return
    fi

    if chmod "$mode" "$file" 2>/dev/null; then
        echo ""
        echo -e "  ${GREEN}${BOLD}✔  $label applied successfully!${RESET}"
        echo -e "  New permissions: ${YELLOW}$(stat -c '%A' "$file")${RESET}"
    else
        echo ""
        echo -e "  ${RED}${BOLD}✖  Failed to apply permissions.${RESET}"
        if [[ -n "$missing" ]]; then
            echo -e "  You are missing: ${YELLOW}$missing${RESET} permission(s)."
        fi
    fi

    echo ""
    echo -e "  Press any key to continue..."
    read -rsn1
}

# ── Custom octal input ────────────────────────
custom_permission() {
    local file="$1"
    clear_screen
    print_header
    print_file_info "$file"

    echo -e "  ${BOLD}Enter octal permission (e.g. 755, 644, 600):${RESET}"
    echo -e "  ${DIM}Press ESC then Enter to cancel${RESET}"
    echo ""
    echo -n "  > "
    read -r input

    if [[ "$input" == $'\x1b' || -z "$input" ]]; then
        return
    fi

    if [[ ! "$input" =~ ^[0-7]{3,4}$ ]]; then
        echo -e "\n  ${RED}Invalid format. Use 3–4 octal digits (e.g. 755).${RESET}"
        sleep 2
        return
    fi

    apply_permission "$file" "$input" "Permission $input"
}

# ── Main ──────────────────────────────────────
main() {
    clear_screen
    print_header

    # ── Step 1: Ask for filename ──────────────
    echo -e "  ${BOLD}Enter the file path:${RESET}"
    echo -e "  ${DIM}Press ESC then Enter to quit${RESET}"
    echo ""
    echo -n "  > "
    read -r filepath

    # Check for ESC embedded in input
    if [[ "$filepath" == $'\x1b' || -z "$filepath" ]]; then
        echo -e "\n  ${DIM}Exiting. Goodbye!${RESET}\n"
        exit 0
    fi

    # ── Step 2: Validate file ─────────────────
    if [[ ! -e "$filepath" ]]; then
        echo ""
        echo -e "  ${RED}${BOLD}✖  File not found:${RESET} $filepath"
        echo -e "  ${DIM}Check the path and try again.${RESET}"
        echo ""
        exit 1
    fi

    # ── Step 3: Warn about missing permissions ─
    missing=$(check_missing_permissions "$filepath")
    if [[ -n "$missing" ]]; then
        clear_screen
        print_header
        print_file_info "$filepath"
        echo -e "  ${YELLOW}${BOLD}⚠  Warning:${RESET} You are missing the following permissions on this file:"
        for perm in $missing; do
            echo -e "     ${RED}•${RESET} ${BOLD}$perm${RESET}"
        done
        echo ""
        echo -e "  ${DIM}Some operations may fail unless you run as root.${RESET}"
        echo ""
        echo -e "  Press any key to continue anyway, or ESC to exit..."
        key=$(read_key)
        [[ "$key" == "ESC" ]] && { echo -e "\n  ${DIM}Exiting. Goodbye!${RESET}\n"; exit 0; }
    fi

    # ── Step 4: Menu loop ─────────────────────
    local menu_options=(
        "755  →  rwxr-xr-x  (standard executable / directory)"
        "644  →  rw-r--r--  (standard file, owner can write)"
        "600  →  rw-------  (private file)"
        "777  →  rwxrwxrwx  (full access for all — use carefully)"
        "400  →  r--------  (read-only, owner only)"
        "000  →  ---------  (no permissions)"
        "Custom  →  enter your own octal value"
        "Exit"
    )

    while true; do
        show_menu "$filepath" "${menu_options[@]}"
        choice=$?

        if [[ $choice -eq 255 ]]; then
            echo -e "\n  ${DIM}Exiting. Goodbye!${RESET}\n"
            exit 0
        fi

        case $choice in
            0) apply_permission "$filepath" "755" "755 (rwxr-xr-x)" ;;
            1) apply_permission "$filepath" "644" "644 (rw-r--r--)" ;;
            2) apply_permission "$filepath" "600" "600 (rw-------)" ;;
            3) apply_permission "$filepath" "777" "777 (rwxrwxrwx)" ;;
            4) apply_permission "$filepath" "400" "400 (r--------)" ;;
            5) apply_permission "$filepath" "000" "000 (---------)" ;;
            6) custom_permission "$filepath" ;;
            7)
                echo -e "\n  ${DIM}Exiting. Goodbye!${RESET}\n"
                exit 0
                ;;
        esac
    done
}

main

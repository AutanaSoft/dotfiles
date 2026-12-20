#!/usr/bin/env bash

set -euo pipefail

ROOT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd)"
SETUP="$ROOT_DIR/setup"
FONT_SETUP="$ROOT_DIR/omarchy/utils/bash/setup-fonts"
SERVICES_SETUP="$ROOT_DIR/omarchy/utils/bash/setup-services"
DEP_SETUP="$ROOT_DIR/omarchy/utils/bash/setup-deps"

# shellcheck source=../lib/test-helpers.sh
source "$ROOT_DIR/tests/lib/test-helpers.sh"

assert_dependency_status() {
  local expected="$1"

  set +e
  DOTFILES_ROOT="$manifest_root" "$DEP_SETUP" --omarchy --dry-run >"$TEST_STDOUT" 2>"$TEST_STDERR"
  local actual=$?
  set -e
  [[ "$actual" -eq "$expected" ]] || fail "expected dependency status $expected, got $actual"
}

setup_test_environment
trap cleanup_test_environment EXIT

assert_status 2 "$SETUP" --profile omarchy --dots-only --services --dry-run
assert_status 2 "$SETUP" --profile omarchy --dots --dots-only --dry-run
assert_status 2 "$SETUP" --profile omarchy --no-validate --dry-run
assert_status 2 "$SETUP" --profile omarchy --locale --dry-run
help_output="$("$SETUP" --help)"
[[ "$help_output" == *"--timezone"*"Set the Fedora WSL2 time zone."* && "$help_output" != *"--locale"* ]] || fail "shared help does not identify --timezone as Fedora WSL2-only"
[[ "$help_output" != *"keyd"* && "$help_output" == *"WireGuard"* && "$help_output" == *"never starts or restarts the VPN"* ]] || fail "shared help does not explain Omarchy WireGuard boot behavior"
[[ ! -e "$ROOT_DIR/omarchy/utils/bash/setup-locale" ]] || fail "obsolete Omarchy locale helper still exists"

omarchy_3_bin="$TEST_TMP_DIR/omarchy-3-bin"
mkdir -p "$omarchy_3_bin"
printf '#!/usr/bin/env bash\nprintf "3.8.4\\n"\n' >"$omarchy_3_bin/omarchy"
chmod +x "$omarchy_3_bin/omarchy"
set +e
PATH="$omarchy_3_bin:$PATH" "$SETUP" --profile omarchy --dots-only --non-interactive --dry-run >"$TEST_STDOUT" 2>"$TEST_STDERR"
omarchy_3_status=$?
set -e
[[ "$omarchy_3_status" -eq 1 ]] || fail "Omarchy 3.x was accepted for dotfiles"
[[ "$(<"$TEST_STDERR")" == *"Omarchy 4.x is required"* ]] || fail "Omarchy 3.x rejection was not explained"

deps_output="$("$SETUP" --profile omarchy --deps --non-interactive --dry-run)"
[[ "$deps_output" == *"[setup-deps]"* ]] || fail "--deps did not dispatch to setup-deps"
[[ "$deps_output" != *"[setup-fonts]"* ]] || fail "--deps unexpectedly dispatched fonts"
[[ "$deps_output" != *"[setup-services]"* ]] || fail "--deps unexpectedly dispatched services"

dots_output="$("$SETUP" --profile omarchy --dots-only --non-interactive --dry-run)"
[[ "$dots_output" == *"[setup-dots]"* ]] || fail "--dots-only did not dispatch to setup-dots"
for excluded in setup-deps setup-fonts setup-services setup-locale setup-services-wireguard setup-validate; do
  [[ "$dots_output" != *"[$excluded]"* ]] || fail "--dots-only dispatched excluded phase $excluded"
done
[[ "$dots_output" == *"hyprland.lua"* ]] || fail "--dots-only did not preview the Omarchy 4 Hyprland entry point"
[[ "$dots_output" != *"waybar"* ]] || fail "--dots-only previewed retired Waybar configuration"

hypr_entry="$ROOT_DIR/omarchy/home/config/hypr/hyprland.lua"
hypr_entry_content="$(<"$hypr_entry")"
[[ "$hypr_entry_content" == *'require("hypr.windows")'* ]] || fail "Hyprland entry point does not explicitly load windows.lua"
[[ "$hypr_entry_content" == *'require("hypr.autostart")'*$'\n\n-- Toggle config flags dynamically.'*'require("hypr.workspaces")'*'require("hypr.windows")'* ]] || fail "Hyprland module load order changed unexpectedly"
hypr_docs="$(<"$ROOT_DIR/docs/hypr.md")"
hypr_docs_flat="$(printf '%s' "$hypr_docs" | tr '\n' ' ')"
[[ "$hypr_docs_flat" == *'busca primero en `state`, después en `config` y finalmente en las rutas de Omarchy'* ]] || fail "Hyprland docs do not record the confirmed bootstrap search order"
[[ "$hypr_docs_flat" == *'Los archivos `input` y `autostart` existen en la instalación del usuario, pero son configuraciones personales no administradas por este repositorio'* ]] || fail "Hyprland docs do not distinguish the user's unmanaged input and autostart files"
[[ "$hypr_docs_flat" == *'no constituye una garantía general de portabilidad'* ]] || fail "Hyprland docs imply an unsupported portability guarantee"
[[ "$hypr_docs_flat" == *'`hypr.windows` se carga explícitamente'* ]] || fail "Hyprland docs do not state that windows is explicitly loaded"

validate_output="$("$SETUP" --profile omarchy --dots --non-interactive --dry-run)"
[[ "$validate_output" == *"would verify: Omarchy 4."* ]] || fail "validation did not check Omarchy 4"
[[ "$validate_output" == *"would run: herdr config check"* ]] || fail "validation did not check Herdr configuration"
[[ "$validate_output" != *"tokyo-night-autana"* ]] || fail "validation retained the custom theme"

before="$(find "$HOME" -mindepth 1 -print | sort)"
"$FONT_SETUP" --dry-run >"$TEST_STDOUT"
font_output="$(<"$TEST_STDOUT")"
for family in MonaspaceNerdFont FiraCodeNerdFont FiraMonoNerdFont; do
  [[ "$font_output" == *"$HOME/.local/share/fonts/$family"* ]] || fail "font dry-run did not preview direct destination for $family"
done
[[ "$font_output" != *"autanasoft"* ]] || fail "font dry-run exposed the removed autanasoft subtree"
"$SERVICES_SETUP" --dry-run >>"$TEST_STDOUT"
after="$(find "$HOME" -mindepth 1 -print | sort)"
[[ "$before" == "$after" ]] || fail "dry-run changed HOME"
[[ "$(<"$TEST_STDOUT")" == *"[dry-run] would run"* ]] || fail "dry-run preview missing"

manifest_root="$TEST_TMP_DIR/manifest"
mkdir -p "$manifest_root/omarchy"
printf '# comment\n\npackage\talpha\npackage\tbeta\n' >"$manifest_root/omarchy/deps-manifest"
dependency_output="$(DOTFILES_ROOT="$manifest_root" "$DEP_SETUP" --omarchy --dry-run)"
[[ "$dependency_output" == *"[missing] alpha"* ]] || fail "manifest package alpha was not parsed"
[[ "$dependency_output" == *"[missing] beta"* ]] || fail "manifest package beta was not parsed"
[[ "$dependency_output" == *"yay -S --needed alpha beta"* ]] || fail "manifest packages were not batched"

printf 'wrong\talpha\n' >"$manifest_root/omarchy/deps-manifest"
assert_dependency_status 1
printf 'package\talpha\textra\n' >"$manifest_root/omarchy/deps-manifest"
assert_dependency_status 1
printf 'package\talpha\npackage\talpha\n' >"$manifest_root/omarchy/deps-manifest"
assert_dependency_status 1

[[ ! -e "$ROOT_DIR/omarchy/home/config/waybar/config.jsonc" ]] || fail "Omarchy profile still includes Waybar configuration"
[[ ! -e "$ROOT_DIR/omarchy/home/config/hypr/hypridle.conf" ]] || fail "Omarchy profile still includes hypridle configuration"
[[ ! -e "$ROOT_DIR/omarchy/home/config/omarchy/themes/tokyo-night-autana" ]] || fail "Omarchy profile still includes a custom theme"
[[ "$(<"$ROOT_DIR/omarchy/dots-manifest")" == *"hypr/*.lua"* ]] || fail "Omarchy manifest does not link Lua modules"
herdr_action=""
herdr_count=0
while IFS=$'\t' read -r action source target; do
  [[ "$source" == omarchy/home/config/herdr/config.toml && "$target" == .config/herdr/config.toml ]] || continue
  herdr_count=$((herdr_count + 1))
  herdr_action="$action"
done < "$ROOT_DIR/omarchy/dots-manifest"
[[ "$herdr_count" -eq 1 ]] || fail "Omarchy manifest must map Herdr configuration exactly once; found $herdr_count"
case "$herdr_action" in
  file|copy|skip) ;;
  *) fail "Omarchy manifest has incompatible Herdr action '$herdr_action' for a file mapping" ;;
esac
[[ "$(<"$ROOT_DIR/omarchy/dots-manifest")" != *"waybar"* ]] || fail "Omarchy manifest still links Waybar"
[[ "$(<"$ROOT_DIR/omarchy/home/bashrc")" == *"/usr/share/omarchy/default/bash/env-bootstrap"* ]] || fail "Omarchy Bash does not bootstrap Omarchy 4"
[[ "$(<"$ROOT_DIR/omarchy/home/bashrc")" != *".local/share/omarchy"* ]] || fail "Omarchy Bash still references Omarchy 3"

herdr_config="$ROOT_DIR/omarchy/home/config/herdr/config.toml"
[[ -f "$herdr_config" ]] || fail "Herdr configuration is missing"
# Every managed source in the current manifest must exist in this checkout.
while IFS=$'\t' read -r action source target; do
  [[ -z "$action" || "$action" =~ ^[[:space:]]*# ]] && continue
  case "$action" in
    dir|file|copy) [[ -e "$ROOT_DIR/$source" ]] || fail "manifest source is missing: $source" ;;
    glob) compgen -G "$ROOT_DIR/$source" >/dev/null || fail "manifest glob has no sources: $source" ;;
    skip) ;;
    *) fail "unexpected manifest action in source check: $action" ;;
  esac
done < "$ROOT_DIR/omarchy/dots-manifest"

# Interactive consent must describe every service in the Omarchy phase.
prompt_output="$(script -q -c "$SETUP --profile omarchy --dots --dry-run" /dev/null <<< $'n\nn\nn\n' 2>&1)"
[[ "$prompt_output" != *"keyd"* && "$prompt_output" == *"WireGuard"* && "$prompt_output" != *"PostgreSQL"* && "$prompt_output" != *"Valkey"* ]] || fail "Omarchy services consent prompt does not describe only WireGuard setup"
[[ "$prompt_output" != *"ratbagd"* ]] || fail "Omarchy services consent prompt still names ratbagd"
[[ "$prompt_output" != *"[setup-services]"* ]] || fail "declined service consent still dispatched services"

# Service orchestrator forwards flags and dispatches only the WireGuard helper.
service_root="$TEST_TMP_DIR/services-root"
mkdir -p "$service_root/omarchy/utils/bash"
service_log="$TEST_TMP_DIR/services.log"
for helper in setup-services-input setup-services-wireguard; do
  cat >"$service_root/omarchy/utils/bash/$helper" <<EOF
#!/usr/bin/env bash
printf '%s %s\\n' '$helper' "\$*" >>'$service_log'
EOF
  chmod +x "$service_root/omarchy/utils/bash/$helper"
done
DOTFILES_ROOT="$service_root" "$ROOT_DIR/omarchy/utils/bash/setup-services" --dry-run --non-interactive
expected_services=$'setup-services-wireguard --dry-run --non-interactive'
[[ "$(<"$service_log")" == "$expected_services" ]] || fail "service helpers were not dispatched in order with flags"

printf 'PASS: Omarchy setup contracts\n'

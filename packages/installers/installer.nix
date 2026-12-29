# Use `nmtui` to setup wifi
{
  lib,
  pkgs,
  self,
  ...
}:
let
  inherit (lib) ns attrValues;
  inherit (self) inputs;
  inherit (inputs.nix-resources.secrets) keys;
  installScript = pkgs.writeShellApplication {
    name = "install-host";

    runtimeInputs = [
      pkgs.${ns}.bootstrap-kit
      pkgs.${ns}.install-bootstrap-kit
      pkgs.disko
      pkgs.gitMinimal
      pkgs.age
      # The upstream package hardcodes the database path but we want to be able
      # to modify it at runtime using the --export and --database-path flags
      (pkgs.sbctl.overrideAttrs {
        ldflags = [
          "-s"
          "-w"
        ];
      })
    ];

    text = ''
      if [ "$(id -u)" != "0" ]; then
         echo "This script must be run as root" 1>&2
         exit 1
      fi

      if [ "$#" -ne 1 ]; then
        echo "Usage: install-host <hostname>"
        exit 1
      fi
      ${lib.${ns}.exitTrapBuilder}

      hostname=$1

      flake="/root/nixos"
      if [ ! -d "$flake" ]; then
        read -p "Use the flake this ISO was built with? (default is to fetch latest from GitHub) (y/N): " -n 1 -r
        echo
        if [[ "$REPLY" =~ ^[Yy]$ ]]; then
          cp -r --no-preserve=mode "${self}" "$flake"
        else
          git clone https://github.com/JManch/nixos "$flake"
        fi
      fi

      bootstrap_kit=$(mktemp -d)
      ssh_dir="/root/.ssh"
      clean_up_keys() {
        rm -rf "$bootstrap_kit"
        rm -rf "$ssh_dir"
      }
      add_exit_trap clean_up_keys

      echo "### Decrypting bootstrap-kit ###"
      bootstrap-kit decrypt "$bootstrap_kit"

      rm -rf "$ssh_dir"
      mkdir -p "$ssh_dir"
      cp "$bootstrap_kit/joshua/id_ed25519" "$ssh_dir"
      cp "$bootstrap_kit/joshua/id_ed25519.pub" "$ssh_dir"

      # Hardcode ncase-m1 as we definitely have the access tokens encrypted for this host
      if access_tokens=$(age -d -i "$bootstrap_kit/ncase-m1/ssh_host_ed25519_key" "''${NIX_ACCESS_TOKENS:-${self.inputs.nix-resources}/secrets/nix-access-tokens.age}"); then
        export NIX_CONFIG="$access_tokens"
      else
        echo "Error: Failed to decrypt nix access tokens"
        exit 1
      fi

      set_install_flag() {
        sed -i "s/$1 = false;/$1 = true;/" "$flake/lib/install-flags.nix"
        if ! grep -q "$1 = true;" "$flake/lib/install-flags.nix"; then
          echo "Error: Failed to set $1 in lib/install-flags.nix" >&2
          exit 1
        fi
      }

      read -p "Are you installing this host in a virtual machine? (y/N): " -n 1 -r
      echo
      if [[ "$REPLY" =~ ^[Yy]$ ]]; then
        set_install_flag vmInstall
        echo "WARNING: vmInstall is only set in the installer's copy of the flake"
        echo "Any rebuilds ran in the VM will need 'vmInstall = true' set in lib/install-flags.nix"
      fi

      echo "### Fetching host information ###"
      host_config="$flake#nixosConfigurations.$hostname.config"
      username=$(nix eval --raw "$host_config.${ns}.core.users.username")
      admin_username=$(nix eval --raw "$host_config.${ns}.core.users.adminUsername")
      impermanence=$(nix eval "$host_config.${ns}.system.impermanence.enable")
      secure_boot=$(nix eval "$host_config.${ns}.hardware.secure-boot.enable")
      has_disko=$(nix eval --impure --expr "(builtins.getFlake \"$flake\").nixosConfigurations.$hostname.config.disko.devices.disk or {} != {}")

      if [[ "$has_disko" = "false" ]]; then
          echo "The host does not have a disko config"
          echo "You'll need to manually formatted and partitioned the disk then mounted it to /mnt";
          read -p "Have you done this? (y/N): " -n 1 -r
          echo
          if [[ ! "$REPLY" =~ ^[Yy]$ ]]; then
            echo "Aborting" >&2
            exit 1
          fi
      fi

      if [ "$impermanence" = "true" ]; then
        root_dir="/mnt/persist"
      else
        root_dir="/mnt"
      fi

      read -p "Enter the address of a remote build host (leave empty to build locally): " -r build_host
      if [ -z "$build_host" ]; then
        build_host=""
      else
        if ! nix store ping --store "ssh://$build_host" &> /dev/null; then
          echo "Error: build host $build_host cannot be pinged, aborting" >&2
          exit 1
        fi
      fi

      install_keys() {
        install-bootstrap-kit \
          --root-dir "$root_dir" \
          --username "$username" \
          --admin-username "$admin_username" \
          --hostname "$hostname" \
          --bootstrap-kit "$bootstrap_kit"

        rm -rf "$bootstrap_kit"

        if [ "$secure_boot" = "true" ]; then
          # sbctl's sandbox only allows access to the default key directory
          sbctl create-keys --disable-landlock \
            --export "$root_dir/var/lib/sbctl/keys/" \
            --database-path "$root_dir/var/lib/sbctl/GUID"
        fi
      }

      run_disko() {
        if [ "$has_disko" = "true" ]; then
          echo "WARNING: All data on the drive specified in the disko config of host '$hostname' will be destroyed"
          read -p "Are you sure you want to proceed? (y/N): " -n 1 -r
          echo
          if [[ ! "$REPLY" =~ ^[Yy]$ ]]; then
            echo "Aborting" >&2
            exit 1
          fi
          echo "### Running disko format and mount ###"
          disko --mode disko --flake "$flake#$hostname"
        fi
      }

      install_nixos() {
        set_install_flag firstBoot
        if [ -n "$build_host" ]; then
          echo "### Generating system derivation ###"
          drv=$(nix eval \
            --raw \
            "$host_config.system.build.toplevel.drvPath")

          ssh_ctrl=$(mktemp -d)
          clean_up_ssh_ctrl() {
            for ctrl in "$ssh_ctrl"/ssh-*; do
              ssh -o ControlPath="$ctrl" -O exit dummyhost 2>/dev/null || true
            done
            rm -rf "$ssh_ctrl"
          }
          add_exit_trap clean_up_ssh_ctrl
          ssh_opts="-o ControlMaster=auto -o ControlPath=$ssh_ctrl/ssh-%n -o ControlPersist=60"

          echo "### Copying system derivation to remote host ###"
          NIX_SSHOPTS="$ssh_opts" nix copy \
            --to "ssh://$build_host" \
            --derivation "$drv"

          echo "### Realising system derivation on remote host ###"
          ssh_opts="-o ControlMaster=auto -o ControlPath=$ssh_ctrl/ssh-%n -o ControlPersist=60"
          nixos_system=$(eval ssh "$ssh_opts" "$build_host" nix-store --realise "$drv")

          echo "### Copying system closure from remote host ###"
          NIX_SSHOPTS="$ssh_opts" nix copy \
            --from "ssh://$build_host" \
            --to "/mnt" \
            --no-check-sigs \
            "$nixos_system"
        else
          echo "### Building system ###"
          # nix build uses a tmpdir for build files. We need to make sure
          # this is located in persistent storage on the mounted filesystem.
          nix_build_tmp="$(mktemp -d -p "$root_dir")"
          # shellcheck disable=SC2016
          add_exit_trap 'rm -rf $nix_build_tmp'
          nixos_system=$(
            TMPDIR="$nix_build_tmp" nix build \
              --store "/mnt" \
              --no-link \
              --print-out-paths \
              --extra-experimental-features "nix-command flakes" \
              "$flake#nixosConfigurations.\"$hostname\".config.system.build.toplevel"
          )
          rm -rf "$nix_build_tmp"
        fi

        echo "### Installing system ###"
        nixos-install \
          --root "/mnt" \
          --no-root-passwd \
          --no-channel-copy \
          --system "$nixos_system"
      }

      # Pools that are not exported fail to import on the first boot unless the
      # host has forceImportRoot enabled
      export_zpools() {
        if [ "$has_disko" = "true" ]; then
          read -r -a zpools <<< "$(nix eval --raw "$host_config.disko.devices.zpool" --apply 'pools: toString (builtins.attrNames pools)')"
          if [ "''${#zpools[@]}" -gt 0 ]; then
            echo "### Exporting ZFS pools ###"
            umount -R /mnt
            zpool export "''${zpools[@]}"
          fi
        fi
      }

      run_disko
      install_keys
      install_nixos
      export_zpools
    '';
  };
in
{
  environment.systemPackages =
    (with pkgs; [
      gitMinimal
      zellij
      btop
      neovim
      fd
      smartmontools
    ])
    ++ [ installScript ];

  programs.bash.interactiveShellInit = ''
    # Auto-start zellij
    if [[ -z $ZELLIJ && $EUID -ne 0 ]]; then
      zellij
    fi
  '';

  environment.etc."zellij/config.kdl".text = # kdl
    ''
      simplified_ui true
      mouse_mode false
      copy_on_select false
      session_serialization false
      styled_underlines false
      show_startup_tips false
    '';

  nix.settings = {
    experimental-features = [
      "nix-command"
      "flakes"
    ];
    auto-optimise-store = true;
    # Causes a lot of spam in the install script otherwise
    warn-dirty = false;
    trusted-public-keys = attrValues keys.nix-store;
  };

  zramSwap.enable = true;

  services.openssh = {
    enable = true;
    settings.PasswordAuthentication = false;
    settings.KbdInteractiveAuthentication = false;

    knownHosts =
      (lib.mapAttrs (host: _: {
        publicKey = keys.ssh-host.${host};
        extraHostNames = [ "${host}.lan" ];
      }) self.nixosConfigurations)
      // {
        "github.com".publicKey =
          "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIOMqqnkVzrm0SdG6UOoqKLsabgH5C9okWi0dh2l9GKJl";
      };
  };

  users.users.root.openssh.authorizedKeys.keys = attrValues keys.auth;

  system.stateVersion = "25.11";
}

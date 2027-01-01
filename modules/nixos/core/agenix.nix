{
  lib,
  pkgs,
  config,
  inputs,
}:
let
  inherit (lib) ns;
  inherit (inputs) agenix nix-resources;
  # Agenix decrypts before impermanence creates mounts so the key has to be read
  # straight from persist
  keyDir = lib.${ns}.impermanencePrefix config "/etc/agenix";
  scriptInputs = [
    pkgs.fd
    pkgs.${ns}.bootstrap-kit
    agenix.packages.${pkgs.stdenv.hostPlatform.system}.agenix
  ];

  setup = # bash
    ''
      if [[ $PWD != */nix-resources/secrets ]]; then
         echo "agenix script must be run in secrets dir of nix-resources" >&2
         exit 1
      fi

      if [[ ''${EDITOR:-} != "cp /dev/stdin" ]]; then
        export EDITOR=nano
      fi
    '';

  decryptKeys = # bash
    ''
      if [[ $(id -u) != 0 ]]; then
         echo "agenix script must be run as root to decrypt secrets" >&2
         exit 1
      fi

      bootstrap_kit=$(mktemp -d)
      cleanup() {
        rm -rf "$bootstrap_kit"
      }
      trap cleanup EXIT

      # Use the kit from the working tree as the pinned one might be outdated
      BOOTSTRAP_KIT="$PWD/bootstrap-kit.tar.age" bootstrap-kit decrypt "$bootstrap_kit"

      keys=""
      for file in $(fd --base-directory "$bootstrap_kit" --absolute-path --type file --exclude "*.pub" "ssh_host_ed25519_key|agenix_key"); do
        keys+=" -i $file"
      done
    '';

  editSecretScript = pkgs.writeShellApplication {
    name = "agenix-edit";
    runtimeInputs = scriptInputs;
    text = ''
      if [[ $# -ne 1 ]]; then
        echo "Usage: agenix-edit <file_path>" >&2
        exit 1
      fi

      ${setup}

      # Creating a secret only needs the public keys
      if [[ ! -e $1 ]]; then
        agenix -e "$1"
        if [[ $(id -u) == 0 && -e $1 ]]; then
          chown 1000:100 "$1"
        fi
        exit 0
      fi

      ${decryptKeys}

      eval agenix -e "$1" "$keys" < /dev/stdin
      chown 1000:100 ./*
    '';
  };

  rekeySecretScript = pkgs.writeShellApplication {
    name = "agenix-rekey";
    runtimeInputs = scriptInputs;
    text = ''
      ${setup}
      ${decryptKeys}
      eval agenix -r "$keys"
      chown 1000:100 ./*
    '';
  };
in
{
  imports = [
    agenix.nixosModules.default
    nix-resources.nixosModules.secrets
  ];

  enableOpt = false;

  ns.adminPackages = [
    agenix.packages.${pkgs.stdenv.hostPlatform.system}.default
    pkgs.${ns}.bootstrap-kit
    editSecretScript
    rekeySecretScript
  ];

  users.users.root.packages = [
    pkgs.${ns}.bootstrap-kit
    editSecretScript
    rekeySecretScript
  ];

  age.identityPaths = [ "${keyDir}/agenix_key" ];

  # VMs run as an unprivileged user so they should never have access to host
  # keys. Services that need secrets will fail to start.
  virtualisation.vmVariant.age.enable = lib.mkVMOverride false;
}

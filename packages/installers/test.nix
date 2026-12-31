# Runs install-host in a VM using the disko config of each host then boots the
# installed system. Everything else in the host's config is replaced with
# ./test-host.nix.
# nix build .#installers.tests.<hostname> -L
{
  lib,
  self,
  pkgs,
  testers,
  runCommand,
  writeText,
  age,
  expect,
  getconf,
  mkpasswd,
  openssh,
  stdenv,
}:
let
  inherit (lib)
    ns
    any
    attrNames
    attrValues
    concatImapStrings
    concatMap
    concatMapAttrs
    concatMapStringsSep
    elemAt
    filter
    filterAttrs
    genAttrs
    importJSON
    importTOML
    length
    lowerChars
    mapAttrs
    mapAttrsToList
    mkForce
    optionalString
    partition
    pathExists
    removePrefix
    tail
    unique
    ;
  inherit (self) inputs;

  passphrase = "test-passphrase"; # ZFS requires at least 8 characters
  hosts = filter (host: pathExists (../../hosts + "/${host}/disko.nix")) (
    attrNames self.nixosConfigurations
  );

  pins = importTOML ../../.tack/pins.toml;
  lock = importJSON ../../.tack/pins.lock.json;
  # Sources that evaluating a host might need. Flakes that do not follow our
  # nixpkgs need their own inputs as well.
  sources = map (input: "${input}") (
    map (name: inputs.${name}) (attrNames (filterAttrs (_: pin: pin ? rev) lock))
    ++ filter (input: input != null) (
      concatMap (name: attrValues inputs.${name}.inputs) (
        [ "lanzaboote" ]
        ++ attrNames (
          filterAttrs (_: pin: pin ? exclude_follow) (concatMapAttrs (_: group: group) pins.inputs)
        )
      )
    )
  );

  mkTest =
    hostname:
    let
      realSystem = self.nixosConfigurations.${hostname};
      realConfig = realSystem.config;
      inherit (realConfig.${ns}.core.users) username adminUsername;

      realHost = {
        inherit (realConfig.${ns}.core.users) priviledgedUser;
        inherit (realConfig.system) stateVersion;
        inherit (realConfig.networking) hostId;
        inherit (realConfig.boot.zfs) forceImportRoot;
        fileSystem = realConfig.${ns}.hardware.file-system.type;
        impermanence = realConfig.${ns}.system.impermanence.enable;
        secureBoot = realConfig.${ns}.hardware.secure-boot.enable;
      };

      fixtures =
        runCommand "installer-test-fixtures-${hostname}"
          {
            nativeBuildInputs = [
              age
              expect
              openssh
            ];
          }
          ''
            mkdir -p $out/secrets kit
            # install-host uses ncase-m1's key to decrypt the access tokens
            for host in ${
              toString (unique [
                "ncase-m1"
                hostname
              ])
            }; do
              mkdir kit/$host
              ssh-keygen -q -t ed25519 -N "" -C "root@$host" -f kit/$host/ssh_host_ed25519_key
              age-keygen -o kit/$host/agenix_key
              age-keygen -y -o kit/$host/agenix_key.pub kit/$host/agenix_key
            done
            for user in ${
              toString (unique [
                adminUsername
                username
              ])
            }; do
              mkdir kit/$user
              ssh-keygen -q -t ed25519 -N "" -C "$user" -f kit/$user/id_ed25519
              age-keygen -o kit/$user/agenix_key
              age-keygen -y -o kit/$user/agenix_key.pub kit/$user/agenix_key
            done
            cp -r kit $out/kit

            ${lib.getExe mkpasswd} ${passphrase} | tr -d '\n' > $out/passwd
            echo "access-tokens = github.com=dummy" > $out/tokens
            for secret in passwd tokens; do
              age -R kit/${hostname}/agenix_key.pub -R kit/ncase-m1/agenix_key.pub \
                -o $out/secrets/$secret.age $out/$secret
            done

            tar --owner=0 --group=0 -cpf kit.tar -C kit .
            # age only reads passphrases from a terminal
            expect -c '
              spawn age -e -p -o $env(out)/bootstrap-kit.tar.age kit.tar
              expect "Enter passphrase"
              send "${passphrase}\r"
              expect "Confirm passphrase"
              send "${passphrase}\r"
              expect eof
              exit [lindex [wait] 3]
            '
          '';

      testHostModule = writeText "default.nix" ''
        import ../../packages/installers/test-host.nix {
          diskoConfig = ./disko.nix;
          secretsDir = ./test-secrets;
          realHost = builtins.fromJSON (builtins.readFile ./real-host.json);
        }
      '';

      # The VM has no network access. fetchTree downloads inputs that are already
      # in the store so make tack use fetchTarball, which checks the store first.
      testFlake = runCommand "installer-test-flake-${hostname}" { } ''
        cp -r --no-preserve=mode ${self} $out
        cp --remove-destination ${testHostModule} $out/hosts/${hostname}/default.nix
        cp ${writeText "real-host.json" (builtins.toJSON realHost)} $out/hosts/${hostname}/real-host.json
        cp -r ${fixtures}/secrets $out/hosts/${hostname}/test-secrets
        substituteInPlace $out/.tack/default.nix --replace-fail \
          'builtins ? fetchTree && !(public && archiveUrl ? ''${type} && locked ? rev && locked ? narHash)' \
          '!(archiveUrl ? ''${type} || type == "tarball")'
      '';

      # Nearly identical to the system that gets installed. Having it in the
      # store means only derivations that depend on `self` are built in the VM.
      testConfig =
        (realSystem.extendModules {
          specialArgs.installFlags = {
            firstBoot = true;
            vmInstall = true;
          };
          modules = [
            { disabledModules = [ (../../hosts + "/${hostname}") ]; }
            (import ./test-host.nix {
              diskoConfig = ../../hosts + "/${hostname}/disko.nix";
              secretsDir = "${fixtures}/secrets";
              inherit realHost;
            })
          ];
        }).config;

      root = optionalString realHost.impermanence "/persist";
      # Each LUKS device and encrypted ZFS dataset asks for its passphrase on boot
      passphrasePrompts =
        length (attrNames testConfig.boot.initrd.luks.devices)
        + length (
          filter (options: options ? encryption) (
            concatMap (
              pool: [ pool.rootFsOptions ] ++ mapAttrsToList (_: dataset: dataset.options) pool.datasets
            ) (attrValues testConfig.disko.devices.zpool)
          )
        );
      # Boot disk first
      installDisks =
        let
          hasEsp = disk: any (partition: partition.type == "EF00") (attrValues disk.content.partitions);
          disks = partition hasEsp (attrValues testConfig.disko.devices.disk);
        in
        disks.right ++ disks.wrong;

      mounts = mapAttrs (_: fs: fs.fsType) (
        filterAttrs (
          _: fs:
          builtins.elem fs.fsType [
            "ext4"
            "tmpfs"
            "vfat"
            "zfs"
          ]
        ) testConfig.fileSystems
      );

      installScript = writeText "install.exp" ''
        set timeout 1500
        set kit_attempts 0
        proc fail {msg} {
          puts "\ninstaller test: $msg"
          exit 1
        }

        spawn install-host ${hostname}
        expect {
          -re {Use the flake this ISO was built with.*\(y/N\): } { send "y"; exp_continue }
          -re {Are you installing this host in a virtual machine.*\(y/N\): } { send "y"; exp_continue }
          -re {Are you sure you want to proceed.*\(y/N\): } { send "y"; exp_continue }
          -re {Enter the address of a remote build host.*: } { send "\r"; exp_continue }
          -re {Enter passphrase.*: } {
            if {[incr kit_attempts] > 1} { fail "bootstrap kit passphrase was rejected" }
            send "${passphrase}\r"
            exp_continue
          }
          -re {Enter password for [^\r\n]*: } { send "${passphrase}\r"; exp_continue }
          -re {[Ee]nter new passphrase[^\r\n]*:} { send "${passphrase}\r"; exp_continue }
          -re {\(y/N\)} { fail "unexpected prompt" }
          timeout { fail "timed out" }
          eof
        }
        exit [lindex [wait] 3]
      '';

      common = {
        nixpkgs.pkgs = pkgs;
        virtualisation = {
          cores = 4;
          memorySize = 6 * 1024;
          diskSize = 48 * 1024;
          # Both VMs use the same disks. /dev/vda is the host's boot disk, /dev/vdb
          # is the installer's root and any other disks the host has come after.
          diskImage = "./target.qcow2";
          emptyDiskImages = [ (12 * 1024) ] ++ map (_: 16 * 1024) (tail installDisks);
        };
      };
    in
    testers.runNixOSTest {
      name = "installer-${hostname}";
      globalTimeout = 3600;
      node = {
        specialArgs = { inherit lib; };
        # installation-device.nix adds overlays
        pkgsReadOnly = false;
      };

      nodes.installer =
        { modulesPath, ... }:
        {
          imports = [
            common
            ./installer.nix
            "${modulesPath}/profiles/base.nix"
            "${modulesPath}/profiles/installation-device.nix"
          ];
          _module.args.self = self // {
            outPath = "${testFlake}";
          };

          virtualisation = {
            rootDevice = "/dev/vdb";
            fileSystems."/".autoFormat = true;
            writableStoreUseTmpfs = false;
          };

          # Device paths that disko configs use when vmInstall is set
          services.udev.extraRules = concatImapStrings (i: disk: ''
            KERNEL=="vd${
              elemAt lowerChars (if i == 1 then 0 else i)
            }", SYMLINK+="${removePrefix "/dev/" disk.device}"
          '') installDisks;

          nix = {
            enable = true;
            nixPath = mkForce [ "nixpkgs=${inputs.nixpkgs}" ];
            settings = {
              # Lets `nix build --store /mnt` copy from the VM's store
              substituters = mkForce [ "auto?trusted=1" ];
              always-allow-substitutes = true;
              auto-optimise-store = mkForce false;
              hashed-mirrors = null;
              flake-registry = "";
            };
          };

          environment.systemPackages = [ expect ];

          system.extraDependencies = [
            fixtures
            getconf
            stdenv
            testFlake
            testConfig.system.build.diskoScript
            testConfig.system.build.toplevel
          ]
          ++ map (drv: drv.inputDerivation) [
            testConfig.system.build.toplevel
            testConfig.system.build.etc
            testConfig.system.path
            testConfig.environment.etc."dbus-1".source
            testConfig.environment.etc."systemd/system".source
            testConfig.environment.etc."systemd/user".source
          ]
          ++ sources;
        };

      nodes.target = {
        imports = [ common ];
        virtualisation = {
          useBootLoader = true;
          useEFIBoot = true;
          useDefaultFilesystems = false;
          efi.keepVariables = false;
          fileSystems."/" = {
            device = "/dev/disk/by-label/unused";
            fsType = "ext4";
          };
        };
      };

      testScript = ''
        import json
        ${optionalString (passphrasePrompts > 0) "import time"}
        from datetime import timedelta
        from pathlib import Path

        fixtures = Path("${fixtures}")
        root = "${root}"

        installer.start()
        installer.wait_for_unit("multi-user.target")

        with subtest("install-host succeeds"):
            installer.succeed(
                "udevadm settle",
                "BOOTSTRAP_KIT=${fixtures}/bootstrap-kit.tar.age "
                "NIX_ACCESS_TOKENS=${fixtures}/secrets/tokens.age "
                "expect ${installScript} >&2",
                timeout=timedelta(minutes=30),
            )

        # Do not unmount or export anything here as that would hide problems
        # that occur when rebooting after a real install
        installer.shutdown()

        target.state_dir = installer.state_dir
        target.start()
        ${optionalString (passphrasePrompts > 0) ''
          for _ in range(${toString passphrasePrompts}):
              # The prompt itself has no trailing newline so cannot be matched
              target.wait_for_console_text("Starting password query on /dev/ttyS0")
              time.sleep(3)
              target.send_console("${passphrase}\n")
        ''}
        with subtest("installed system boots"):
            target.wait_for_console_text(
                r"Reached target Multi-User System|emergency\.service|Press Enter to continue",
                timeout=timedelta(minutes=2),
            )
            assert "Reached target Multi-User System" in target.get_console_log(), "boot failed"
            target.wait_for_unit("multi-user.target")
            assert target.succeed("hostname").strip() == "${hostname}"

        with subtest("file systems are mounted"):
            for path, fs_type in json.loads('${builtins.toJSON mounts}').items():
                actual = target.succeed(f"findmnt -n -o FSTYPE --mountpoint '{path}' | tail -n1").strip()
                assert actual == fs_type, f"{path} is {actual} instead of {fs_type}"

        with subtest("keys are installed"):
            def check_key(path: str, owner: str, fixture: str) -> None:
                stat = target.succeed(f"stat -c '%U %a' {path}").strip()
                assert stat == f"{owner} 600", f"{path}: {stat}"
                expected = (fixtures / "kit" / fixture).read_text().strip()
                assert target.succeed(f"cat {path}").strip() == expected, f"{path} has the wrong contents"

            check_key(
                f"{root}/etc/ssh/ssh_host_ed25519_key", "root", "${hostname}/ssh_host_ed25519_key"
            )
            check_key(f"{root}/etc/agenix/agenix_key", "root", "${hostname}/agenix_key")
            ${concatMapStringsSep "\n    "
              (user: ''
                check_key(f"{root}/home/${user}/.ssh/id_ed25519", "${user}", "${user}/id_ed25519")
                    check_key(f"{root}/home/${user}/.config/age/agenix_key", "${user}", "${user}/agenix_key")
                    target.fail(f"ls {root}/home/${user}/.ssh/agenix_key*")
              '')
              (unique [
                adminUsername
                username
              ])
            }

        with subtest("secrets are decrypted"):
            for user in ${
              builtins.toJSON (unique [
                adminUsername
                username
              ])
            }:
                secret = target.succeed(f"cat /run/agenix/{user}Passwd").strip()
                assert secret == (fixtures / "passwd").read_text().strip()
                assert secret in target.succeed(f"getent shadow {user}")
        ${optionalString realHost.secureBoot ''

          with subtest("boot files are signed"):
              output = target.execute("sbctl verify 2>&1")[1]
              print(output)
              files = target.succeed(
                  "find /boot/EFI/Linux /boot/EFI/BOOT /boot/EFI/systemd -iname '*.efi'"
              ).split()
              assert any("/EFI/Linux/" in file for file in files), "no lanzaboote image"
              for file in files:
                  assert f"{file} is signed" in output, f"{file} is not signed"
        ''}
      '';
    };
in
genAttrs hosts mkTest

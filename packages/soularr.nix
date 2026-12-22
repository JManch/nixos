{
  python3Packages,
  fetchFromGitHub,
  pins,
}:
python3Packages.callPackage (
  {
    buildPythonApplication,
    setuptools,
    setuptools-git-versioning,
    requests,
    music-tag,
    pyarr,
    installShellFiles,
  }:
  let
    slskd-api = buildPythonApplication rec {
      pname = "slskd-api";
      version = "0.1.5";

      src = fetchFromGitHub {
        owner = "bigoulours";
        repo = "slskd-python-api";
        tag = "v${version}";
        hash = "sha256-Kyzbd8y92VFzjIp9xVbhkK9rHA/6KCCJh7kNS/MtixI=";
      };

      pyproject = true;

      build-system = [
        setuptools
        setuptools-git-versioning
      ];

      dependencies = [
        requests
      ];
    };
  in
  buildPythonApplication {
    pname = "soularr";
    version = "0-unstable-${pins._meta.soularr.rev}";
    src = pins.soularr;

    nativeBuildInputs = [ installShellFiles ];

    pyproject = false;

    dependencies = [
      music-tag
      pyarr
      slskd-api
    ];

    installPhase = ''
      mv soularr.py soularr
      installBin soularr
    '';

    meta.mainProgram = "soularr";
  }
) { }

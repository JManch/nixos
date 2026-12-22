{
  python3Packages,
  pins,
  installShellFiles,
}:
python3Packages.buildPythonApplication {
  pname = "slskd-stats";
  inherit (pins._meta.slskd-stats) version;
  src = pins.slskd-stats;
  pyproject = false;

  nativeBuildInputs = [ installShellFiles ];

  installPhase = ''
    mv main.py slskd-stats
    installBin slskd-stats
  '';

  meta.mainProgram = "slskd-stats";
}

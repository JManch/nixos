# The installer flips these in its own copy of the flake. Keep both false here.
# Rebuilding inside a VM install requires setting vmInstall = true locally.
{
  firstBoot = false;
  vmInstall = false;
}

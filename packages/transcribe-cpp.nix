# From https://github.com/NixOS/nixpkgs/pull/606318. Remove once it's merged, although it
# disables all SIMD so using the CPU would be much slower.
{
  lib,
  stdenv,
  fetchFromGitHub,
  cmake,
  ninja,
  shaderc,
  spirv-headers,
  vulkan-headers,
  vulkan-loader,
}:
stdenv.mkDerivation (finalAttrs: {
  pname = "transcribe-cpp";
  version = "0.6.0";

  src = fetchFromGitHub {
    owner = "handy-computer";
    repo = "transcribe.cpp";
    tag = "v${finalAttrs.version}";
    hash = "sha256-ExSBAUURQoSt5wpiyPzTqJWJgsoa3u36v8/FHhbw3nY=";
  };

  strictDeps = true;
  __structuredAttrs = true;

  nativeBuildInputs = [
    cmake
    ninja
    shaderc
  ];

  buildInputs = [
    spirv-headers
    vulkan-headers
    vulkan-loader
  ];

  # Upstream builds the CLI as an example but only installs the library
  postPatch = ''
    echo 'install(TARGETS transcribe-cli)' >> examples/cli/CMakeLists.txt
  '';

  cmakeFlags = [
    # Also enables AVX2, FMA and F16C
    (lib.cmakeBool "GGML_NATIVE" false)
    (lib.cmakeBool "TRANSCRIBE_BUILD_SHARED" true)
    (lib.cmakeBool "TRANSCRIBE_VULKAN" true)
  ];

  doCheck = true;

  meta = {
    description = "Offline speech recognition library and command-line tool based on ggml";
    homepage = "https://github.com/handy-computer/transcribe.cpp";
    license = lib.licenses.mit;
    mainProgram = "transcribe-cli";
    platforms = [ "x86_64-linux" ];
  };
})

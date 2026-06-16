# Generic builder for the VoShooter Gradle project.
#
# `variant` selects what we produce:
#   "server"     - native, wrapped server executable (headless)
#   "client"     - native, wrapped desktop client executable (OpenGL)
#   "client-jar" - the runnable fat client .jar, built through Nix
{
  lib,
  stdenv,
  gradle_8,
  jdk17,
  makeWrapper,
  perl,
  # native runtime libraries
  libGL,
  libpulseaudio,
  alsa-lib,
  libX11,
  libXext,
  libXcursor,
  libXrandr,
  libxxf86vm,
  libXi,
  variant ? "server",
}:

let
  gradle = gradle_8;
  jre = jdk17;

  variants = {
    server = {
      gradleBuildTask = "core:dist";
      jarPath = "core/build/libs/VoShooterServer.jar";
      mainProgram = "voshooter-server";
    };
    client = {
      gradleBuildTask = "desktop:dist";
      jarPath = "desktop/build/libs/VoShooter.jar";
      mainProgram = "voshooter";
    };
    client-jar = {
      gradleBuildTask = "desktop:dist";
      jarPath = "desktop/build/libs/VoShooter.jar";
      mainProgram = null;
    };
  };

  v = variants.${variant} or (throw "unknown VoShooter variant: ${variant}");

  # System libraries the libGDX/LWJGL natives (extracted at runtime from the
  # fat jar) load via dlopen. The .so files shipped *inside* the jar (box2d,
  # bullet, lwjgl, ...) link against these.
  runtimeLibs = [
    stdenv.cc.cc.lib # libstdc++ for the box2d/bullet natives
  ]
  ++ lib.optionals (variant != "server") [
    libGL
    libpulseaudio
    alsa-lib
    libX11
    libXext
    libXcursor
    libXrandr
    libxxf86vm
    libXi
  ];
  # LWJGL's natives dlopen libjawt.so, which ships with the JRE.
  libraryPath = lib.makeLibraryPath runtimeLibs
    + lib.optionalString (variant != "server") ":${jre}/lib/openjdk/lib";
in
stdenv.mkDerivation (finalAttrs: {
  pname = "voshooter${lib.optionalString (variant != "server") "-${variant}"}";
  version = "1.0";

  src = lib.cleanSource ../.;

  nativeBuildInputs = [
    gradle
    perl
    makeWrapper
  ];

  postPatch = ''
    # Drop the launch4j plugin: it produces Windows .exe files we don't need
    # and pulls native tooling that can't be fetched reproducibly.
    perl -i -pe "s#^.*launch4j:launch4j.*\$##; s#^.*apply plugin: 'edu.sc.seis.launch4j'.*\$##" build.gradle
    perl -0777 -i -pe 's/\n\s*launch4j\s*\{[^}]*\}//g' build.gradle

    # `archiveName` was removed in Gradle 8 -> use `archiveFileName`.
    perl -i -pe 's/archiveName\("([^"]+)"\)/archiveFileName = "$1"/' core/build.gradle desktop/build.gradle
  '';

  mitmCache = gradle.fetchDeps {
    # `pkg` is only consumed lazily by the generated `updateScript`; passing it
    # explicitly avoids fetchDeps trying to look the package up in nixpkgs.
    pkg = finalAttrs.finalPackage;
    attrPath = null;
    pname = finalAttrs.pname;
    data = ./deps.json;
  };

  __darwinAllowLocalNetworking = true;

  gradleBuildTask = v.gradleBuildTask;

  # The dist tasks only assemble jars; skip the test task.
  doCheck = false;

  installPhase = ''
    runHook preInstall

    install -Dm644 ${v.jarPath} $out/share/java/${finalAttrs.pname}.jar

    ${lib.optionalString (v.mainProgram != null) ''
      mkdir -p $out/bin
      makeWrapper ${jre}/bin/java $out/bin/${v.mainProgram} \
        --prefix LD_LIBRARY_PATH : ${libraryPath} \
        --add-flags "-jar $out/share/java/${finalAttrs.pname}.jar"
    ''}

    runHook postInstall
  '';

  passthru = {
    inherit (finalAttrs) mitmCache;
  };

  meta = {
    description =
      {
        server = "VoShooter dedicated game server";
        client = "VoShooter top-down arena shooter (desktop client)";
        client-jar = "VoShooter desktop client, as a runnable fat jar";
      }
      .${variant};
    homepage = "https://github.com/gekoke/voshooter";
    sourceProvenance = with lib.sourceTypes; [
      fromSource
      binaryBytecode # Gradle dependencies
    ];
    license = lib.licenses.unfree; # no license declared upstream
    platforms = [ "x86_64-linux" ];
  }
  // lib.optionalAttrs (v.mainProgram != null) {
    mainProgram = v.mainProgram;
  };
})

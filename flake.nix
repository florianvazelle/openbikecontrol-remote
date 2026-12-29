{
  description = "OBC Remote: a dev shell for the Android plugin and Godot Android exports";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-unstable";
    flake-utils.url = "github:numtide/flake-utils";
  };

  outputs = {
    nixpkgs,
    flake-utils,
    ...
  }:
    flake-utils.lib.eachDefaultSystem (system: let
      pkgs = import nixpkgs {
        inherit system;
        config.allowUnfree = true;
        config.android_sdk.accept_license = true;
      };

      # Matches Godot 4.7's Android template (android/build/config.gradle).
      buildTools = "36.1.0";
      composeSdk = extra:
        (pkgs.androidenv.composeAndroidPackages ({
            platformVersions = ["36"];
            buildToolsVersions = [buildTools];
            includeNDK = false;
            includeEmulator = false;
            includeSystemImages = false;
          }
          // extra))
        .androidsdk;
      android_sdk = composeSdk {};
      sdk = "${android_sdk}/libexec/android-sdk";
    in {
      devShells.default = pkgs.mkShell {
        packages = [android_sdk pkgs.jdk17 pkgs.zip pkgs.unzip];

        # No ANDROID_SDK_ROOT: Gradle fails when it differs from the ANDROID_HOME that Godot sets.
        ANDROID_HOME = sdk;
        JAVA_HOME = pkgs.jdk17.home;
        # NixOS can't run the aapt2 Gradle downloads; use the SDK's patched one.
        GRADLE_OPTS = "-Dorg.gradle.project.android.aapt2FromMavenOverride=${sdk}/build-tools/${buildTools}/aapt2";

        # Godot reads the SDK and JDK paths only from its editor settings, so give them stable paths to point at.
        shellHook = ''
          mkdir -p build
          touch build/.gdignore
          ln -sfn ${sdk} build/android-sdk
          ln -sfn ${pkgs.jdk17.home} build/jdk
        '';
      };

      # Compiles the trimmed engine (see `just engine`); separate because the NDK is a large download.
      devShells.engine = pkgs.mkShell {
        packages = [pkgs.scons pkgs.python3];
        # The version Godot's platform/android/detect.py asks for.
        ANDROID_HOME = "${composeSdk {
          includeNDK = true;
          ndkVersions = ["29.0.14206865"];
        }}/libexec/android-sdk";
      };
    });
}

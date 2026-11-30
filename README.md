How to setup environment.

1. Install third-party packages (ThirdParty/)
    ThirdParty.txt lists the zip packages per target, one URL (or local path) per line,
    under a "[ <OS> - <ARCH> ]" section: OS = Windows | Linux | MacOS, ARCH = AMD64 | ARM64.

        [ Linux - AMD64 ]
        https://github.com/Dev-Libraries/qt-builder/releases/download/v6.12.1/libqt_6.12.1-Ubuntu24.04-amd64.zip
        https://github.com/Dev-Libraries/xqt/releases/download/v6.12.1/libxqt_6.12.1-Ubuntu24.04-amd64.zip

    Download the packages for this machine and extract them as-is into ThirdParty/:
        CMD/PS: update_3rd.cmd
        Bash:   ./update_3rd.sh

    Options:
        --target <OS>-<ARCH>    Use another section, e.g. --target Windows-AMD64
        --force                 Download and extract again even if up to date

    Run it again after a package changed: a package whose file changed at the source is
    installed again, even under the same URL (e.g. a release asset uploaded again).
    It is checked from the HTTP headers (ETag / Last-Modified / Content-Length) of a URL,
    or the SHA-256 of a local file, recorded in ThirdParty/.installed/.


2. Run configuration
    Cd to root directory
    Run: python generator.py [<os>.<arch>]

        <os>.<arch>     windows.amd64, windows.arm64, linux.amd64, linux.arm64, macos.amd64, macos.arm64
                        Default: this machine. The OS must match this machine.

    generator.py sets LMS_TARGET_OS / LMS_TARGET_ARCH and runs CMake, which uses Qt from
    ThirdParty/libqt_<version>/<OS>/<arch>/ and xqt (X* subclasses of the Qt classes) from
    ThirdParty/libxqt_<version>/<OS>/<arch>/, with the same <version> as Qt.
    Project files go to _ide/<os>.<arch>/, binaries to _build/<os>.<arch>/.


3. Build
    Windows:        open _ide/windows.amd64/LMS.sln in Visual Studio
    Linux/macOS:    cmake --build _ide/linux.amd64

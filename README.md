How to setup environment.

1. Install vcpkg
    Clone: 
        git clone https://github.com/microsoft/vcpkg.git _vcpkg

    Update:
        PS:     cd _vcpkg; .\bootstrap-vcpkg.bat
        CMD:    cd _vcpkg && bootstrap-vcpkg.bat
        Bash:   cd _vcpkg && ./bootstrap-vcpkg.sh

    Install:
        PS:     ./vcpkg.exe integrate install
        CMD:    .\vcpkg.exe integrate install
        Bash:   .\vcpkg.exe integrate install

    Install QT6:
        ./vcpkg.exe install qttools:x64-windows --recurse --clean-after-build
        ./vcpkg install qtserialport:x64-windows --clean-after-build


2. Run configuration
    Cd to root directory
    Run: python generator.py


Third-party packages (ThirdParty/)
    ThirdParty.txt lists the zip packages per target, one URL (or local path) per line,
    under a "[ <OS> - <ARCH> ]" section: OS = Windows | Linux | MacOS, ARCH = AMD64 | ARM64.

        [ Linux - AMD64 ]
        https://github.com/Dev-Libraries/qt-builder/releases/download/v6.12.1/libqt_6.12.1-Ubuntu24.04-amd64.zip

    Download the packages for this machine and extract them as-is into ThirdParty/:
        CMD/PS: update_3rd.cmd
        Bash:   ./update_3rd.sh

    Options:
        --target <OS>-<ARCH>    Use another section, e.g. --target Windows-AMD64
        --force                 Download and extract again even if already installed
    

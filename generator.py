"""Configure the LMS CMake project for a target.

Usage: python generator.py [<os>.<arch>]

  <os>.<arch>   Target to configure, e.g. windows.amd64, windows.arm64, linux.amd64, macos.arm64.
                Default: detected from this machine.

The target selects the prebuilt packages in ThirdParty/ (see ThirdParty.txt and update_3rd.*).
It is passed to CMake through the LMS_TARGET_OS / LMS_TARGET_ARCH environment variables.
Project files go to _ide/<os>.<arch>/, binaries to _build/<os>.<arch>/.
"""

import argparse
import os
import platform
import shutil
import subprocess
import sys

# <os> argument -> folder name used by the ThirdParty packages.
OS_DIRS = {"windows": "Windows", "linux": "Linux", "macos": "MacOS"}
OS_ALIASES = {"win": "windows", "mac": "macos", "osx": "macos", "darwin": "macos"}
ARCH_ALIASES = {"amd64": "amd64", "x64": "amd64", "x86_64": "amd64", "arm64": "arm64", "aarch64": "arm64"}

VS_GENERATOR = "Visual Studio 18 2026"
VS_PLATFORMS = {"amd64": "x64", "arm64": "ARM64"}
OSX_ARCHITECTURES = {"amd64": "x86_64", "arm64": "arm64"}


def fail(message):
    print(f"[ERROR] {message}", file=sys.stderr)
    sys.exit(1)


def host_target():
    os_name = {"Windows": "windows", "Linux": "linux", "Darwin": "macos"}.get(platform.system())
    arch = ARCH_ALIASES.get(platform.machine().lower())
    if not os_name or not arch:
        fail(f"Cannot detect the target for {platform.system()} {platform.machine()}. Pass <os>.<arch>.")
    return os_name, arch


def parse_target(text):
    parts = text.strip().lower().split(".")
    if len(parts) != 2 or not all(parts):
        fail(f"Invalid target '{text}'. Expected <os>.<arch>, e.g. windows.amd64.")
    os_name = OS_ALIASES.get(parts[0], parts[0])
    arch = ARCH_ALIASES.get(parts[1])
    if os_name not in OS_DIRS:
        fail(f"Unknown OS '{parts[0]}'. Use one of: {', '.join(OS_DIRS)}.")
    if not arch:
        fail(f"Unknown architecture '{parts[1]}'. Use amd64 or arm64.")
    return os_name, arch


def generator_args(os_name, arch):
    if os_name == "windows":
        return ["-G", VS_GENERATOR, "-A", VS_PLATFORMS[arch]]
    args = ["-G", "Ninja" if shutil.which("ninja") else "Unix Makefiles"]
    if os_name == "macos":
        args.append(f"-DCMAKE_OSX_ARCHITECTURES={OSX_ARCHITECTURES[arch]}")
    return args


def main():
    parser = argparse.ArgumentParser(description="Configure the LMS CMake project for a target.")
    parser.add_argument("target", nargs="?",
                        help="<os>.<arch>, e.g. windows.amd64, linux.amd64, macos.arm64 (default: this machine)")
    args = parser.parse_args()

    host_os, host_arch = host_target()
    os_name, arch = parse_target(args.target) if args.target else (host_os, host_arch)
    target = f"{os_name}.{arch}"

    if os_name != host_os:
        fail(f"Cannot configure {target} on {host_os}: the OS must match this machine.")
    if arch != host_arch:
        print(f"[WARN] Configuring {target} on a {host_arch} machine: "
              f"the Qt tools of the {arch} package must be able to run here.")

    cwd = os.getcwd()
    source_dir = os.path.dirname(os.path.abspath(__file__))
    ide_dir = os.path.join(cwd, "_ide", target)
    build_dir = os.path.join(cwd, "_build", target)
    install_dir = os.path.join(cwd, "_install", target)

    env = os.environ.copy()
    env["LMS_TARGET_OS"] = OS_DIRS[os_name]
    env["LMS_TARGET_ARCH"] = arch

    command = ["cmake"]
    command.extend(generator_args(os_name, arch))

    # Version
    command.append("-DBUILD_MAJOR_VERSION=99")
    command.append("-DBUILD_MINOR_VERSION=99")
    command.append("-DBUILD_PATCH_VERSION=99")

    # Outputs
    command.append(f"-DIDE_DIR={ide_dir}")
    command.append(f"-DBUILD_DIR={build_dir}")
    command.append(f"-DINSTALL_DIR={install_dir}")

    # Source
    command.extend(["-S", source_dir, "-B", ide_dir])

    for directory in (ide_dir, build_dir, install_dir):
        os.makedirs(directory, exist_ok=True)

    print(f"=== Target:          {target}")
    print(f"=== LMS_TARGET_OS:   {env['LMS_TARGET_OS']}")
    print(f"=== LMS_TARGET_ARCH: {env['LMS_TARGET_ARCH']}")
    print(f"=== IDE dir:         {ide_dir}")
    print(f"=== Build dir:       {build_dir}", flush=True)
    sys.exit(subprocess.run(command, cwd=ide_dir, env=env).returncode)


if __name__ == "__main__":
    main()

"""Build the standalone engine outside the workspace and exercise its C interface."""
from pathlib import Path
import os
import shlex
import shutil
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[1]


def check(directory, targets):
    source = ROOT / "core"
    for name in ("src", "include", "data", "examples"):
        shutil.copytree(source / name, directory / name)
    shutil.copyfile(source / "Cargo.toml", directory / "Cargo.toml")
    # Seed resolution from the reviewed workspace versions. Cargo prunes other members.
    shutil.copyfile(ROOT / "Cargo.lock", directory / "Cargo.lock")
    env = dict(os.environ, CARGO_TARGET_DIR=str(directory / "target"))

    # A global iOS deployment target makes the host C compiler select an iOS triple.
    env.pop("CARGO_BUILD_TARGET", None)
    ios_version = env.pop("IPHONEOS_DEPLOYMENT_TARGET", "18.0")

    def run(*args, extra_env=None, **kwargs):
        return subprocess.run(args, cwd=directory, check=True, env={**env, **(extra_env or {})}, **kwargs)

    run("cargo", "build", "--release", "--lib", "--offline")
    run("cargo", "run", "--release", "--locked", "--offline", "--example", "compose", "--",
        ROOT / "data/lexicon")
    result = run("cargo", "rustc", "--release", "--lib", "--locked", "--offline",
                 "--color", "never", "--crate-type", "staticlib", "--", "--print", "native-static-libs",
                 stderr=subprocess.PIPE, text=True)
    flags = next(line.split("native-static-libs: ", 1)[1] for line in result.stderr.splitlines()
                 if "native-static-libs: " in line)
    run("cc", "-std=c11", "-Wall", "-Wextra", "-Werror", "-Iinclude",
        ROOT / "core/tests/c/abi_smoke.c", "target/release/libcore.a", *shlex.split(flags), "-o", "abi_smoke")
    for extra in ([], [directory / "learn"]):
        run("./abi_smoke", ROOT / "data/lexicon", ROOT / "data/lm/bigram.sjlm", *extra)
    print("Standalone Rust and C ABI checks passed", flush=True)
    for target in targets:
        print(f"Building {target}", flush=True)
        extra_env = {"IPHONEOS_DEPLOYMENT_TARGET": ios_version} if "-apple-ios" in target else {}
        run("cargo", "build", "--release", "--lib", "--locked", "--offline", "--target", target,
            extra_env=extra_env)


if __name__ == "__main__":
    with tempfile.TemporaryDirectory(prefix="zhiyi-core-") as temp:
        check(Path(temp), sys.argv[1:])

"""Package an existing iPhone app bundle for later signing."""
import argparse
from pathlib import Path
import plistlib
from zipfile import ZipFile, ZIP_DEFLATED


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("app", type=Path)
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    with (args.app / "Info.plist").open("rb") as handle:
        info = plistlib.load(handle)
    if info.get("DTPlatformName") != "iphoneos":
        parser.error("Build the iphoneos target before packaging.")
    executable = args.app / info["CFBundleExecutable"]
    if executable.parent != args.app or not executable.is_file():
        parser.error("App executable is missing.")
    args.output.parent.mkdir(parents=True, exist_ok=True)
    with ZipFile(args.output, "x", ZIP_DEFLATED) as archive:
        for path in sorted(args.app.rglob("*")):
            if path.is_file():
                archive.write(path, Path("Payload") / path.relative_to(args.app.parent))
    with ZipFile(args.output) as archive:
        bad_file = archive.testzip()
        if bad_file:
            raise RuntimeError(f"Invalid IPA entry: {bad_file}")
    print(args.output)


if __name__ == "__main__":
    main()

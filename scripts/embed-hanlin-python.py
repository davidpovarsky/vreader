"""Call Hanlin's unmodified Python staging function with its Xcode-relative path."""
import os
from pathlib import Path
import runpy


def main():
    project = Path(os.environ["PROJECT_DIR"]).resolve(strict=True)
    if project != Path(__file__).resolve().parents[1]:
        raise ValueError("Python embed must run in the owning Xcode project")
    os.chdir(project)
    # The SDK CLI resolves --root before host_stage. Python's build/utils.sh
    # already prepends PROJECT_DIR, so pass a relative root to host_stage itself.
    sdk = Path("Vendor/HanlinSDK")
    stage = runpy.run_path(str(sdk / "Scripts/SDK/native_artifacts.py"))["host_stage"]
    stage(sdk, "host-python")


if __name__ == "__main__":
    main()
